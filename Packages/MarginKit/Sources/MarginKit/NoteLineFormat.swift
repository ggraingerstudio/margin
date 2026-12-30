import Foundation

/// What the note toolbar's Heading, Bullet and Checkbox buttons do to the caret's line
/// (spec N10). Each swaps the line's leading marker; the words stay as they are. Ranges are
/// UTF-16 offsets, as `NSString` and `NSTextView` count them.
public enum NoteLineFormat {
    /// What a line is, for which toolbar button shows as on.
    public enum Kind: Hashable, Sendable {
        case plain
        /// `#` is 1, `##` is 2, and so on.
        case heading(Int)
        case bullet
        case checkbox
        /// A checkbox line linked to a to-do (spec N2). Its marker can't change.
        case todo
    }

    /// A toolbar button that changes the line's marker.
    public enum Format: Hashable, Sendable {
        /// Plain → `#` → `##` → plain.
        case heading
        case bullet
        case checkbox
    }

    public static func kind(at location: Int, in text: String) -> Kind {
        guard let line = Line(at: location, in: text) else { return .plain }
        return line.kind
    }

    /// The edit `format` makes to the line at `location`: on when the line isn't that kind
    /// yet, off (back to plain text) when it is. Nil on a to-do line, whose marker belongs to
    /// its to-do.
    public static func apply(_ format: Format, at location: Int, in text: String) -> NoteLists.Edit? {
        guard let line = Line(at: location, in: text), line.kind != .todo else { return nil }
        let replacement = switch (format, line.kind) {
        case (.heading, .heading(1)): "## "
        case (.heading, .heading): ""
        case (.heading, _): "# "
        case (.bullet, .bullet): ""
        case (.bullet, .checkbox): line.indent + "- "
        case (.bullet, _): "- "
        case (.checkbox, .checkbox): ""
        case (.checkbox, .bullet): line.indent + "- [ ] "
        case (.checkbox, _): "- [ ] "
        }
        return NoteLists.Edit(
            range: line.prefix,
            replacement: replacement,
            caretShift: (replacement as NSString).length - line.prefix.length
        )
    }

    // MARK: - Private

    private static let heading = regex(#"^(#{1,6}) "#)
    private static let list = regex(#"^( *)(?:[-*] (\[[ xX]\] )?)"#)

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // The pattern is fixed, so this can't fail.
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: pattern)
    }

    /// The caret's line, split into its marker and its words.
    private struct Line {
        var kind: Kind
        /// The indent and marker, such as `  - [ ] ` or `## `.
        var prefix: NSRange
        var indent: String

        init?(at location: Int, in text: String) {
            let string = text as NSString
            guard location >= 0, location <= string.length else { return nil }
            var start = 0
            var end = 0
            var contentsEnd = 0
            string.getLineStart(
                &start,
                end: &end,
                contentsEnd: &contentsEnd,
                for: NSRange(location: location, length: 0)
            )
            let line = string.substring(with: NSRange(location: start, length: contentsEnd - start))
            let whole = NSRange(location: 0, length: (line as NSString).length)
            indent = ""
            if let match = NoteLineFormat.heading.firstMatch(in: line, range: whole) {
                kind = .heading(match.range(at: 1).length)
                prefix = NSRange(location: start, length: match.range.length)
            } else if let match = NoteLineFormat.list.firstMatch(in: line, range: whole), match.range.length > 0,
                      match.range.length > match.range(at: 1).length
            {
                indent = String(repeating: " ", count: match.range(at: 1).length)
                prefix = NSRange(location: start, length: match.range.length)
                if match.range(at: 2).location == NSNotFound {
                    kind = .bullet
                } else {
                    let isTodo = NoteText.todoLines(in: text).contains { $0.line.location == start }
                    kind = isTodo ? .todo : .checkbox
                }
            } else {
                kind = .plain
                // Leading spaces on a plain line go when it becomes a heading or an item.
                let spaces = line.prefix { $0 == " " }.utf16.count
                prefix = NSRange(location: start, length: spaces)
            }
        }
    }
}
