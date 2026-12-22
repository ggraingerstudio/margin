import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// A note's to-do lines in its text view: their checkboxes, list tags and hidden ids
/// (spec N2, Figma N2.1 51:6117).
extension NoteBodyView {
    /// Shows text saved from elsewhere, changing only what differs so the caret stays put.
    /// Typing's undo can't reach back past it.
    func show(_ new: String) {
        let old = string as NSString
        let next = new as NSString
        var start = 0
        while start < min(old.length, next.length), old.character(at: start) == next.character(at: start) {
            start += 1
        }
        var end = 0
        while end < min(old.length, next.length) - start,
              old.character(at: old.length - 1 - end) == next.character(at: next.length - 1 - end)
        {
            end += 1
        }
        let replaced = NSRange(location: start, length: old.length - start - end)
        let replacement = next.substring(with: NSRange(location: start, length: next.length - start - end))
        var selection = selectedRange()
        if selection.location >= NSMaxRange(replaced) {
            selection.location += next.length - old.length
        } else if selection.location > start {
            selection = NSRange(location: start + (replacement as NSString).length, length: 0)
        }
        textStorage?.replaceCharacters(in: replaced, with: replacement)
        undoManager?.removeAllActions()
        setSelectedRange(NSRange(location: min(selection.location, next.length), length: 0))
        invalidateIntrinsicContentSize()
    }

    /// Checks or unchecks the checkbox on the line at `location`, as typing would.
    func setCheckbox(_ isChecked: Bool, lineAt location: Int) {
        guard let box = checkboxMark(onLineAt: location) else { return }
        let selection = selectedRange()
        insertText(isChecked ? "x" : " ", replacementRange: box)
        setSelectedRange(selection)
    }

    /// A click on a line's box checks or unchecks it. False when the click wasn't on one.
    func toggleCheckbox(at point: NSPoint) -> Bool {
        let index = characterIndexForInsertion(at: point)
        guard let isChecked = NoteText.checkbox(at: index, in: string),
              let mark = checkboxMark(onLineAt: index)
        else { return false }
        let box = caretRect(at: mark.location - 1).union(caretRect(at: mark.location + 1))
        guard box.insetBy(dx: -4, dy: -2).contains(point) else { return false }
        setCheckbox(!isChecked, lineAt: index)
        return true
    }

    /// Margin's rounded checkbox, the same as in lists, where each box's character is.
    func drawCheckboxes() {
        guard let storage = textStorage,
              let open = NSImage(named: "icon-checkbox"),
              let done = NSImage(named: "icon-checkbox-done")
        else { return }
        let side: CGFloat = 15
        storage.enumerateAttribute(.noteGlyph, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            guard let glyph = value as? String, glyph == "☐" || glyph == "☑" else { return }
            let start = caretRect(at: range.location)
            guard start != .zero else { return }
            // From where the box's character starts, so it never hangs past the left edge.
            let box = NSRect(
                x: max(start.minX, 1).rounded(),
                y: (start.midY - side / 2).rounded(),
                width: side,
                height: side
            )
            if glyph == "☑" {
                done.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            } else {
                Self.draw(open, in: box, tint: NSColor(Color.Margin.textMuted))
            }
        }
    }

    private static func draw(_ image: NSImage, in rect: NSRect, tint: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        tint.setFill()
        rect.fill(using: .sourceAtop)
        context.endTransparencyLayer()
        context.restoreGState()
    }

    /// Each to-do line's list tag, "→ Today", and where it's drawn.
    func todoTags() -> [TodoTag] {
        NoteText.todoLines(in: string).compactMap { line in
            guard let todo = todos[line.id] else { return nil }
            let row = caretRect(at: max(line.line.location, line.marker.location - 1))
            let isOpen = todo.state == .open
            let isHovered = line.id == hoveredTag
            let isHeld = hold?.lineIDs.contains(line.id) == true
            let color = isHeld ? Color.Margin.statusOverdue
                : isHovered ? Color.Margin.textPrimary : isOpen ? Color.Margin.textMuted : Color.Margin.textDim
            let label = NSAttributedString(string: isHeld ? "Keep holding…" : "→ \(todo.listTitle)", attributes: [
                .font: NoteStyle.font(.monoMeta),
                .foregroundColor: NSColor(color),
            ])
            let width = min(ceil(label.size().width) + 16, NoteStyle.todoTagRoom - 8)
            return TodoTag(
                lineID: line.id,
                rect: NSRect(x: bounds.maxX - width, y: row.midY - 9, width: width, height: 18),
                label: label
            )
        }
    }

