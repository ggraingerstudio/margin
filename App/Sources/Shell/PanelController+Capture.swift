import AppKit
import MarginKit

/// Home's capture field: its suggestions, ⇧↵ for a note, and ⌫ to take away the `/n` or `/t` tag.
extension PanelController {
    /// Returns true when handled.
    func handleCaptureKey(_ event: NSEvent) -> Bool {
        guard case .home = model.router.current, home.isCapturing, home.newListTitle == nil,
              let field = panel.firstResponder as? NSTextView, !field.hasMarkedText()
        else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let isReturn = [KeyCode.returnKey, KeyCode.keypadEnter].contains(event.keyCode)
        if event.keyCode == KeyCode.space, modifiers.isEmpty, home.lockTypedCommand() {
            return true
        }
        if home.suggestions != nil, modifiers.isEmpty {
            switch event.keyCode {
            case KeyCode.upArrow: home.moveSuggestion(by: -1)
            case KeyCode.downArrow: home.moveSuggestion(by: 1)
            case KeyCode.tab, KeyCode.returnKey, KeyCode.keypadEnter:
                if !event.isARepeat {
                    home.pickSuggestion()
                }
            default: return false
            }
            return true
        }
        if isReturn, modifiers == .shift {
            home.saveDraftAsNote()
            return true
        }
        if event.keyCode == KeyCode.delete, modifiers.isEmpty {
            return home.unlockMode()
        }
        return false
    }
}
