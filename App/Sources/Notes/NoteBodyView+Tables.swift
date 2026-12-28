import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// The grid around a note's tables, and the keys that move through them (GGS-185).
extension NoteBodyView {
    func drawTables() {
        let text = string
        let blocks = NoteTable.blocks(in: text)
        guard !blocks.isEmpty else { return }
        NSColor(Color.Margin.borderRule).setStroke()
        for block in blocks {
            let rows = block.lines.enumerated().filter { $0.offset != block.divider }.map { tableRowRect($0.element) }
            guard let first = rows.first, let last = rows.last else { continue }
            let stops = NoteStyle.columnStops(block)
            let gap = NoteStyle.tableRowGap
            let left = textLeft
            let right = textLeft + (stops.last ?? 0)
            let top = first.minY - gap / 2
            let bottom = last.maxY + gap / 2
            let outline = NSBezierPath(
                roundedRect: NSRect(x: left + 0.5, y: top + 0.5, width: right - left - 1, height: bottom - top - 1),
                xRadius: 6,
                yRadius: 6
            )
            outline.lineWidth = 1
            outline.stroke()
            for pair in zip(rows, rows.dropFirst()) {
                let y = floor((pair.0.maxY + pair.1.minY) / 2) + 0.5
                line(from: NSPoint(x: left, y: y), to: NSPoint(x: right, y: y))
            }
            for stop in stops.dropFirst().dropLast() {
                let x = floor(textLeft + stop - NoteStyle.cellPadding) + 0.5
                line(from: NSPoint(x: x, y: top), to: NSPoint(x: x, y: bottom))
            }
        }
    }

    /// Tab, ⇧Tab, ↵, ⌥→ and ⌫ in a table. True when the key was used.
    func handleTableCommand(_ selector: Selector) -> Bool {
        let caret = selectedRange()
        guard caret.length == 0 else { return false }
        let edit: NoteTable.Edit? = switch selector {
        case #selector(NSResponder.insertTab(_:)): NoteTable.moveCell(from: caret.location, in: string)
        case #selector(NSResponder.insertBacktab(_:)): NoteTable.moveCell(
                from: caret.location,
                in: string,
                backwards: true
            )
        case #selector(NSResponder.insertNewline(_:)):
            NoteTable.addRow(at: caret.location, in: string) ?? NoteTable.startTable(at: caret.location, in: string)
        case #selector(NSResponder.moveWordRight(_:)): NoteTable.addColumn(at: caret.location, in: string)
        case #selector(NSResponder.deleteBackward(_:)): NoteTable.removeEmptyRow(at: caret.location, in: string)
        default: nil
        }
        guard let edit else { return false }
        if edit.range.length > 0 || !edit.replacement.isEmpty {
            insertText(edit.replacement, replacementRange: edit.range)
        }
        setSelectedRange(NSRange(location: min(edit.caret, (string as NSString).length), length: 0))
        return true
    }

    private func tableRowRect(_ line: NSRange) -> NSRect {
        let top = caretRect(at: line.location)
        let bottom = caretRect(at: max(line.location, NSMaxRange(line) - 1))
        return NSRect(x: textLeft, y: top.minY, width: 0, height: max(bottom.maxY, top.maxY) - top.minY)
    }

    private func line(from start: NSPoint, to end: NSPoint) {
        let path = NSBezierPath()
        path.move(to: start)
        path.line(to: end)
        path.lineWidth = 1
        path.stroke()
    }
}
