import AppKit
import KeyboardShortcuts
import MarginDesign
import MarginKit
import MarginStore
import OSLog
import SwiftUI

/// Owns the notch panel: where it sits, and moving it between closed, Quick actions and
/// open. See spec § Notch shell & global nav, GGS-91, GGS-92 and docs/decisions/0005.
@MainActor
final class PanelController {
    let panel: NotchPanel
    let model: NotchModel
    let commands: CommandLog
    let home: HomeModel
    let lists: ListsModel
    let notes: NotesModel
    /// Event monitors for the current state; replaced on every state change.
    var eventMonitors: [Any] = []
    var hoverTask: Task<Void, Never>?
    var dismissTask: Task<Void, Never>?
    /// Watches the pointer when "Show on" is "display with the pointer".
    var pointerMonitor: Any?
    /// The wallpaper last looked at (see `followBackdrop`).
    var backdrop: Backdrop?
    var backdropTimer: Timer?
    private var isOpening = false
    /// How tall the screen in the panel is, and how tall an open menu needs the panel to be.
    private var screenHeight: CGFloat = 0
    private var menuHeight: CGFloat = 0
    /// How tall the panel is on Home, all of it showing: no page stops shorter.
    private var homeHeight: CGFloat = 0

    var isOpen: Bool {
        model.isOpen
    }

    init(database: MarginDatabase) {
        commands = CommandLog(database)
        let geometry = Self.currentGeometry() ?? Self.noDisplayGeometry
        model = NotchModel(geometry: geometry)
        home = HomeModel(database: database, commands: commands, toasts: model.toasts)
        lists = ListsModel(database: database, commands: commands, toasts: model.toasts, home: home)
        notes = NotesModel(database: database, commands: commands, toasts: model.toasts, menu: lists.menu)
        notes.lists = { [home] in home.lists }
        panel = NotchPanel(contentRect: geometry.closedFrame)

        let hosting = NotchHostingView(rootView: NotchView(
            model: model,
            home: home,
            lists: lists,
            notes: notes,
            onTapNotch: {},
            onPick: { _ in },
            onUndo: { _ in },
            onScreenHeight: { _ in },
            onMenuHeight: { _ in },
            onRouteChange: { _, _ in }
        ))
        hosting.sizingOptions = []
        panel.contentView = hosting
        // Wired after init so the closures can capture self.
        hosting.rootView = NotchView(
            model: model,
            home: home,
            lists: lists,
            notes: notes,
            onTapNotch: { [weak self] in self?.toggle() },
            onPick: { [weak self] section in self?.open(on: PanelRoute(section)) },
            onUndo: { [weak self] entry in self?.undo(entry) },
            onScreenHeight: { [weak self] height in
                // A screen that's still loading has no height yet.
                guard let self, height > 0 else { return }
                screenHeight = height
                rememberNotesHeight(height)
                fitPanel()
            },
            onMenuHeight: { [weak self] height in
                self?.menuHeight = height
                self?.fitPanel()
            },
            onRouteChange: { [weak self] old, new in
                self?.selectAfterMoving(from: old, to: new)
                self?.fitPanel()
            }
        )
        hosting.onHoverChange = { [weak self] inside in self?.pointerMoved(inside: inside) }

        observeDisplays()
        followBackdrop()
        registerHotkeys()
    }

    /// Puts the panel on the notch; the chin then pops out of it, followed by the mark.
    /// Call once at launch.
    func show() {
        panel.setFrame(model.geometry.closedFrame, display: true)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        Task { [model, home] in
            // The first tasks take a few milliseconds to load. Wait for them, or the dots would
            // show up in the open before the chin is out. Never wait long.
            let deadline = ContinuousClock.now + .milliseconds(500)
            while home.contents == nil, ContinuousClock.now < deadline {
                try? await Task.sleep(for: .milliseconds(10))
            }
            let reduceMotion = Self.reduceMotion
            withAnimation(reduceMotion ? nil : LaunchMotion.chinOut) { model.showsChin = true }
            withAnimation(reduceMotion ? nil : LaunchMotion.markIn) { model.showsChinMark = true }
        }
    }

    /// The launch animation in reverse, closing the panel first if it is open. Returns how
    /// long it takes, so quitting can wait for it.
    func retractForQuit() -> TimeInterval {
        cancelHoverTimers()
        removeMonitors()
        guard !Self.reduceMotion else { return 0 }
        var delay: TimeInterval = 0
        if model.isOpen || model.showsQuickActions {
            delay = LaunchMotion.panelCloseTime
            withAnimation(Self.panelAnimation) {
                model.isOpen = false
                model.quickActionsSidesOut = false
                model.showsQuickActions = false
            }
        }
        withAnimation(LaunchMotion.markOut.delay(delay)) { model.showsChinMark = false }
        withAnimation(LaunchMotion.chinIn.delay(delay)) { model.showsChin = false }
        return delay + LaunchMotion.quitTime
    }

