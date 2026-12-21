import AppKit
import KeyboardShortcuts
import MarginDesign
import MarginKit
import MarginMCP
import MarginStore

/// Margin runs as an agent app (`LSUIElement`): no Dock icon, no main window.
/// The notch panel arrives in GGS-91; until then the menu bar item is the only UI.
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

    func applicationDidFinishLaunching(_ notification: Notification) {
        MarginFonts.register()
        menuBarItem = MenuBarItem(
            onOpen: { PanelController.shared.open() },
            onSettings: { PanelController.shared.openSettings() }
        )
    }
}

/// Placeholder for the notch panel (GGS-91) and the Settings screen (GGS-125).
@MainActor
final class PanelController {
    static let shared = PanelController()

    func open() {
        NSLog("Margin: open panel (not implemented yet, see GGS-91)")
    }

    func openSettings() {
        NSLog("Margin: open Settings (not implemented yet, see GGS-125)")
    }
}
