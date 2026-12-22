import Foundation

/// What the note's right-click menu does to the whole lines picked in its margin (spec N2):
/// turn them into headings, bullets, checkboxes or plain text, check them, indent them, copy
/// them, or make them to-dos. Each change is one edit over the block, so one ⌘Z takes it
/// back. Ranges are UTF-16 offsets, as `NSString` and `NSTextView` count them.
public enum NoteLineBlock {
    /// What Turn into makes each line.
    public enum Target: Hashable, Sendable {
        case heading
        case bullet
        case checkbox
        case plain
    }

    /// A line made into a to-do by `promote`.
    public struct Promoted: Hashable, Sendable {
        public var lineID: String
        public var todo: String
        public var isChecked: Bool
    }

    /// The whole lines `range` touches, with their line breaks.
    public static func lines(touching range: NSRange, in text: String) -> NSRange {
        (text as NSString).paragraphRange(for: range)
    }

    /// Every line of `block` made `target`. To-do lines, blank lines and lines already that
    /// kind stay as they are. Nil when nothing changes.
    public static func turn(_ block: NSRange, into target: Target, in text: String) -> NoteLists.Edit? {
        map(block, in: text) { line in
            let kind = NoteLineFormat.kind(at: 0, in: line)
            let parts = split(line)
            guard kind != .todo, !parts.words.trimmingCharacters(in: .whitespaces).isEmpty else { return line }
            return switch (target, kind) {
            case (.heading, .heading), (.bullet, .bullet), (.checkbox, .checkbox), (.plain, .plain): line
            case (.heading, _): "# " + parts.words
            case (.bullet, _): parts.indent + "- " + parts.words
            case (.checkbox, _): parts.indent + "- [ ] " + parts.words
            case (.plain, _): parts.words
            }
        }
    }

    /// Every box in `block` checked or unchecked, to-dos' too: saving the note does the same
    /// to their tasks. Nil when nothing changes.
    public static func check(_ block: NSRange, _ isChecked: Bool, in text: String) -> NoteLists.Edit? {
        map(block, in: text) { line in
            let whole = NSRange(location: 0, length: (line as NSString).length)
            return box.stringByReplacingMatches(in: line, range: whole, withTemplate: "$1\(isChecked ? "x" : " ")$2")
        }
    }

