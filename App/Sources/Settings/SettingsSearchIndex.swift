import MarginDesign
import MarginKit

/// What Settings' search looks through for each group: its rows' names and descriptions, and
/// other words people use for them. A group whose words match shows; in it, only matching rows.
enum SettingsSearchIndex {
    static let general = [
        "Launch at login", "startup", "boot", "Show quick actions on hover", "hover", "Show on", "display",
        "monitor", "screen", "pointer",
    ]
    static let appearance = [
        "Accent", "color", "colour", "theme", "highlight", "Colorless", "grey", "gray", "monochrome",
        "accessibility", "Animate changes", "animation", "motion",
    ] + MarginAccent.allCases.map(\.title)
    static let notch = [
        "When closed, show", "idle", "dots", "Task dots", "logo", "nothing", "hide", "Dot color", "Line", "rings",
    ]
    static let shortcuts = ["Keyboard shortcuts", "hotkeys", "keys", "keybindings", "Reset all"]
        + ShortcutCommand.allCases.map(\.title)
    static let connections = ["Claude", "ChatGPT", "AI", "MCP", "connect", "Cursor", "Another app"]
    static let permissions = [
        "permission", "allow", "AI", "add", "change", "read", "check off", "complete", "skip", "delete", "remove",
        "destructive",
    ]
    static let help = [
        "Send feedback", "bug", "idea", "support", "contact", "User manual", "help", "docs", "guide",
        "Margin on the web", "site", "website",
    ]
    static let about = [
        "About",
        "version",
        "GitHub",
        "license",
        "Quit",
        "Privacy policy",
        "data",
        "tracking",
        "Open-source licenses",
        "credits",
        "acknowledgements",
        "notices",
        "Reset all settings",
        "defaults",
        "restore",
        "factory",
    ] + updates
    #if APPSTORE
        /// The App Store build has no "Check for updates" button to find.
        private static let updates: [String] = []
    #else
        private static let updates = ["Check for updates", "update"]
    #endif

    /// False when no group would show for `query`.
    static func anything(matches query: String) -> Bool {
        let filter = SettingsFilter(query: query)
        let groups: [(String, [String])] = [
            ("General", general), ("Appearance", appearance), ("Notch", notch), ("Shortcuts", shortcuts),
            ("Connections", connections), ("Permissions", permissions), ("Help & feedback", help), ("About", about),
        ]
        return groups.contains { filter.matches([$0.0] + $0.1) }
    }
}
