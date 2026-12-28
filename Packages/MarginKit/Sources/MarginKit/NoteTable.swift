import Foundation

/// Tables in a note (GGS-185), kept as GitHub Markdown tables:
///
///     | Item | Qty |
///     | --- | --- |
///     | Milk | 2 |
///
/// These work on the text and the caret only; the editor draws the grid.
public enum NoteTable {
    /// One table in a note: its lines, and its cells by row.
    public struct Block: Equatable, Sendable {
        /// Every line of the table, the divider included, without the last line break.
        public var range: NSRange
        /// Each line's range, top to bottom.
        public var lines: [NSRange]
        /// The divider (`| --- |`) line's index, normally 1.
        public var divider: Int
        /// Each row's cell texts, trimmed, the divider left out.
        public var rows: [[String]]

        public var columns: Int {
            rows.map(\.count).max() ?? 0
        }
    }

    /// A line that is a table row: starts with `|` after any indent.
    public static func isRow(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).hasPrefix("|")
    }

    /// `| --- | :---: |`
    public static func isDivider(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("|"), trimmed.contains("-") else { return false }
        return trimmed.allSatisfy { "|-: ".contains($0) }
    }

    /// The cells of a row, trimmed. `| a | b |` → ["a", "b"].
    public static func cells(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") {
            trimmed.removeFirst()
        }
        if trimmed.hasSuffix("|") {
            trimmed.removeLast()
        }
        return trimmed.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Every table in `text`: two or more `|` lines in a row whose second is a divider.
    public static func blocks(in text: String) -> [Block] {
        let string = text as NSString
        var lines: [NSRange] = []
        string.enumerateSubstrings(
            in: NSRange(location: 0, length: string.length),
            options: [.byLines, .substringNotRequired]
        ) { _, range, _, _ in lines.append(range) }
        var blocks: [Block] = []
        var index = 0
        while index < lines.count {
            guard isRow(string.substring(with: lines[index])), index + 1 < lines.count,
                  isDivider(string.substring(with: lines[index + 1]))
            else {
                index += 1
                continue
            }
            var end = index + 1
            while end + 1 < lines.count, isRow(string.substring(with: lines[end + 1])) {
                end += 1
            }
            let own = Array(lines[index ... end])
            let rows = own.enumerated().filter { $0.offset != 1 }.map { cells(string.substring(with: $0.element)) }
            let range = NSRange(location: own[0].location, length: own[own.count - 1].upperBound - own[0].location)
            blocks.append(Block(range: range, lines: own, divider: 1, rows: rows))
            index = end + 1
        }
        return blocks
    }

    /// The table the caret is in, if any.
    public static func block(at caret: Int, in text: String) -> Block? {
        blocks(in: text).first { caret >= $0.range.location && caret <= $0.range.upperBound }
    }

    /// A change to the text: what replaces `range`, and where the caret goes after.
    public struct Edit: Equatable, Sendable {
        public var range: NSRange
        public var replacement: String
        public var caret: Int
    }

    /// Tab: the next cell, or a new row after the last cell. ⇧Tab (`backwards`): the cell
    /// before. Nil when the caret isn't in a table.
    public static func moveCell(from caret: Int, in text: String, backwards: Bool = false) -> Edit? {
        guard let block = block(at: caret, in: text) else { return nil }
        let string = text as NSString
        let starts = cellStarts(block, string)
        if backwards {
            guard let previous = starts.last(where: { $0.end < caret }) ?? starts.first else { return nil }
            return Edit(range: NSRange(location: caret, length: 0), replacement: "", caret: previous.start)
        }
        if let next = starts.first(where: { $0.start > caret }) {
            return Edit(range: NSRange(location: caret, length: 0), replacement: "", caret: next.start)
        }
        return addRow(after: block.lines.count - 1, in: block, string)
    }

    /// ⌘↵: a new empty row under the caret's row.
    public static func addRow(at caret: Int, in text: String) -> Edit? {
        guard let block = block(at: caret, in: text) else { return nil }
        let row = block.lines.firstIndex { caret >= $0.location && caret <= $0.upperBound } ?? 0
        return addRow(after: max(row, block.divider), in: block, text as NSString)
    }

    /// ⌥→: a new column after the caret's, in every row.
    public static func addColumn(at caret: Int, in text: String) -> Edit? {
        guard let block = block(at: caret, in: text) else { return nil }
        let string = text as NSString
        let line = block.lines.first { caret >= $0.location && caret <= $0.upperBound } ?? block.lines[0]
        let before = string.substring(with: NSRange(location: line.location, length: caret - line.location))
        let column = max(0, before.count { $0 == "|" } - 1)
        var lines: [String] = []
        for (index, range) in block.lines.enumerated() {
            var cells = cells(string.substring(with: range))
            let filler = index == block.divider ? "---" : ""
            cells.insert(filler, at: min(column + 1, cells.count))
            lines.append(row(cells))
        }
        let replacement = lines.joined(separator: "\n")
        // The caret goes into the new cell on its row.
        let rowIndex = block.lines.firstIndex(of: line) ?? 0
        let offset = lines[..<rowIndex].reduce(0) { $0 + ($1 as NSString).length + 1 }
        let inRow = cellOffset(lines[rowIndex], column: column + 1)
        return Edit(range: block.range, replacement: replacement, caret: block.range.location + offset + inRow)
    }

    /// ⌫ at the start of an empty row removes the row. Nil otherwise.
    public static func removeEmptyRow(at caret: Int, in text: String) -> Edit? {
        guard let block = block(at: caret, in: text) else { return nil }
        let string = text as NSString
        guard let index = block.lines.firstIndex(where: { caret >= $0.location && caret <= $0.upperBound }),
              index > block.divider, cells(string.substring(with: block.lines[index])).allSatisfy(\.isEmpty)
        else { return nil }
        let line = block.lines[index]
        let previous = block.lines[index - 1]
        // Take the line break before the row with it, and land at the end of the row above.
        let range = NSRange(location: previous.upperBound, length: line.upperBound - previous.upperBound)
        return Edit(range: range, replacement: "", caret: max(previous.location, previous.upperBound - 2))
    }

    /// ↵ at the end of `| a | b |` typed on its own: adds the divider and an empty row, making it
    /// a table. Nil when the line isn't a lone header row.
    public static func startTable(at caret: Int, in text: String) -> Edit? {
        let string = text as NSString
        guard caret <= string.length else { return nil }
        let line = string.lineRange(for: NSRange(location: max(0, caret - (caret == string.length ? 0 : 0)), length: 0))
        var content = string.substring(with: line)
        if content.hasSuffix("\n") {
            content.removeLast()
        }
        let end = line.location + (content as NSString).length
        guard caret == end, isRow(content), !isDivider(content),
              content.trimmingCharacters(in: .whitespaces).hasSuffix("|"),
              block(at: caret, in: text) == nil
        else { return nil }
        let count = cells(content).count
        guard count >= 1 else { return nil }
        let divider = row(Array(repeating: "---", count: count))
        let empty = row(Array(repeating: "", count: count))
        return Edit(
            range: NSRange(location: caret, length: 0),
            replacement: "\n\(divider)\n\(empty)",
            caret: caret + 1 + (divider as NSString).length + 1 + 2
        )
    }

    // MARK: - Helpers

    /// `["a", "b"]` → `| a | b |`; an empty cell is two spaces, so the caret has room.
    static func row(_ cells: [String]) -> String {
        "| " + cells.map { $0.isEmpty ? " " : $0 }.joined(separator: " | ") + " |"
    }

    private static func addRow(after index: Int, in block: Block, _ string: NSString) -> Edit {
        let line = block.lines[index]
        let empty = row(Array(repeating: "", count: max(1, block.columns)))
        return Edit(
            range: NSRange(location: line.upperBound, length: 0),
            replacement: "\n" + empty,
            caret: line.upperBound + 1 + 2
        )
    }

    /// Where each cell's text starts and ends, skipping the divider line.
    private static func cellStarts(_ block: Block, _ string: NSString) -> [(start: Int, end: Int)] {
        var found: [(Int, Int)] = []
        for (index, line) in block.lines.enumerated() where index != block.divider {
            let text = string.substring(with: line) as NSString
            var location = 0
            while true {
                let bar = text.range(
                    of: "|",
                    options: [],
                    range: NSRange(location: location, length: text.length - location)
                )
                guard bar.location != NSNotFound else { break }
                let after = bar.upperBound
                let next = text.range(
                    of: "|",
                    options: [],
                    range: NSRange(location: after, length: text.length - after)
                )
                guard next.location != NSNotFound else { break }
                // The caret goes after the space that pads the cell.
                let start = min(after + 1, next.location)
                found.append((line.location + start, line.location + next.location))
                location = next.location
            }
        }
        return found
    }

    /// Where the text of cell `column` starts in `line`.
    private static func cellOffset(_ line: String, column: Int) -> Int {
        var bars = 0
        for (offset, char) in line.utf16.enumerated() where char == 0x7C {
            if bars == column {
                return offset + 2
            }
            bars += 1
        }
        return (line as NSString).length
    }
}
