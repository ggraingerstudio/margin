import AppKit

/// The fallback menu bar item: Open Margin, Settings…, Quit.
/// The glyph is a placeholder SF Symbol until the "Menu Bar Template" asset from Figma lands (GGS-88).
@MainActor
final class MenuBarItem: NSObject {
    private let statusItem: NSStatusItem
    private let onOpen: () -> Void
    private let onSettings: () -> Void

    init(onOpen: @escaping () -> Void, onSettings: @escaping () -> Void) {
        self.onOpen = onOpen
        self.onSettings = onSettings
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: "Margin")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Margin"
        }
        statusItem.menu = makeMenu()
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()

        let open = NSMenuItem(title: "Open Margin", action: #selector(openMargin), keyEquivalent: "")
        open.target = self
        menu.addItem(open)

        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Margin", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        return menu
    }

    @objc private func openMargin() {
        onOpen()
    }

    @objc private func openSettings() {
        onSettings()
    }
}
