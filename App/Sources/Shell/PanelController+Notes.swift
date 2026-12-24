import AppKit
import MarginKit

/// The Notes pages' keys.
extension PanelController {
    /// ⌘N makes a note and ⌘F searches them, while Notes is showing. Returns true when handled.
    func handleNotesKey(_ key: String?) -> Bool {
        guard model.router.current.section == .notes else { return false }
        switch key {
        case "n":
            notes.saveOpenNote()
            model.router.push(.note(id: notes.newNoteID().uuidString))
        case "f":
            if case .note = model.router.current {
                model.router.back()
            }
            notes.isSearchFocused = true
        default:
            return false
        }
        return true
    }

    /// ⌘↵ on a note's line makes it a to-do in Today, or checks one; ⌘⇧↵ picks the list.
    func handleNoteLineKey(_ event: NSEvent) -> Bool {
        guard case .note = model.router.current, let editor = notes.editor,
              panel.firstResponder === editor.textView,
              [KeyCode.returnKey, KeyCode.keypadEnter].contains(event.keyCode)
        else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard modifiers == .command || modifiers == [.command, .shift] else { return false }
        return editor.commandReturn(choosingList: modifiers.contains(.shift))
    }

    /// A click in the panel outside the note's text closes its `[[` or list picker, so a
    /// half-typed `[[` doesn't keep its list open. Clicks in the picker's own window pass.
    func notePickerClickMonitor() -> Any? {
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated { self?.closeNotePickers(clickedAt: event) }
            return event
        }
    }

    private func closeNotePickers(clickedAt event: NSEvent) {
        guard event.window === panel, let editor = notes.editor,
              editor.linkPicker != nil || editor.listPicker != nil
        else { return }
        if let view = editor.textView, view.bounds.contains(view.convert(event.locationInWindow, from: nil)) {
            return
        }
        editor.linkPicker = nil
        editor.listPicker = nil
    }

    /// Esc in a note: closes the `[[` list, then stops typing and selects Back, so the next
    /// Esc closes the panel.
    func leaveNote() -> Bool {
        guard case .note = model.router.current, let editor = notes.editor else { return false }
        if editor.linkPicker != nil || editor.listPicker != nil {
            editor.linkPicker = nil
            editor.listPicker = nil
            return true
        }
        guard panel.firstResponder is NSTextView else { return false }
        editor.saveNow()
        panel.makeFirstResponder(nil)
        model.keys.select(.back, byKey: true)
        return true
    }
}
