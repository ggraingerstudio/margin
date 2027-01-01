import AppKit
import KeyboardShortcuts
import MarginDesign
import MarginKit
import MarginMCP
import MarginStore

/// Margin runs as an agent app (`LSUIElement`): no Dock icon, no main window.
/// The notch panel (`PanelController`) is the only window; the menu bar item is a fallback.
@main
enum MarginMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarItem: MenuBarItem?
    private var panelController: PanelController?
    /// Checks whether Margin is ready to quit.
    private var quitTimer: Timer?
    private var hasSavedTyping = false
    /// A link that launched Margin, held until the panel exists.
    private var pendingRoute: PanelRoute?
    static let didFirstOpenKey = "didFirstOpen"

    func applicationDidFinishLaunching(_ notification: Notification) {
        MarginFonts.register()
        ShellPreferences.register()

        guard let database = openDatabase() else {
            NSApp.terminate(nil)
            return
        }
        LoginItem.enableOnFirstRun()

        let panel = PanelController(database: database)
        // Two to start from, on a Mac that's never had templates (GGS-124).
        Task { try? await database.addStarterTemplates() }
        panel.show()
        panelController = panel

        if let pendingRoute {
            panel.open(on: pendingRoute)
        } else if !UserDefaults.standard.bool(forKey: Self.didFirstOpenKey) {
            // Once, right after installing: the panel opens by itself so people see where
            // Margin lives, and settles on the Welcome page (Figma Launch UI, MacBook 1).
            UserDefaults.standard.set(true, forKey: Self.didFirstOpenKey)
            Task { @MainActor [weak panel] in
                try? await Task.sleep(for: .milliseconds(900))
                // Someone updating from a build before this already knows; only a Margin
                // with nothing in it opens itself.
                guard let panel, let contents = panel.home.contents, HomeState(contents) == .firstRun
                else { return }
                panel.open(on: .home)
            }
        }

        #if DEBUG
            // `open Margin.app --args -MarginOpenOnLaunch YES` opens the panel right away;
            // `-MarginQuickActionsOnLaunch YES` shows Quick actions as ⌥↓ would;
            // `-MarginSampleData YES` uses made-up data that is thrown away, not your own;
            // `-MarginScreenshots <folder>` saves the App Store screenshots and quits (`make screenshots`).
            // `-MarginPlayDots ABC` plays those motion frames in the notch, one after another.
            if let folder = UserDefaults.standard.string(forKey: PanelController.screenshotsKey) {
                Task { await panel.takeScreenshots(into: URL(filePath: folder)) }
            }
            if let letters = UserDefaults.standard.string(forKey: "MarginPlayDots") {
                panel.home.play(DotFrame.all.filter { letters.contains($0.id) })
            }
            if UserDefaults.standard.bool(forKey: "MarginOpenOnLaunch") {
                panel.open()
            } else if UserDefaults.standard.bool(forKey: "MarginQuickActionsOnLaunch") {
                panel.showQuickActions(fromKeyboard: true)
            }
        #endif

        menuBarItem = MenuBarItem(
            onOpen: { [weak panel] in panel?.open() },
            onSettings: { [weak panel] in panel?.openSettings() },
            onPlayFrame: { [weak panel] in panel?.home.play([$0]) }
        )
    }

    /// Opens the user's data. Margin can't do anything without it, so if that fails it says why
    /// and quits rather than run with nowhere to save.
    private func openDatabase() -> MarginDatabase? {
        do {
            #if DEBUG
                if UserDefaults.standard.bool(forKey: "MarginSampleData") {
                    return try MarginDatabase.sample()
                }
            #endif
            return try MarginDatabase(url: MarginStore.defaultDatabaseURL())
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "Margin can't open your to-dos and notes"
            alert.informativeText = "Nothing was changed. \(error.localizedDescription)"
            alert.addButton(withTitle: "Quit")
            NSApp.activate()
            alert.runModal()
            return nil
        }
    }

    /// Saves what's being typed and lets the chin slide back into the notch before Margin quits.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let panelController else { return .terminateNow }
        guard quitTimer == nil else { return .terminateLater }
        Task {
            await panelController.saveTyping()
            hasSavedTyping = true
        }
        let start = ContinuousClock.now
        let ready = start + .seconds(panelController.retractForQuit())
        // Saving takes a few milliseconds. If it ever hangs, quitting still works.
        let deadline = start + .seconds(3)
        let timer = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.quit(at: ready, orAt: deadline) }
        }
        quitTimer = timer
        // AppKit spins the run loop in the modal mode while it waits for the reply.
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .modalPanel)
        return .terminateLater
    }

    /// Quits once typing is saved and it's `ready`, or at `deadline` either way.
    private func quit(at ready: ContinuousClock.Instant, orAt deadline: ContinuousClock.Instant) {
        let now = ContinuousClock.now
        guard now >= deadline || (hasSavedTyping && now >= ready) else { return }
        quitTimer?.invalidate()
        NSApp.reply(toApplicationShouldTerminate: true)
    }

    /// Opens `margin://` links, such as the one "Copy link" puts on the clipboard for a note.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let route = urls.lazy.compactMap(PanelRoute.init(link:)).first else { return }
        if let panelController {
            panelController.open(on: route)
        } else {
            pendingRoute = route
        }
    }
}
