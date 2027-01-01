import AppKit
import MarginDesign
import MarginKit

/// Keeps Margin on the right display and at its top center, whatever happens to the
/// displays (GGS-94).
extension PanelController {
    func observeDisplays() {
        let workspace = NSWorkspace.shared.notificationCenter
        let app = NotificationCenter.default
        let changes: [(NotificationCenter, Notification.Name)] = [
            (app, NSApplication.didChangeScreenParametersNotification),
            (workspace, NSWorkspace.didWakeNotification),
            (workspace, NSWorkspace.screensDidWakeNotification),
            (workspace, NSWorkspace.activeSpaceDidChangeNotification),
        ]
        for (center, name) in changes {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.layoutForDisplays()
                    self?.displayChoiceChanged()
                    self?.checkBackdrop()
                }
            }
        }
        app.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.displayChoiceChanged() }
        }
        displayChoiceChanged()
    }

    /// The window while open: the panel, plus clear space under it for a toast.
    static func openWindowFrame(_ geometry: NotchGeometry, panelHeight: CGFloat, panelWidth: CGFloat) -> CGRect {
        geometry.openFrame(height: panelHeight + ToastMetrics.windowSpace, width: panelWidth)
    }

    /// Re-reads the displays and puts the window back where it belongs.
    func layoutForDisplays() {
        // No displays while they reconfigure: stay put until the next notification.
        guard let geometry = Self.currentGeometry() else { return }
        let frame = if model.isOpen {
            Self.openWindowFrame(geometry, panelHeight: model.openHeight, panelWidth: model.openWidth)
        } else if model.showsQuickActions {
            geometry.quickActionsFrame(
                rowSize: QuickActionsMetrics.rowSize,
                gap: QuickActionsMetrics.gap,
                margin: QuickActionsMetrics.margin
            )
        } else {
            geometry.closedFrame
        }
        // Mid-animation the window is larger than its resting frame; leave it alone unless
        // the display itself changed.
        guard geometry != model.geometry || !panel.frame.contains(frame) else { return }
        model.geometry = geometry
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }

    /// Follows the pointer between displays only while that setting is on and there's more than
    /// one, because hearing about every move of the pointer keeps the CPU awake.
    private func displayChoiceChanged() {
        let followsPointer = ShellPreferences.displayChoice == .pointer && NSScreen.screens.count > 1
        if followsPointer, pointerMonitor == nil {
            pointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
                MainActor.assumeIsolated { self?.followPointer() }
            }
            followPointer()
        } else if !followsPointer, let monitor = pointerMonitor {
            NSEvent.removeMonitor(monitor)
            pointerMonitor = nil
            layoutForDisplays()
        }
    }

    /// Never moves while the panel or Quick actions are showing.
    private func followPointer() {
        guard !model.isOpen, !model.showsQuickActions,
              !NSMouseInRect(NSEvent.mouseLocation, model.geometry.screenFrame, false)
        else { return }
        layoutForDisplays()
    }

    /// Geometry for the display Margin lives on, or nil when there are no displays.
    static func currentGeometry() -> NotchGeometry? {
        let screens = NSScreen.screens
        guard let index = ShellPreferences.displayChoice.index(
            in: screens.map(\.frame),
            pointer: NSEvent.mouseLocation
        ) else { return nil }
        let screen = screens[index]
        var safeAreaTop = screen.safeAreaInsets.top
        var leftWidth = screen.auxiliaryTopLeftArea?.width
        var rightWidth = screen.auxiliaryTopRightArea?.width
        #if DEBUG
            // `-MarginNoNotch YES` shows the no-notch pill on a Mac that has a notch.
            if UserDefaults.standard.bool(forKey: "MarginNoNotch") {
                safeAreaTop = 0
            }
            // App Store screenshots look the same from a Mac without a notch.
            if UserDefaults.standard.string(forKey: screenshotsKey) != nil, safeAreaTop == 0 {
                safeAreaTop = 32
                leftWidth = (screen.frame.width - 185) / 2
                rightWidth = leftWidth
            }
        #endif
        return NotchGeometry(
            screenFrame: screen.frame,
            safeAreaTop: safeAreaTop,
            auxiliaryTopLeftWidth: leftWidth,
            auxiliaryTopRightWidth: rightWidth,
            metrics: NotchMetrics.geometryMetrics
        )
    }

    /// Stands in until the first display shows up.
    static let noDisplayGeometry = NotchGeometry(
        screenFrame: .zero,
        safeAreaTop: 0,
        auxiliaryTopLeftWidth: nil,
        auxiliaryTopRightWidth: nil,
        metrics: NotchMetrics.geometryMetrics
    )
}