    /// A click on a to-do's list tag opens the list picker, to move the to-do (N2). False
    /// when the click wasn't on one.
    func clickTodoTag(at point: NSPoint) -> Bool {
        guard let tag = todoTags().first(where: { $0.rect.contains(point) }) else { return false }
        window?.makeFirstResponder(self)
        onTodoTagClick?(tag.lineID, tag.rect)
        return true
    }

    /// Each to-do line's list on its right: "→ Today". A click on it changes the list.
    func drawTodoTags() {
        for todoTag in todoTags() {
            let (lineID, tag, label) = (todoTag.lineID, todoTag.rect, todoTag.label)
            if lineID == hoveredTag {
                NSColor(Color.Margin.bgRaised).setFill()
                NSBezierPath(roundedRect: tag, xRadius: 9, yRadius: 9).fill()
            }
            let shape = NSBezierPath(roundedRect: tag.insetBy(dx: 0.5, dy: 0.5), xRadius: 8.5, yRadius: 8.5)
            NSColor(Color.Margin.borderRule).setStroke()
            shape.lineWidth = 1
            shape.stroke()
            label.draw(
                with: tag.insetBy(dx: 8, dy: 0).offsetBy(dx: 0, dy: (18 - label.size().height) / 2),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
            )
        }
    }

    /// "⌘↵ make it a todo" at the end of the line being written, when there's room
    /// (Figma N2.1).
    func drawCaretHint() {
        let caret = selectedRange()
        guard window?.firstResponder === self, caret.length == 0,
              NoteText.promote(lineAt: caret.location, in: string, id: "aaaaaa") != nil
        else { return }
        let text = string as NSString
        let line = text.lineRange(for: NSRange(location: caret.location, length: 0))
        let end = NSMaxRange(line) - (text.substring(with: line).hasSuffix("\n") ? 1 : 0)
        let row = caretRect(at: end)
        let font = NoteStyle.font(.monoMeta)
        let hint = NSMutableAttributedString(string: "⌘↵", attributes: [
            .font: font,
            .foregroundColor: NSColor(Color.Margin.accentHighlighter),
        ])
        hint.append(NSAttributedString(string: " make it a todo", attributes: [
            .font: font,
            .foregroundColor: NSColor(Color.Margin.textMuted),
        ]))
        let size = hint.size()
        guard row.maxX + 24 + size.width <= bounds.maxX else { return }
        hint.draw(at: NSPoint(x: bounds.maxX - size.width, y: row.midY - size.height / 2))
    }

    /// Keeps the caret out of a to-do line's hidden id: it stops before it, or jumps over it
    /// when moving on.
    static func caretOutsideTodoIDs(from old: NSRange, to new: NSRange, in text: String) -> NSRange {
        guard new.length == 0 else { return new }
        let length = (text as NSString).length
        for line in NoteText.todoLines(in: text) {
            let marker = line.marker
            guard new.location > marker.location, new.location <= NSMaxRange(marker) else { continue }
            if old.location == marker.location, new.location > old.location {
                return NSRange(location: min(NSMaxRange(marker) + 1, length), length: 0)
            }
            return NSRange(location: marker.location, length: 0)
        }
        return new
    }

    /// An edit may take a to-do line's id away whole, but not cut into it.
    static func editKeepsTodoIDs(_ range: NSRange, in text: String) -> Bool {
        NoteText.todoLines(in: text).allSatisfy { line in
            let marker = line.marker
            let cuts = NSIntersectionRange(range, marker).length > 0
                || (range.location > marker.location && range.location < NSMaxRange(marker))
            return !cuts || NSIntersectionRange(range, marker) == marker
        }
    }

    /// The ` ` or `x` inside a line's `[ ]`.
    private func checkboxMark(onLineAt location: Int) -> NSRange? {
        let text = string as NSString
        guard location <= text.length, NoteText.checkbox(at: location, in: string) != nil else { return nil }
        let line = text.lineRange(for: NSRange(location: location, length: 0))
        let open = text.range(of: "[", options: [], range: line)
        guard open.location != NSNotFound else { return nil }
        return NSRange(location: open.location + 1, length: 1)
    }
}

/// A to-do line's list tag, "→ Today", as drawn.
struct TodoTag {
    var lineID: String
    var rect: NSRect
    var label: NSAttributedString
}
