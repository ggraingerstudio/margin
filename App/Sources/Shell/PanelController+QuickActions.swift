import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// Quick actions: Lists · Home · Notes floating under the chin (GGS-160), shown by resting on
/// the notch for 500 ms or by ⌥↓ (GGS-92).
extension PanelController {
    /// The pointer entered or left the panel window.
    func pointerMoved(inside: Bool) {
        guard !model.isOpen else { return }
        if inside {
            dismissTask?.cancel()
            guard !model.showsQuickActions, ShellPreferences.showQuickActionsOnHover else { return }
            hoverTask?.cancel()
            hoverTask = Task { [weak self] in
                try? await Task.sleep(for: QuickActionsMetrics.hoverDelay)
                guard !Task.isCancelled else { return }
                self?.showQuickActions(fromKeyboard: false)
            }
        } else {
            hoverTask?.cancel()
            // Quick actions from ⌥↓ stay until Esc, a click elsewhere or ⌥↓ again.
            guard model.showsQuickActions, model.quickActionFocus == nil else { return }
            dismissTask?.cancel()
            dismissTask = Task { [weak self] in
                guard let grace = self?.dismissGrace else { return }
                try? await Task.sleep(for: grace)
                guard !Task.isCancelled else { return }
                self?.hideQuickActions()
            }
        }
    }

    /// ⌥↓ toggles Quick actions. Only registered while the panel is closed.
    func quickActionsShortcut() {
        guard !model.isOpen else { return }
        if model.showsQuickActions {
            hideQuickActions()
        } else {
            showQuickActions(fromKeyboard: true)
        }
    }

    /// Longer once the pointer has been on a button, so overshooting one doesn't lose them.
    private var dismissGrace: Duration {
        model.quickActionsEngaged
            ? QuickActionsMetrics.dismissGraceAfterButtonHover
            : QuickActionsMetrics.dismissGrace
    }

    func cancelHoverTimers() {
        hoverTask?.cancel()
        dismissTask?.cancel()
    }

    func showQuickActions(fromKeyboard: Bool) {
        guard !model.isOpen, !model.showsQuickActions else { return }
        cancelHoverTimers()
        model.quickActionsBecomeNavRow = false
        panel.setFrame(
            model.geometry.quickActionsFrame(
                rowSize: QuickActionsMetrics.rowSize,
                gap: QuickActionsMetrics.gap,
                margin: QuickActionsMetrics.margin
            ),
            display: true
        )
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        // Only the keyboard path takes key focus: a hover must not steal typing from your app.
        if fromKeyboard {
            panel.makeKey()
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, !model.isOpen else { return }
            let reduceMotion = Self.reduceMotion
            withAnimation(reduceMotion ? nil : QuickActionsMetrics.showAnimation) {
                self.model.quickActionsEngaged = false
                self.model.quickActionFocus = fromKeyboard ? self.lastQuickAction : nil
                self.model.showsQuickActions = true
                if reduceMotion {
                    self.model.quickActionsSidesOut = true
                }
            }
            installQuickActionMonitors()
            guard !reduceMotion else { return }
            Task { [weak self] in
                try? await Task.sleep(for: QuickActionsMetrics.sidesDelay)
                guard let self, model.showsQuickActions, !model.isOpen else { return }
                withAnimation(QuickActionsMetrics.sidesOutAnimation) { self.model.quickActionsSidesOut = true }
            }
        }
    }

    /// Lists and Notes tuck behind the logo button, then it shrinks back up into the chin.
    func hideQuickActions() {
        guard model.showsQuickActions, !model.isOpen else { return }
        cancelHoverTimers()
        removeMonitors()
        guard !Self.reduceMotion else {
            model.quickActionsSidesOut = false
            model.showsQuickActions = false
            model.quickActionFocus = nil
            settleClosed()
            return
        }
        withAnimation(QuickActionsMetrics.sidesInAnimation, completionCriteria: .logicallyComplete) {
            model.quickActionsSidesOut = false
        } completion: { [weak self] in
            self?.retractLogoButton()
        }
    }

    private func retractLogoButton() {
        // Shown again, or opened, while the sides were tucking in.
        guard model.showsQuickActions, !model.isOpen, !model.quickActionsSidesOut else { return }
        withAnimation(QuickActionsMetrics.hideAnimation, completionCriteria: .logicallyComplete) {
            model.showsQuickActions = false
            model.quickActionFocus = nil
        } completion: { [weak self] in
            self?.settleClosed()
        }
    }

    // MARK: - Private

    /// Keyboard focus starts on the last page shown, or Home if that was Search or Settings.
    private var lastQuickAction: PanelSection {
        let section = model.router.current.section
        return PanelSection.quickActions.contains(section) ? section : .home
    }

    private func installQuickActionMonitors() {
        let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.hideQuickActions() }
        }
        // Keys reach Margin only on the ⌥↓ path, where the panel is key.
        let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.handleQuickActionKey(event) ?? false } ? nil : event
        }
        eventMonitors = [outside, keys].compactMap(\.self)
    }

    /// ← → move between the buttons, ↵ opens the focused one, Esc dismisses.
    /// Returns true when the key was handled.
    private func handleQuickActionKey(_ event: NSEvent) -> Bool {
        let screens = PanelSection.quickActions
        switch event.keyCode {
        case KeyCode.escape:
            hideQuickActions()
        case KeyCode.leftArrow, KeyCode.rightArrow:
            let current = model.quickActionFocus ?? lastQuickAction
            guard let index = screens.firstIndex(of: current) else { return false }
            let step = event.keyCode == KeyCode.leftArrow ? -1 : 1
            let next = min(max(index + step, 0), screens.count - 1)
            model.quickActionFocus = screens[next]
        case KeyCode.returnKey, KeyCode.keypadEnter:
            open(on: PanelRoute(model.quickActionFocus ?? lastQuickAction))
        default:
            return false
        }
        return true
    }
}
