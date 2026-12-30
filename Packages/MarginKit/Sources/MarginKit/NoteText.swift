import Foundation

/// Reads a note's Markdown: the tags and links in it, a preview line, and the parts the editor
/// styles. Ranges are UTF-16 offsets, as `NSString` and `NSTextView` count them.
public enum NoteText {
    /// The `#tags` in `text`, without the `#`, in the order they first appear. Tags that differ
    /// only in case count once.
    public static func tags(in text: String) -> [String] {
        var seen = Set<String>()
        return matches(of: tag, in: text).compactMap { match in
            let name = (text as NSString).substring(with: match.range(at: 1))
            return seen.insert(name.lowercased()).inserted ? name : nil
        }
    }

    /// The titles in `[[links]]`, in order, each once.
    public static func links(in text: String) -> [String] {
        var seen = Set<String>()
        return matches(of: link, in: text).compactMap { match in
            let name = (text as NSString).substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
            return !name.isEmpty && seen.insert(name.lowercased()).inserted ? name : nil
        }
    }

    /// The first line with words in it, without its Markdown, for an index row. Headings are
    /// skipped when there's anything else.
    public static func preview(of body: String) -> String {
        let lines = body.split(whereSeparator: \.isNewline).map { plain(String($0)) }.filter { !$0.isEmpty }
        let text = body.split(whereSeparator: \.isNewline)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty && !isHeading($0) }
            .map { plain(String($0)) }
        return text ?? lines.first ?? ""
    }

    /// What the editor styles, for the whole text.
    public static func spans(in text: String) -> [NoteSpan] {
        var spans: [NoteSpan] = []
        let string = text as NSString
        string.enumerateSubstrings(
            in: NSRange(location: 0, length: string.length),
            options: [.byLines, .substringNotRequired]
        ) { _, range, _, _ in
            spans += lineSpans(string, range)
        }
        spans += matches(of: tag, in: text).map { NoteSpan(.tag, $0.range) }
        spans += todoLines(in: text).map { NoteSpan(.todoID($0.id), $0.marker) }
        let markdownLinks = matches(of: markdownLink, in: text)
        spans += markdownLinks.map { match in
            NoteSpan(
                .markdownLink(url: string.substring(with: match.range(at: 2)), text: match.range(at: 1)),
                match.range
            )
        }
        spans += webLinks(in: text, outside: markdownLinks.map(\.range)).map { range in
            NoteSpan(.webLink(url: string.substring(with: range)), range)
        }
        spans += matches(of: link, in: text).map { match in
            NoteSpan(
                .link(name: string.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)),
                match.range
            )
        }
        return spans
    }

    /// The `[[` being typed before `caret`, with what's been typed after it. Nil once it's closed,
    /// or if the line has no `[[` before the caret.
    public static func openLink(in text: String, caret: Int) -> (query: String, start: Int)? {
        let string = text as NSString
        guard caret >= 2, caret <= string.length else { return nil }
        let line = string.lineRange(for: NSRange(location: max(0, caret - 1), length: 0))
        let before = string.substring(with: NSRange(location: line.location, length: caret - line.location))
        guard let open = before.range(of: "[[", options: .backwards) else { return nil }
        let query = String(before[open.upperBound...])
        guard !query.contains("]"), !query.contains("[") else { return nil }
        let start = line.location + (before as NSString).range(of: "[[", options: .backwards).location
        return (query, start)
    }

    // MARK: - To-dos made from lines

    /// The lines that were made into to-dos: `- [ ] text ^a1b2c3`. The `^id` at the end ties
    /// the line to its task (spec N2), the way Obsidian marks a block.
    public static func todoLines(in text: String) -> [NoteTodoLine] {
        let string = text as NSString
        var found: [NoteTodoLine] = []
        string.enumerateSubstrings(
            in: NSRange(location: 0, length: string.length),
            options: [.byLines, .substringNotRequired]
        ) { _, range, _, _ in
            let line = string.substring(with: range)
            let whole = NSRange(location: 0, length: range.length)
            guard let id = todoID.firstMatch(in: line, range: whole) else { return }
            let box = checkbox.firstMatch(in: line, range: whole)
            found.append(NoteTodoLine(
                id: (line as NSString).substring(with: id.range(at: 1)),
                isChecked: box.map { (line as NSString).substring(with: $0.range(at: 1)) != " " } ?? false,
                line: range,
                marker: NSRange(location: range.location + id.range.location, length: id.range.length)
            ))
        }
        return found
    }

    /// Makes the line at `location` a to-do line tied to `id`. Returns the new text and the
    /// to-do's words, or nil for a heading, an empty line or one that's already a to-do.
    public static func promote(lineAt location: Int, in text: String, id: String) -> (text: String, todo: String)? {
        let string = text as NSString
        guard location >= 0, location <= string.length else { return nil }
        let range = lineRange(at: location, in: string)
        let line = string.substring(with: range)
        let whole = NSRange(location: 0, length: range.length)
        guard heading.firstMatch(in: line, range: whole) == nil,
              todoID.firstMatch(in: line, range: whole) == nil
        else { return nil }
        let indent = String(line.prefix { $0 == " " })
        var words = line
        for pattern in [checkbox, bullet] {
            words = pattern.stringByReplacingMatches(
                in: words,
                range: NSRange(location: 0, length: (words as NSString).length),
                withTemplate: ""
            )
        }
        words = words.trimmingCharacters(in: .whitespaces)
        let todo = plain(words)
        // A list marker with nothing after it.
        let isBareMarker = ["-", "*", "- [ ]", "* [ ]", "- [x]", "* [x]"].contains(todo.lowercased())
        guard !todo.isEmpty, !isBareMarker else { return nil }
        let new = string.replacingCharacters(in: range, with: "\(indent)- [ ] \(words) ^\(id)")
        return (new, todo)
    }

    /// Checks or unchecks the to-do line tied to `id`. Nil when there's no such line, or it
    /// already reads that way.
    public static func setChecked(_ isChecked: Bool, lineID id: String, in text: String) -> String? {
        guard let line = todoLines(in: text).first(where: { $0.id == id }) else { return nil }
        return setChecked(isChecked, lineAt: line.line.location, in: text)
    }

    /// Checks or unchecks the checkbox line at `location`. Nil when it isn't one, or it already
    /// reads that way.
    public static func setChecked(_ isChecked: Bool, lineAt location: Int, in text: String) -> String? {
        let string = text as NSString
        guard location >= 0, location <= string.length else { return nil }
        let range = lineRange(at: location, in: string)
        let line = string.substring(with: range)
        guard let box = checkbox.firstMatch(in: line, range: NSRange(location: 0, length: range.length)) else {
            return nil
        }
        let mark = box.range(at: 1)
        let wasChecked = (line as NSString).substring(with: mark) != " "
        guard wasChecked != isChecked else { return nil }
        let at = NSRange(location: range.location + mark.location, length: 1)
        return string.replacingCharacters(in: at, with: isChecked ? "x" : " ")
    }

    /// Whether the line at `location` is a checkbox, and if so whether it's checked.
    public static func checkbox(at location: Int, in text: String) -> Bool? {
        let string = text as NSString
        guard location >= 0, location <= string.length else { return nil }
        let line = string.substring(with: lineRange(at: location, in: string))
        guard let box = checkbox.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length))
        else { return nil }
        return (line as NSString).substring(with: box.range(at: 1)) != " "
    }

    /// A new id for a to-do line: six letters and digits.
    public static func newTodoID() -> String {
        let characters = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        return String((0 ..< 6).map { _ in characters.randomElement() ?? "a" })
    }

    // MARK: - Private

    private static let todoID = regex(#" \^([a-z0-9]{6})$"#)
    private static let tag = regex(#"(?<![\p{L}\p{N}_#/&])#(\p{L}[\p{L}\p{N}_\-]*)"#)
    private static let link = regex(#"\[\[([^\[\]\n]+)\]\]"#)
    /// `[text](https://…)`, but not `[[Title]]`.
    private static let markdownLink = regex(#"(?<!\[)\[([^\[\]\n]+)\]\(((?:https?|mailto):[^)\s]+)\)"#)
    private static let webURL = regex(#"\b(?:https?://|www\.)[^\s<>()\[\]]+"#)

    /// Web addresses typed or pasted as they are, without the full stop or bracket that ends a
    /// sentence, and not the ones already inside a `[text](url)`.
    static func webLinks(in text: String, outside taken: [NSRange] = []) -> [NSRange] {
        let string = text as NSString
        return matches(of: webURL, in: text).compactMap { match in
            var range = match.range
            while range.length > 0, ".,;:!?'\"".contains(string.substring(with: NSRange(
                location: range.upperBound - 1,
                length: 1
            ))) {
                range.length -= 1
            }
            guard range.length > 4,
                  !taken.contains(where: { NSIntersectionRange($0, range).length > 0 }) else { return nil }
            return range
        }
    }

    /// What a web link opens: `www.` addresses get `https://`.
    public static func url(forWebLink text: String) -> URL? {
        URL(string: text.hasPrefix("www.") ? "https://" + text : text)
    }

    private static let heading = regex(#"^(#{1,3}) +(?=\S)"#)
    private static let checkbox = regex(#"^ *[-*] \[([ xX])\] "#)
    /// `- text`, or a `- ` just started, so a new item shows its bullet at once.
    private static let bullet = regex(#"^ *[-*] (?: *(?=\S)|$)"#)

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // The patterns are fixed, so this can't fail.
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: pattern)
    }

    private static func matches(of pattern: NSRegularExpression, in text: String) -> [NSTextCheckingResult] {
        pattern.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    private static func lineSpans(_ text: NSString, _ range: NSRange) -> [NoteSpan] {
        let line = text.substring(with: range)
        let whole = NSRange(location: 0, length: range.length)
        func shifted(_ inner: NSRange) -> NSRange {
            NSRange(location: range.location + inner.location, length: inner.length)
        }
        func rest(after marker: NSRange) -> NSRange {
            shifted(NSRange(location: marker.length, length: range.length - marker.length))
        }
        if let match = heading.firstMatch(in: line, range: whole) {
            let level = match.range(at: 1).length
            return [NoteSpan(.marker, shifted(match.range)), NoteSpan(.heading(level: level), rest(after: match.range))]
        }
        if let match = checkbox.firstMatch(in: line, range: whole) {
            let isChecked = (line as NSString).substring(with: match.range(at: 1)) != " "
            return [
                NoteSpan(.marker, shifted(match.range)),
                NoteSpan(.checkbox(isChecked: isChecked), rest(after: match.range)),
            ]
        }
        if let match = bullet.firstMatch(in: line, range: whole) {
            return [NoteSpan(.marker, shifted(match.range)), NoteSpan(.bullet, rest(after: match.range))]
        }
        return []
    }

    /// The line around `location`, without its line break.
    private static func lineRange(at location: Int, in string: NSString) -> NSRange {
        var start = 0
        var end = 0
        var contentsEnd = 0
        string.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
        return NSRange(location: start, length: contentsEnd - start)
    }

    private static func isHeading(_ line: Substring) -> Bool {
        let text = String(line)
        return heading.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    /// A line without its leading Markdown and link brackets.
    private static func plain(_ line: String) -> String {
        // A table's `| --- |` says nothing; its rows read as their cells.
        if NoteTable.isDivider(line) {
            return ""
        }
        if NoteTable.isRow(line) {
            return NoteTable.cells(line).filter { !$0.isEmpty }.joined(separator: " · ")
        }
        var text = line
        for pattern in [heading, checkbox, bullet, todoID] {
            text = pattern.stringByReplacingMatches(
                in: text,
                range: NSRange(location: 0, length: (text as NSString).length),
                withTemplate: ""
            )
        }
        text = markdownLink.stringByReplacingMatches(
            in: text,
            range: NSRange(location: 0, length: (text as NSString).length),
            withTemplate: "$1"
        )
        text = link.stringByReplacingMatches(
            in: text,
            range: NSRange(location: 0, length: (text as NSString).length),
            withTemplate: "$1"
        )
        return text.trimmingCharacters(in: .whitespaces)
    }
}

/// One styled part of a note's text, for `NoteText.spans(in:)`.
public struct NoteSpan: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// A `#`, `##` or `###` line, without its marker.
        case heading(level: Int)
        /// The `- `, `* `, `- [ ] ` or `## ` in front of a line.
        case marker
        /// The text of a `- ` or `* ` line.
        case bullet
        case checkbox(isChecked: Bool)
        /// `#tag`, `#` included.
        case tag
        /// `[[Title]]`, brackets included. `name` is the title.
        case link(name: String)
        /// The ` ^id` that ties a line to its to-do. Hidden.
        case todoID(String)
        /// A web address written out. Clicking opens it.
        case webLink(url: String)
        /// `[text](url)`: only `text` (its range in the whole text) shows, and opens `url`.
        case markdownLink(url: String, text: NSRange)
    }

    public var kind: Kind
    public var range: NSRange

    public init(_ kind: Kind, _ range: NSRange) {
        self.kind = kind
        self.range = range
    }
}

/// A line made into a to-do, from `NoteText.todoLines(in:)`.
public struct NoteTodoLine: Hashable, Sendable {
    /// The id after its `^`.
    public var id: String
    public var isChecked: Bool
    /// The whole line, without its line break.
    public var line: NSRange
    /// The ` ^id` at its end.
    public var marker: NSRange
}