    /// Opens the panel on `route`, or on the last screen when nil (Home on first open).
    /// If the panel is already open, goes to `route`.
    func open(on route: PanelRoute? = nil) {
        guard !model.isOpen, !isOpening else {
            if let route {
                model.router.go(to: route)
            }
            return
        }
        isOpening = true
        model.quickActionsBecomeNavRow = true
        if let route {
            model.router.go(to: route)
        }
        cancelHoverTimers()
        removeMonitors()
        KeyboardShortcuts.disable(.quickActions)
        // Grow the window first and let SwiftUI lay out at the new size before the spring
        // starts, so the shape grows out of the notch instead of sliding in from a corner.
        panel.setFrame(
            Self.openWindowFrame(model.geometry, panelHeight: model.openHeight, panelWidth: model.openWidth),
            display: true
        )
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        panel.makeKey()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            isOpening = false
            withAnimation(Self.panelAnimation) {
                self.model.showsQuickActions = false
                self.model.quickActionsSidesOut = false
                self.model.quickActionFocus = nil
                self.model.isOpen = true
            }
            installOpenMonitors()
        }
    }

    /// A click on the notch or chin.
    private func toggle() {
        if model.isOpen {
            close()
        } else {
            open()
        }
    }

    func close() {
        guard model.isOpen else { return }
        removeMonitors()
        notes.saveOpenNote()
        notes.editor?.linkPicker = nil
        notes.editor?.listPicker = nil
        NotePopoverWindow.shared.hide()
        model.toasts.dismiss()
        lists.menu.close()
        model.keys.select(nil)
        home.resetDestination()
        menuHeight = 0
        withAnimation(Self.panelAnimation, completionCriteria: .logicallyComplete) {
            model.isOpen = false
        } completion: { [weak self] in
            self?.settleClosed()
        }
    }

    /// Sizes the open panel to its screen, up to `tallestPanel`; past that the screen scrolls.
    /// An open menu can ask for more, up to the same height.
    private func fitPanel() {
        guard screenHeight > 0 else { return }
        let geometry = model.geometry
        let chrome = geometry.notch.height + geometry.metrics.chinHeight + Size.navRowHeight
            + NotchMetrics.scrollBottomInset
        let tallest = Self.tallestPanel(geometry, home: homeHeight)
        let panelHeight = min(max(chrome + screenHeight, menuHeight), tallest).rounded(.up)
        let panelWidth = if model.router.current.section == .notes {
            NotchMetrics.notePanelWidth
        } else {
            Size.panelWidth
        }
        guard panelHeight != model.openHeight || panelWidth != model.openWidth else { return }
        // This is called in the middle of a layout pass, so change the window after it.
        DispatchQueue.main.async { [weak self] in
            guard let self, model.isOpen else { return }
            // Make room before growing; give space back only once a shrink has finished.
            let needed = Self.openWindowFrame(model.geometry, panelHeight: panelHeight, panelWidth: panelWidth)
            if needed.height > panel.frame.height || needed.width > panel.frame.width {
                panel.setFrame(needed.union(panel.frame), display: true)
                panel.contentView?.layoutSubtreeIfNeeded()
            }
            withAnimation(Self.panelAnimation, completionCriteria: .logicallyComplete) {
                self.model.openHeight = panelHeight
                self.model.openWidth = panelWidth
            } completion: { [weak self] in
                guard let self, model.isOpen else { return }
                panel.setFrame(
                    Self.openWindowFrame(model.geometry, panelHeight: model.openHeight, panelWidth: model.openWidth),
                    display: true
                )
            }
        }
    }

    func openSettings() {
        open(on: .settings)
    }

    // MARK: - Shared with PanelController+QuickActions

    /// The panel spring, or no animation when Reduce Motion is on.
    static var panelAnimation: Animation? {
        reduceMotion ? nil : Motion.panel
    }

    static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Shrinks the window back to the notch once everything has animated away, hands key
    /// focus back to the app the user was in, and re-registers ⌥↓.
    func settleClosed() {
        guard !model.isOpen, !model.showsQuickActions, !isOpening else { return }
        panel.orderOut(nil)
        panel.setFrame(model.geometry.closedFrame, display: false)
        panel.orderFrontRegardless()
        KeyboardShortcuts.enable(.quickActions)
    }

    func removeMonitors() {
        eventMonitors.forEach(NSEvent.removeMonitor)
        eventMonitors = []
    }

    // MARK: - Private

    private func registerHotkeys() {
        KeyboardShortcuts.onKeyDown(for: .openHome) { [weak self] in
            MainActor.assumeIsolated { self?.openHomeShortcut() }
        }
        KeyboardShortcuts.onKeyDown(for: .quickActions) { [weak self] in
            MainActor.assumeIsolated { self?.quickActionsShortcut() }
        }
    }

    /// ⌥Space: straight to Home, where the capture field takes the keyboard, or close if open.
    private func openHomeShortcut() {
        if model.isOpen {
            close()
        } else {
            open(on: .home)
        }
    }

    private func installOpenMonitors() {
        let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.handlePanelKey(event) ?? false } ? nil : event
        }
        let keyUps = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak self] event in
            MainActor.assumeIsolated { self?.handleKeyUp(event) }
            return event
        }
        eventMonitors = [outside, keys, keyUps, notePickerClickMonitor()].compactMap(\.self)
    }

    /// The open menu, of a list, a line in one, or the capture field.
    var openMenu: MenuContent? {
        MenuContent.open(lists: lists, home: home, notes: notes)
    }

    /// Closes the panel, or first an open menu, a name being typed, the due box, a row's
    /// text or a task's details.
    private func handleEscape() {
        if openMenu != nil {
            lists.menu.close()
        } else if case .home = model.router.current, home.dismissSuggestions() {
            return
        } else if home.newListTitle != nil {
            home.newListTitle = nil
        } else if lists.renaming != nil {
            lists.renaming = nil
        } else if lists.editor.dueDraft != nil {
            lists.editor.closeDue()
        } else if lists.editor.focus == .insertion {
            let row = lists.editor.insertion?.after
            lists.editor.insertion = nil
            lists.editor.focus = nil
            model.keys.select(row.map(KeyTarget.row), byKey: true)
        } else if !leaveRow(), !leaveDetails(), !leaveNote() {
            close()
        }
    }

    /// Esc, then the open menu, then a list's own keys, then the arrows. ⌘Z and ⇧⌘Z undo and
    /// redo; ⌘N makes a list, or a note on Notes; ⌘F searches the notes on Notes; ⌘1 ⌘2 ⌘3 ⌘F ⌘,
    /// move around the nav row. Returns true when handled.
    private func handlePanelKey(_ event: NSEvent) -> Bool {
        if event.keyCode == KeyCode.escape {
            handleEscape()
            return true
        }
        if handleMenuKey(event) || handleCaptureKey(event) || handleNoteLineKey(event) {
            return true
        }
        if case .list = model.router.current, lists.editor.handle(event, in: panel.firstResponder as? NSTextView) {
            return true
        }
        if handleArrowKey(event) {
            return true
        }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers?.lowercased()
        if key == "z", modifiers == .command || modifiers == [.command, .shift] {
            return handleUndoKey(isRedo: modifiers.contains(.shift))
        }
        if modifiers == .command, handleNotesKey(key) {
            return true
        }
        if key == "n", modifiers == .command {
            model.router.push(.list(id: lists.startDraft().uuidString))
            return true
        }
        guard modifiers == .command,
              let section = PanelSection.allCases.first(where: { $0.shortcutKey == key })
        else { return false }
        model.router.go(to: PanelRoute(section))
        return true
    }
}

