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
    /// A link that launched Margin, held until the panel exists.
    private var pendingRoute: PanelRoute?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MarginFonts.register()
        ShellPreferences.register()

        let panel = PanelController()
        panel.show()
        panelController = panel

        if let pendingRoute {
            panel.open(on: pendingRoute)
        }

        #if DEBUG
            // `open Margin.app --args -MarginOpenOnLaunch YES` opens the panel right away;
            // `-MarginQuickActionsOnLaunch YES` shows Quick actions as ⌥↓ would.
            if UserDefaults.standard.bool(forKey: "MarginOpenOnLaunch") {
                panel.open()
            } else if UserDefaults.standard.bool(forKey: "MarginQuickActionsOnLaunch") {
                panel.showQuickActions(fromKeyboard: true)
            }
        #endif

        menuBarItem = MenuBarItem(
            onOpen: { [weak panel] in panel?.open() },
            onSettings: { [weak panel] in panel?.openSettings() }
        )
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
