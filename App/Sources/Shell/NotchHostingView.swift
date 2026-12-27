import AppKit
import MarginDesign
import SwiftUI

/// The chin popping out of the notch at launch, and back in on quit.
enum LaunchMotion {
    static let chinOut = Animation.spring(duration: 0.35, bounce: 0.3).delay(0.25)
    static let markIn = Motion.pop.delay(0.45)
    static let markOut = Animation.easeIn(duration: 0.14)
    static let chinIn = Animation.easeIn(duration: 0.18).delay(0.1)
    /// How long the open panel gets to close before the chin retracts.
    static let panelCloseTime: TimeInterval = 0.3
    /// `markOut` and `chinIn` together, plus a frame or two.
    static let quitTime: TimeInterval = 0.32
}

enum KeyCode {
    static let escape: UInt16 = 53
    static let returnKey: UInt16 = 36
    static let keypadEnter: UInt16 = 76
    static let tab: UInt16 = 48
    static let space: UInt16 = 49
    static let delete: UInt16 = 51
    static let upArrow: UInt16 = 126
    static let downArrow: UInt16 = 125
    static let leftArrow: UInt16 = 123
    static let rightArrow: UInt16 = 124
}

/// Hosts the notch view. Accepts the first click even though another app is active, and
/// reports when the pointer enters or leaves the window, whether or not Margin is active.
final class NotchHostingView<Content: View>: NSHostingView<Content> {
    var onHoverChange: ((Bool) -> Void)?
    private var hoverArea: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea {
            removeTrackingArea(hoverArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        if event.trackingArea === hoverArea {
            onHoverChange?(true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if event.trackingArea === hoverArea {
            onHoverChange?(false)
        }
    }
}