// MARK: - Undo

extension PanelController {
    /// While typing, ⌘Z belongs to the text until there's nothing left there to undo.
    private func handleUndoKey(isRedo: Bool) -> Bool {
        if let text = panel.firstResponder as? NSTextView, let manager = text.undoManager,
           isRedo ? manager.canRedo : manager.canUndo
        {
            return false
        }
        if isRedo {
            redo()
        } else {
            undo()
        }
        return true
    }

    /// Undoes the latest change, or the one a toast belongs to.
    func undo(_ entry: CommandLog.Entry.ID? = nil) {
        Task {
            do {
                let undone = try await commands.undo(entry)
                if let undone, undone.id == model.toasts.current?.undoes {
                    model.toasts.dismiss()
                }
            } catch {
                report(error, doing: "undo")
            }
        }
    }

    func redo() {
        Task {
            do {
                try await commands.redo()
            } catch {
                report(error, doing: "redo")
            }
        }
    }

    private func report(_ error: any Error, doing action: String) {
        Logger(subsystem: "studio.ggrainger.margin", category: "commands")
            .error("Couldn't \(action, privacy: .public): \(error.localizedDescription)")
        NSSound.beep()
    }
}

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

extension PanelController {
    /// Keeps Home's height, and the Notes page's, so a note opened from it stays as tall.
    func rememberNotesHeight(_ height: CGFloat) {
        let geometry = model.geometry
        let chrome = geometry.notch.height + geometry.metrics.chinHeight + Size.navRowHeight
            + NotchMetrics.scrollBottomInset
        if model.router.current == .home {
            homeHeight = chrome + height
        }
        guard model.router.current == .notes else { return }
        let room = Self.tallestPanel(geometry, home: homeHeight) - chrome
        model.noteScreenHeight = min(max(height, NotchMetrics.noteMinScreenHeight), room).rounded(.down)
    }

    /// The open panel stops about two thirds of the way down the display, or as tall as Home
    /// needs to show all of it if that's more; past that its screen scrolls.
    static func tallestPanel(_ geometry: NotchGeometry, home: CGFloat) -> CGFloat {
        let full = geometry.screenFrame.height
        return min(max((full * 2 / 3).rounded(.down), home.rounded(.up)), full - ToastMetrics.windowSpace)
    }
}
