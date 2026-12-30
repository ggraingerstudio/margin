import AppKit
import MarginKit

/// The `/` menu at the start of a line (N7): what's typed after the `/` filters it; ↑ ↓ move,
/// ↵ or Tab picks, Esc closes it and keeps the `/`.
extension NoteTextView.Coordinator {
    func updateSlashPicker(in view: NoteBodyView) {
        let editor = parent.editor
        let caret = view.selectedRange()
        guard caret.length == 0, view.window?.firstResponder === view,
              let open = NoteSlash.open(in: view.string, caret: caret.location)
        else {
            editor.slashPicker = nil
            editor.slashDismissedAt = nil
            return
        }
        guard editor.slashDismissedAt != open.start else { return }
        let items = NoteSlash.matches(open.query)
        let highlighted = editor.slashPicker?.query == open.query ? editor.slashPicker?.highlighted ?? 0 : 0
        editor.slashPicker = SlashPicker(
            start: open.start,
            query: open.query,
            items: items,
            highlighted: min(highlighted, max(0, items.count - 1)),
            caret: view.caretRect(at: caret.location)
        )
    }

    func handleSlashPicker(_ selector: Selector, in view: NSTextView) -> Bool {
        guard var picker = parent.editor.slashPicker else { return false }
        switch selector {
        case #selector(NSResponder.moveDown(_:)):
            picker.highlighted = min(picker.highlighted + 1, max(0, picker.items.count - 1))
        case #selector(NSResponder.moveUp(_:)):
            picker.highlighted = max(picker.highlighted - 1, 0)
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
            guard let item = picker.highlightedItem else { return false }
            NoteTextView.insertSlash(item, picker: picker, in: view)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            // Closes the menu and keeps the `/` as typed.
            parent.editor.slashDismissedAt = picker.start
            parent.editor.slashPicker = nil
            return true
        default:
            return false
        }
        parent.editor.slashPicker = picker
        VoiceOver.say(picker.items.map(\.title), at: picker.highlighted)
        return true
    }
}

extension NoteTextView {
    /// Replaces the `/word` with what the line becomes, and puts the caret where typing goes.
    static func insertSlash(_ item: NoteSlash.Item, picker: SlashPicker, in view: NSTextView) {
        let caret = view.selectedRange().location
        let range = NSRange(location: picker.start, length: max(0, caret - picker.start))
        view.insertText(item.markdown, replacementRange: range)
        if let offset = item.caret {
            view.setSelectedRange(NSRange(location: picker.start + offset, length: 0))
        }
    }
}
