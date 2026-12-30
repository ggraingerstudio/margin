import AppKit

/// The only window Margin has: a borderless, non-activating panel over the notch.
///
/// It sits above the menu bar on every Space and over full-screen apps, is skipped by ⌘`,
/// and can take key focus for typing without making Margin the active app, so the app you
/// were in keeps focus when it closes.
final class NotchPanel: NSPanel {
    /// A text field or note just took the cursor.
    var onTextFocus: (() -> Void)?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        // VoiceOver reads a borderless panel over the menu bar as "system dialog". A title and
        // a plain window role make it "Margin, window" instead.
        title = "Margin"
        setAccessibilityTitle("Margin")
        setAccessibilityLabel("Margin")
    }

    override func accessibilitySubrole() -> NSAccessibility.Subrole? {
        .standardWindow
    }

    @discardableResult
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        let accepted = super.makeFirstResponder(responder)
        if accepted, firstResponder is NSTextView {
            onTextFocus?()
        }
        return accepted
    }

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }
}
