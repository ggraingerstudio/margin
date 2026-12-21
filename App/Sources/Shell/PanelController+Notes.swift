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

    /// Esc in a note: closes the `[[` list, then stops typing and selects Back, so the next
    /// Esc closes the panel.
    func leaveNote() -> Bool {
        guard case .note = model.router.current, let editor = notes.editor else { return false }
        if editor.linkPicker != nil {
            editor.linkPicker = nil
            return true
        }
        guard panel.firstResponder is NSTextView else { return false }
        editor.saveNow()
        panel.makeFirstResponder(nil)
        model.keys.select(.back, byKey: true)
        return true
    }
}
