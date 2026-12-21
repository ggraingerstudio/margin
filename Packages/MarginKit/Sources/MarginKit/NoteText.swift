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

    // MARK: - Private

    private static let tag = regex(#"(?<![\p{L}\p{N}_#/&])#(\p{L}[\p{L}\p{N}_\-]*)"#)
    private static let link = regex(#"\[\[([^\[\]\n]+)\]\]"#)
    private static let heading = regex(#"^(#{1,3}) +(?=\S)"#)
    private static let checkbox = regex(#"^ *[-*] \[([ xX])\] "#)
    private static let bullet = regex(#"^ *[-*] +(?=\S)"#)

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

    private static func isHeading(_ line: Substring) -> Bool {
        let text = String(line)
        return heading.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }

    /// A line without its leading Markdown and link brackets.
    private static func plain(_ line: String) -> String {
        var text = line
        for pattern in [heading, checkbox, bullet] {
            text = pattern.stringByReplacingMatches(
                in: text,
                range: NSRange(location: 0, length: (text as NSString).length),
                withTemplate: ""
            )
        }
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
    }

    public var kind: Kind
    public var range: NSRange

    public init(_ kind: Kind, _ range: NSRange) {
        self.kind = kind
        self.range = range
    }
}
