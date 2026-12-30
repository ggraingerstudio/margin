import Foundation

/// Nested lists in a note's Markdown (spec N5): items indented by 2 spaces per level, up to 4
/// levels. Ranges are UTF-16 offsets, as `NSString` and `NSTextView` count them.
public enum NoteLists {
    /// Levels go 0 to 3.
    public static let deepest = 3
    /// Spaces per level.
    public static let step = 2

    /// A list item's line: its level and where its marker ends.
    public struct Item: Hashable, Sendable {
        public var level: Int
        /// The whole line, without its line break.
        public var line: NSRange
        /// The indent and marker, such as `    - [ ] `.
        public var marker: NSRange

        /// Where the item's words start.
        public var contentStart: Int {
            NSMaxRange(marker)
        }
    }

    /// An edit to make: put `replacement` in `range`, then move the caret by `caretShift`.
    public struct Edit: Hashable, Sendable {
        public var range: NSRange
        public var replacement: String
        public var caretShift: Int
    }

    /// The list item on the line at `location`, if that line is one.
    public static func item(at location: Int, in text: String) -> Item? {
        let string = text as NSString
        guard location >= 0, location <= string.length else { return nil }
        return item(onLine: lineRange(at: location, in: string), in: string)
    }

    /// Tab (`by: 1`) or ⇧Tab (`by: -1`) on the item at `location`: it moves with the items
    /// nested under it. Nil when it can't: at the edges, deeper than the item above allows,
    /// or not on a list item.
    public static func indent(at location: Int, in text: String, by step: Int) -> Edit? {
        let string = text as NSString
        guard let item = item(at: location, in: text) else { return nil }
        let block = family(of: item, in: string)
        let deepestInBlock = block.map(\.level).max() ?? item.level
        if step > 0 {
            let above = itemAbove(item, in: string)
            guard let above, item.level <= above.level, deepestInBlock < deepest else { return nil }
        } else {
            guard item.level > 0 else { return nil }
        }
        let end = NSMaxRange(block.last?.line ?? item.line)
        let range = NSRange(location: item.line.location, length: end - item.line.location)
        var lines = string.substring(with: range).components(separatedBy: "\n")
        lines = lines.map { line in
            if step > 0 {
                return String(repeating: " ", count: self.step) + line
            }
            let spaces = min(self.step, line.prefix { $0 == " " }.count)
            return String(line.dropFirst(spaces))
        }
        let indent = string.substring(with: item.line).prefix { $0 == " " }.count
        let shift = step > 0 ? self.step : -min(self.step, indent)
        return Edit(range: range, replacement: lines.joined(separator: "\n"), caretShift: shift)
    }

    // MARK: - Private

    private static let marker = regex(#"^( *)(?:[-*] \[[ xX]\] |[-*] )"#)

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // The pattern is fixed, so this can't fail.
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: pattern)
    }

    private static func item(onLine range: NSRange, in string: NSString) -> Item? {
        let line = string.substring(with: range)
        guard let match = marker.firstMatch(in: line, range: NSRange(location: 0, length: range.length)) else {
            return nil
        }
        let spaces = match.range(at: 1).length
        return Item(
            level: min(spaces / step, deepest),
            line: range,
            marker: NSRange(location: range.location, length: match.range.length)
        )
    }

    /// The item and the lines nested under it, which follow it at deeper levels.
    private static func family(of item: Item, in string: NSString) -> [Item] {
        var block = [item]
        var end = NSMaxRange(item.line)
        while end < string.length {
            guard let child = self.item(onLine: lineRange(at: end + 1, in: string), in: string),
                  child.level > item.level
            else { break }
            block.append(child)
            end = NSMaxRange(child.line)
        }
        return block
    }

    private static func itemAbove(_ item: Item, in string: NSString) -> Item? {
        guard item.line.location > 0 else { return nil }
        return self.item(onLine: lineRange(at: item.line.location - 1, in: string), in: string)
    }

    private static func lineRange(at location: Int, in string: NSString) -> NSRange {
        var start = 0
        var end = 0
        var contentsEnd = 0
        string.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
        return NSRange(location: start, length: contentsEnd - start)
    }
}
