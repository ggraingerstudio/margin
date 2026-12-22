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