    /// How many boxes in `block` are checked and unchecked.
    public static func boxes(in block: NSRange, of text: String) -> (checked: Int, open: Int) {
        var counts = (checked: 0, open: 0)
        for line in lines(of: block, in: text) {
            guard let match = box.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length))
            else { continue }
            let mark = (line as NSString).substring(with: NSRange(location: match.range(at: 1).upperBound, length: 1))
            if mark == " " {
                counts.open += 1
            } else {
                counts.checked += 1
            }
        }
        return counts
    }

    /// Every bullet and box in `block` one step in (`by: 1`) or out (`by: -1`), as deep as
    /// lists go. Nil when nothing changes.
    public static func indent(_ block: NSRange, by step: Int, in text: String) -> NoteLists.Edit? {
        map(block, in: text) { line in
            guard list.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) != nil
            else { return line }
            let spaces = line.prefix { $0 == " " }.count
            let level = min(max(spaces / NoteLists.step + step, 0), NoteLists.deepest)
            return String(repeating: " ", count: level * NoteLists.step) + line.dropFirst(spaces)
        }
    }

    /// The lines of `block` that can become to-dos.
    public static func promotable(_ block: NSRange, in text: String) -> Int {
        lineStarts(of: block, in: text).count { NoteText.promote(lineAt: $0, in: text, id: "aaaaaa") != nil }
    }

    /// Every line of `block` that can be a to-do made one, each with an id from `newID`.
    /// Checked boxes stay checked. Nil when none can.
    public static func promote(
        _ block: NSRange,
        in text: String,
        newID: () -> String
    ) -> (text: String, lines: [Promoted])? {
        var new = text
        var made: [Promoted] = []
        // From the last line up, so the lines above keep their places.
        for start in lineStarts(of: block, in: text).reversed() {
            guard NoteText.promote(lineAt: start, in: new, id: "aaaaaa") != nil else { continue }
            let id = newID()
            let isChecked = NoteText.checkbox(at: start, in: new) == true
            guard let promoted = NoteText.promote(lineAt: start, in: new, id: id) else { continue }
            new = isChecked ? NoteText.setChecked(true, lineID: id, in: promoted.text) ?? promoted.text : promoted.text
            made.insert(Promoted(lineID: id, todo: promoted.todo, isChecked: isChecked), at: 0)
        }
        return made.isEmpty ? nil : (new, made)
    }

    /// The lines as Markdown, without the ids that tie to-dos to their tasks.
    public static func copy(_ block: NSRange, in text: String) -> String {
        let string = (text as NSString).substring(with: block)
        let whole = NSRange(location: 0, length: (string as NSString).length)
        return todoID.stringByReplacingMatches(in: string, range: whole, withTemplate: "")
    }

    /// The words of the nearest heading above `location`, to name a list made from the
    /// lines there. Nil when there's none.
    public static func heading(above location: Int, in text: String) -> String? {
        let string = text as NSString
        var end = min(max(location, 0), string.length)
        while end > 0 {
            let line = string.lineRange(for: NSRange(location: end - 1, length: 0))
            let words = string.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines)
            if let match = heading.firstMatch(
                in: words,
                range: NSRange(location: 0, length: (words as NSString).length)
            ) {
                let title = (words as NSString).substring(from: match.range.upperBound)
                    .trimmingCharacters(in: .whitespaces)
                if !title.isEmpty {
                    return title
                }
            }
            end = line.location
        }
        return nil
    }

    // MARK: - Private

    private static let heading = regex(#"^#{1,6} "#)
    private static let list = regex(#"^ *[-*] "#)
    private static let box = regex(#"^( *[-*] \[)[ xX](\] )"#)
    private static let prefix = regex(#"^(?:#{1,6} |( *)[-*] (?:\[[ xX]\] )?)"#)
    private static let todoID = regex(#" \^[a-z0-9]{6}(?=\n|$)"#, options: .anchorsMatchLines)

    private static func regex(_ pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression {
        // The patterns are fixed, so this can't fail.
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    /// A line's indent and its words, without its marker.
    private static func split(_ line: String) -> (indent: String, words: String) {
        let string = line as NSString
        guard let match = prefix.firstMatch(in: line, range: NSRange(location: 0, length: string.length)) else {
            return ("", line)
        }
        let indent = match.range(at: 1).location == NSNotFound ? "" : string.substring(with: match.range(at: 1))
        return (indent, string.substring(from: match.range.upperBound))
    }

    /// The lines of `block`, without their line breaks.
    private static func lines(of block: NSRange, in text: String) -> [String] {
        var string = (text as NSString).substring(with: block)
        if string.hasSuffix("\n") {
            string.removeLast()
        }
        return string.components(separatedBy: "\n")
    }

    private static func lineStarts(of block: NSRange, in text: String) -> [Int] {
        var location = block.location
        return lines(of: block, in: text).map { line in
            defer { location += (line as NSString).length + 1 }
            return location
        }
    }

    /// `block` with each line changed by `change`, as one edit. Nil when nothing changes.
    private static func map(_ block: NSRange, in text: String, _ change: (String) -> String) -> NoteLists.Edit? {
        let old = (text as NSString).substring(with: block)
        var new = lines(of: block, in: text).map(change).joined(separator: "\n")
        if old.hasSuffix("\n") {
            new += "\n"
        }
        guard new != old else { return nil }
        return NoteLists.Edit(range: block, replacement: new, caretShift: 0)
    }
}
