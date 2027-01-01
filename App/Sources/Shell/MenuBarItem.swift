import AppKit
import MarginKit

/// The fallback menu bar item: Open Margin, Settings…, Send Feedback…, Quit.
/// The glyph is a placeholder SF Symbol until the "Menu Bar Template" asset from Figma lands (GGS-88).
@MainActor
final class MenuBarItem: NSObject {
    private let statusItem: NSStatusItem
    private let onOpen: () -> Void
    private let onSettings: () -> Void
    private let onFeedback: () -> Void
    /// Debug builds: plays one of the dots' motion frames.
    private let onPlayFrame: ((DotFrame) -> Void)?

    init(
        onOpen: @escaping () -> Void,
        onSettings: @escaping () -> Void,
        onFeedback: @escaping () -> Void,
        onPlayFrame: ((DotFrame) -> Void)? = nil
    ) {
        self.onPlayFrame = onPlayFrame
        self.onOpen = onOpen
        self.onSettings = onSettings
        self.onFeedback = onFeedback
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            // The Margin logo (Figma: Logo / Menu Bar Template), drawn as a template so macOS
            // tints it for light, dark and highlighted menu bars.
            let image = NSImage(named: "menubar-glyph")
            image?.isTemplate = true
            image?.accessibilityDescription = "Margin"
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

        let feedback = NSMenuItem(title: "Send Feedback…", action: #selector(sendFeedback), keyEquivalent: "")
        feedback.target = self
        menu.addItem(feedback)

        #if DEBUG
            if onPlayFrame != nil {
                menu.addItem(makeDotFramesItem())
            }
        #endif

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Margin", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        return menu
    }

    #if DEBUG
        private func makeDotFramesItem() -> NSMenuItem {
            let submenu = NSMenu()
            for frame in DotFrame.all {
                let title = "\(frame.id) · \(frame.title)"
                let item = NSMenuItem(title: title, action: #selector(playFrame(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = frame.id
                submenu.addItem(item)
            }
            let parent = NSMenuItem(title: "Dot Motion", action: nil, keyEquivalent: "")
            parent.submenu = submenu
            return parent
        }

        @objc private func playFrame(_ sender: NSMenuItem) {
            guard let id = sender.representedObject as? String,
                  let frame = DotFrame.all.first(where: { $0.id == id }) else { return }
            onPlayFrame?(frame)
        }
    #endif

    @objc private func openMargin() {
        onOpen()
    }

    @objc private func openSettings() {
        onSettings()
    }

    @objc private func sendFeedback() {
        onFeedback()
    }
}
