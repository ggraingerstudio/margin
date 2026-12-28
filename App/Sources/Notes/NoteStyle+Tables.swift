import AppKit
import MarginDesign
import MarginKit
import SwiftUI

extension NSAttributedString.Key {
    /// A table line (GGS-185): where its table starts in the text.
    static let noteTable = NSAttributedString.Key("margin.noteTable")
}

/// Tables are Markdown in the text. On screen each `|` becomes a tab to its column, columns
/// are as wide as their widest cell, the header row is bold and the `| --- |` line folds away.
/// NoteBodyView draws the hairlines.
extension NoteStyle {
    /// Room on each side of a cell's words.
    static let cellPadding: CGFloat = 10
    static let tableRowGap: CGFloat = 12

    /// `range`, grown to take in every table it touches: a cell's width changes its whole column.
    static func rangeIncludingTables(_ range: NSRange, in text: String) -> NSRange {
        NoteTable.blocks(in: text).reduce(range) { range, block in
            NSIntersectionRange(range, block.range).length > 0 || NSLocationInRange(range.location, block.range)
                ? NSUnionRange(range, (text as NSString).paragraphRange(for: block.range))
                : range
        }
    }

    static func styleTables(in storage: NSTextStorage, range: NSRange) {
        storage.removeAttribute(.noteTable, range: range)
        let text = storage.string as NSString
        for block in NoteTable.blocks(in: storage.string) where NSIntersectionRange(block.range, range).length > 0 {
            let stops = columnStops(block)
            for (index, line) in block.lines.enumerated() {
                storage.addAttribute(.noteTable, value: block.range.location, range: line)
                storage.removeAttribute(.notePlain, range: line)
                guard index != block.divider else {
                    hideDivider(line, in: storage)
                    continue
                }
                let style = NSMutableParagraphStyle()
                style.tabStops = stops.map { NSTextTab(textAlignment: .left, location: $0) }
                style.defaultTabInterval = 0
                style.paragraphSpacing = tableRowGap
                style.lineBreakMode = .byTruncatingTail
                storage.addAttribute(.paragraphStyle, value: style, range: line)
                if index == 0 {
                    storage.addAttribute(.font, value: font(.bodyStrong), range: line)
                }
                storage.addAttribute(.foregroundColor, value: NSColor(Color.Margin.textPrimary), range: line)
                // Each `|` is drawn as a tab, so the words line up in columns.
                let content = text.substring(with: line) as NSString
                var search = NSRange(location: 0, length: content.length)
                while true {
                    let bar = content.range(of: "|", options: [], range: search)
                    guard bar.location != NSNotFound else { break }
                    storage.addAttribute(
                        .noteGlyph,
                        value: "\t",
                        range: NSRange(location: line.location + bar.location, length: 1)
                    )
                    search = NSRange(location: bar.upperBound, length: content.length - bar.upperBound)
                }
            }
        }
    }

    /// Where each column starts, then where the table ends: the first `|` tabs to the first.
    static func columnStops(_ block: NoteTable.Block) -> [CGFloat] {
        let body = font(.body)
        let strong = font(.bodyStrong)
        var widths = Array(repeating: CGFloat(24), count: block.columns)
        for (row, cells) in block.rows.enumerated() {
            for (column, cell) in cells.enumerated() where column < widths.count {
                let width = (cell as NSString).size(withAttributes: [.font: row == 0 ? strong : body]).width
                widths[column] = max(widths[column], ceil(width))
            }
        }
        var stops: [CGFloat] = [cellPadding]
        for width in widths {
            stops.append(stops[stops.count - 1] + width + cellPadding * 2)
        }
        return stops
    }

    /// The divider takes almost no room; the hairline under the header stands for it.
    private static func hideDivider(_ line: NSRange, in storage: NSTextStorage) {
        let style = NSMutableParagraphStyle()
        style.maximumLineHeight = 1
        style.minimumLineHeight = 1
        style.paragraphSpacing = 0
        storage.addAttributes([
            .font: NSFont.systemFont(ofSize: 0.01),
            .foregroundColor: NSColor.clear,
            .paragraphStyle: style,
        ], range: line)
    }
}
