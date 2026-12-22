import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// Whole lines picked in the note's left margin (spec N2): a click picks one, dragging or
/// shift-clicking picks the lines between, and a right-click opens what can be done to them.
extension NoteBodyView {
    /// Where the text starts, right of the margin.
    var textLeft: CGFloat {
        textContainerOrigin.x
    }

    /// Where the text ends.
    var textRight: CGFloat {
        bounds.maxX - textContainerOrigin.x
    }

    /// The lines picked, when the selection is exactly whole lines.
    var lineBlock: NSRange? {
        let selection = selectedRange()
        guard selection.length > 0 else { return nil }
        return NoteLineBlock.lines(touching: selection, in: string) == selection ? selection : nil
    }

    /// The line at a height in the view, with its line break.
    func line(atY y: CGFloat) -> NSRange {
        let index = characterIndexForInsertion(at: NSPoint(x: textLeft + 1, y: y))
        let text = string as NSString
        return text.paragraphRange(for: NSRange(location: min(max(index, 0), text.length), length: 0))
    }

    /// A click in the margin picks its line. Shift picks from the lines already picked, or
    /// the caret's, to this one; dragging picks the lines it passes over.
    func selectLines(from event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        let caretLine = (string as NSString).paragraphRange(for: NSRange(location: selectedRange().location, length: 0))
        let anchor = event.modifierFlags.contains(.shift) ? lineBlock ?? caretLine : line(atY: point.y)
        setSelectedRange(NSUnionRange(anchor, line(atY: point.y)))
        while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]),
              next.type == .leftMouseDragged
        {
            let dragged = convert(next.locationInWindow, from: nil)
            setSelectedRange(NSUnionRange(anchor, line(atY: dragged.y)))
            autoscroll(with: next)
        }
    }

    /// A right-click on lines already picked keeps them; anywhere else picks the line under it.
    func pickLines(for event: NSEvent) {
        window?.makeFirstResponder(self)
        let clicked = line(atY: convert(event.locationInWindow, from: nil).y)
        let selection = selectedRange()
        let picked = NoteLineBlock.lines(touching: selection, in: string)
        if selection.length > 0, NSLocationInRange(clicked.location, picked) {
            setSelectedRange(picked)
        } else {
            setSelectedRange(clicked)
        }
    }

    /// Picked lines are tinted whole, rather than behind their letters.
    func updateSelectionLook() {
        let color = lineBlock == nil ? NSColor(Color.Margin.stateHover) : NSColor.clear
        if selectedTextAttributes[.backgroundColor] as? NSColor != color {
            selectedTextAttributes = [.backgroundColor: color]
        }
        needsDisplay = true
    }

    /// Picked lines tinted, and a handle in the margin by each, and by the line under the
    /// pointer.
    func drawLineSelection() {
        let text = string as NSString
        var handles: [(NSRange, isPicked: Bool)] = []
        if let block = lineBlock {
            var location = block.location
            while location < NSMaxRange(block) {
                let line = text.paragraphRange(for: NSRange(location: location, length: 0))
                let rect = lineRect(line).insetBy(dx: -6, dy: -3)
                NSColor(Color.Margin.accentHighlighter).withAlphaComponent(0.14).setFill()
                NSBezierPath(roundedRect: rect, xRadius: Size.radiusMd, yRadius: Size.radiusMd).fill()
                handles.append((line, true))
                location = NSMaxRange(line)
            }
        }
        if let hovered = hoveredMargin, hovered <= text.length,
           !handles.contains(where: { $0.0.location == hovered })
        {
            handles.append((text.paragraphRange(for: NSRange(location: hovered, length: 0)), false))
        }
        for (line, isPicked) in handles {
            drawHandle(at: caretRect(at: line.location).midY, isPicked: isPicked)
        }
    }

    // MARK: - Private

    /// Where a line is drawn, across the text's width.
    private func lineRect(_ line: NSRange) -> NSRect {
        let text = string as NSString
        let hasBreak = line.length > 0 && text.character(at: NSMaxRange(line) - 1) == 10
        let top = caretRect(at: line.location)
        let bottom = caretRect(at: NSMaxRange(line) - (hasBreak ? 1 : 0))
        return NSRect(
            x: textLeft,
            y: top.minY,
            width: textRight - textLeft,
            height: max(bottom.maxY, top.maxY) - top.minY
        )
    }

    /// Six dots, two across, like a grip.
    private func drawHandle(at midY: CGFloat, isPicked: Bool) {
        guard midY.isFinite, midY != 0 else { return }
        NSColor(isPicked ? Color.Margin.accentHighlighter : Color.Margin.textMuted).setFill()
        let dot: CGFloat = 2.5
        let left = textLeft - 13
        for row in -1 ... 1 {
            for column in 0 ... 1 {
                let x = left + CGFloat(column) * 4.5
                let y = midY + CGFloat(row) * 4.5 - dot / 2
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: dot, height: dot)).fill()
            }
        }
    }
}
