import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// Owns the notch panel: where it sits, opening and closing it, and closing it on Esc or a
/// click outside. See spec § Notch shell & global nav and GGS-91.
@MainActor
final class PanelController {
    private let panel: NotchPanel
    private let model: NotchModel
    private var eventMonitors: [Any] = []
    private var screenObserver: NSObjectProtocol?
    private var isOpening = false

    var isOpen: Bool {
        model.isOpen
    }

    init() {
        let geometry = Self.currentGeometry()
        model = NotchModel(geometry: geometry)
        panel = NotchPanel(contentRect: geometry.closedFrame)

        let hosting = FirstClickHostingView(rootView: NotchView(model: model, onTapClosed: { [weak self] in
            self?.open()
        }))
        hosting.sizingOptions = []
        panel.contentView = hosting

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
    }

    /// Shows the closed notch and chin. Call once at launch.
    func show() {
        panel.setFrame(model.geometry.closedFrame, display: true)
        panel.orderFrontRegardless()
    }

    func toggle() {
        if model.isOpen {
            close()
        } else {
            open()
        }
    }

    func open() {
        guard !model.isOpen, !isOpening else { return }
        isOpening = true
        // Grow the window first and let SwiftUI lay out the closed shape at the new size
        // before the spring starts. Otherwise the resize lands inside the animation and the
        // shape slides in from the window's corner instead of growing out of the notch.
        panel.setFrame(model.geometry.openFrame(height: model.openHeight), display: true)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        panel.makeKey()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            isOpening = false
            withAnimation(Self.animation) { self.model.isOpen = true }
            installMonitors()
        }
    }

    func close() {
        guard model.isOpen else { return }
        removeMonitors()
        withAnimation(Self.animation, completionCriteria: .logicallyComplete) {
            model.isOpen = false
        } completion: { [weak self] in
            self?.settleClosed()
        }
    }

    func openSettings() {
        // The Settings screen and the router arrive in GGS-125 and GGS-104.
        open()
    }

    // MARK: - Private

    /// The panel spring, or no animation when Reduce Motion is on.
    private static var animation: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : Motion.panel
    }

    /// Shrinks the window back to the notch once the close spring has finished, and hands
    /// key focus back to the app the user was in.
    private func settleClosed() {
        guard !model.isOpen else { return }
        panel.orderOut(nil)
        panel.setFrame(model.geometry.closedFrame, display: false)
        panel.orderFrontRegardless()
    }

    private func installMonitors() {
        let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        let escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == KeyCode.escape else { return event }
            MainActor.assumeIsolated { self?.close() }
            return nil
        }
        eventMonitors = [outside, escape].compactMap(\.self)
    }

    private func removeMonitors() {
        eventMonitors.forEach(NSEvent.removeMonitor)
        eventMonitors = []
    }

    private func screensChanged() {
        model.geometry = Self.currentGeometry()
        let frame = model.isOpen
            ? model.geometry.openFrame(height: model.openHeight)
            : model.geometry.closedFrame
        panel.setFrame(frame, display: true)
    }

    /// Geometry for the display that has the menu bar. "Show on: display with the pointer"
    /// comes with Settings (GGS-125).
    private static func currentGeometry() -> NotchGeometry {
        guard let screen = NSScreen.screens.first else {
            return NotchGeometry(
                screenFrame: .zero,
                safeAreaTop: 0,
                auxiliaryTopLeftWidth: nil,
                auxiliaryTopRightWidth: nil,
                metrics: NotchMetrics.geometryMetrics
            )
        }
        return NotchGeometry(
            screenFrame: screen.frame,
            safeAreaTop: screen.safeAreaInsets.top,
            auxiliaryTopLeftWidth: screen.auxiliaryTopLeftArea?.width,
            auxiliaryTopRightWidth: screen.auxiliaryTopRightArea?.width,
            metrics: NotchMetrics.geometryMetrics
        )
    }
}

private enum KeyCode {
    static let escape: UInt16 = 53
}

/// Lets the first click on the closed notch open Margin even though another app is active.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
