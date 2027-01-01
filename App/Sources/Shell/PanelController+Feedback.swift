import AppKit
import MarginKit

/// The Send feedback form's keys and clicks.
extension PanelController {
    /// ⌘↵ sends, and ⌘V takes a picture from the clipboard. Returns true when handled.
    func handleFeedbackKey(_ event: NSEvent) -> Bool {
        guard model.router.current == .feedback,
              event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command
        else { return false }
        if [KeyCode.returnKey, KeyCode.keypadEnter].contains(event.keyCode) {
            if feedback.send() {
                model.router.back()
            }
            return true
        }
        return event.charactersIgnoringModifiers == "v" && feedback.pasteScreenshot()
    }

    /// Closes the panel, unless the click was in the form's file dialog, which macOS runs as
    /// another app.
    func clickedOutside() {
        guard !feedback.isChoosingFile else { return }
        close()
    }
}
