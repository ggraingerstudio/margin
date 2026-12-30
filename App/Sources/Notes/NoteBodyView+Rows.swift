import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// Delete held on linked to-do lines: they go once it's held long enough.
struct TodoHold {
    var lineIDs: Set<String>
    var started: Date
    /// What's taken out when the hold completes.
    var range: NSRange
    var keyCode: UInt16
}

/// What a Delete does to linked to-dos.
enum HoldTarget: Equatable {
    /// Touches none: an ordinary delete.
    case none
    /// At the edge of a to-do that still has words: nothing, so it isn't merged or unboxed.
    case blocked
    /// Held to take out these lines and their tasks.
    case hold(Set<String>, NSRange)
}

/// A linked to-do's row, as drawn.
struct LinkedTodoRow {
    var lineID: String
    var rect: NSRect
}

/// Linked to-do lines drawn as rows, like tasks in a list, and deleted by holding Delete
/// (spec N2). A line's task goes with it, so a slip of the key can't take it.
extension NoteBodyView {
    /// How long Delete is held to take out a linked to-do: the same as the menus' Delete.
    static let holdTime: TimeInterval = 0.9

    func todoRows() -> [LinkedTodoRow] {
        let text = string as NSString
        return NoteText.todoLines(in: string).compactMap { line in
            guard todos[line.id] != nil else { return nil }
            let top = caretRect(at: line.line.location)
            let bottom = caretRect(at: line.marker.location)
            guard top != .zero else { return nil }
            let paragraph = text.paragraphRange(for: line.line)
            let style = textStorage?.attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil)
                as? NSParagraphStyle
            let left = textLeft + max(
                (style?.firstLineHeadIndent ?? NoteStyle.todoRowInset) - NoteStyle.todoRowInset,
                0
            )
            let inset = NoteStyle.todoRowInset / 2
            let rect = NSRect(
                x: left,
                y: top.minY - inset,
                width: textRight - left,
                height: max(bottom.maxY, top.maxY) - top.minY + inset * 2
            )
            return LinkedTodoRow(lineID: line.id, rect: rect)
        }
    }

    /// Under the text: each row's card, lighter under the pointer, filling red while Delete
    /// is held on it.
    func drawTodoRows() {
        let progress = hold.map { min(Date().timeIntervalSince($0.started) / Self.holdTime, 1) } ?? 0
        for row in todoRows() {
            let shape = NSBezierPath(roundedRect: row.rect, xRadius: Size.radiusMd, yRadius: Size.radiusMd)
            NSColor(row.lineID == hoveredRow ? Color.Margin.stateHover : Color.Margin.bgRaised).setFill()
            shape.fill()
            if hold?.lineIDs.contains(row.lineID) == true {
                NSGraphicsContext.saveGraphicsState()
                shape.addClip()
                NSColor(Color.Margin.statusOverdue).withAlphaComponent(0.35).setFill()
                NSRect(x: row.rect.minX, y: row.rect.minY, width: row.rect.width * progress, height: row.rect.height)
                    .fill()
                NSGraphicsContext.restoreGraphicsState()
            }
        }
    }

    /// Delete or forward delete that would take out a linked to-do starts a hold instead.
    /// True when the key was taken.
    func holdDelete(_ event: NSEvent) -> Bool {
        let backspace: UInt16 = 51
        let forward: UInt16 = 117
        guard event.keyCode == backspace || event.keyCode == forward,
              event.modifierFlags.isDisjoint(with: [.command, .option, .control])
        else { return false }
        if hold != nil || spentKey == event.keyCode {
            // Key repeat while holding: keep holding.
            return true
        }
        let target = holdTarget(forward: event.keyCode == forward)
        guard case let .hold(ids, range) = target else { return target == .blocked }
        guard !event.isARepeat else { return true }
        hold = TodoHold(lineIDs: ids, started: Date(), range: range, keyCode: event.keyCode)
        holdTimer?.invalidate()
        holdTimer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.holdTick() }
        }
        return true
    }

    /// Letting go before the bar fills keeps the to-do.
    func releaseDelete(_ event: NSEvent) -> Bool {
        if spentKey == event.keyCode {
            spentKey = nil
            return true
        }
        guard let hold, event.keyCode == hold.keyCode else { return false }
        cancelHold()
        return true
    }

    func cancelHold() {
        holdTimer?.invalidate()
        holdTimer = nil
        hold = nil
    }

    private func holdTick() {
        guard let hold else { return cancelHold() }
        needsDisplay = true
        guard Date().timeIntervalSince(hold.started) >= Self.holdTime else { return }
        cancelHold()
        spentKey = hold.keyCode
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        insertText("", replacementRange: hold.range)
    }

    /// The linked lines a delete would take out, and what to remove.
    private func holdTarget(forward: Bool) -> HoldTarget {
        let lines = NoteText.todoLines(in: string).filter { todos[$0.id] != nil }
        let selection = selectedRange()
        let text = string as NSString
        if selection.length > 0 {
            let hit = lines.filter { NSIntersectionRange($0.marker, selection).length > 0 }
            guard !hit.isEmpty else { return .none }
            // The whole lines, so no half-line is left with its task gone.
            let union = hit.reduce(selection) { NSUnionRange($0, text.paragraphRange(for: $1.line)) }
            return .hold(Set(hit.map(\.id)), union)
        }
        let caret = selection.location
        for line in lines {
            let start = NoteLists.item(at: line.line.location, in: string)?.contentStart ?? line.line.location
            let atStart = !forward && caret == start
            let atEnd = forward && caret == line.marker.location
            guard atStart || atEnd else { continue }
            // Its words go first, a key at a time; only an empty to-do is held to delete.
            let words = text.substring(with: NSRange(location: start, length: max(line.marker.location - start, 0)))
            guard words.trimmingCharacters(in: .whitespaces).isEmpty else { return .blocked }
            return .hold([line.id], text.paragraphRange(for: line.line))
        }
        return .none
    }

    /// Long to-dos are cut in the middle with "…", except the one the caret is in, which wraps so all of it can
    /// be read and written.
    func wrapCaretTodo() {
        guard let storage = textStorage else { return }
        let text = string as NSString
        let caret = selectedRange()
        var changes: [(NSRange, NSParagraphStyle)] = []
        for line in NoteText.todoLines(in: string) {
            let paragraph = text.paragraphRange(for: line.line)
            let isCaretLine = NSLocationInRange(caret.location, paragraph)
                || (caret.location == NSMaxRange(paragraph) && caret.location == text.length)
            let mode: NSLineBreakMode = isCaretLine ? .byWordWrapping : .byTruncatingMiddle
            guard let style = storage.attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil)
                as? NSParagraphStyle, style.lineBreakMode != mode,
                let copy = style.mutableCopy() as? NSMutableParagraphStyle
            else { continue }
            copy.lineBreakMode = mode
            changes.append((paragraph, copy))
        }
        guard !changes.isEmpty else { return }
        storage.beginEditing()
        for (range, style) in changes {
            storage.addAttribute(.paragraphStyle, value: style, range: range)
        }
        storage.endEditing()
    }
}
