import Foundation
import KeyboardShortcuts
import MarginKit

/// Margin's two global shortcuts. Both can be rebound (the recorder lands with Settings,
/// GGS-125); every other shortcut becomes customizable later. See docs/decisions/0005.
extension KeyboardShortcuts.Name {
    /// ⌥Space: open straight to Home, or close if open.
    static let openHome = Self("openHome", initial: .init(.space, modifiers: .option))
    /// ⌥↓: show Quick actions. Registered only while the panel is closed, so inside the
    /// panel ⌥↓ still moves a task down.
    static let quickActions = Self("quickActions", initial: .init(.downArrow, modifiers: .option))
}

/// Settings the shell reads. The Settings screen (GGS-125) writes them.
enum ShellPreferences {
    static let showQuickActionsOnHoverKey = "showQuickActionsOnHover"
    static let displayChoiceKey = "showOnDisplay"
    /// "Show task dots", on by default. Read by `NotchView`.
    static let showTaskDotsKey = "showTaskDots"
    static let animateDotsKey = "animateDots"

    /// Registers defaults. Call once at launch.
    static func register(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: [showQuickActionsOnHoverKey: true, showTaskDotsKey: true, animateDotsKey: true])
    }

    /// "Show quick actions on hover", on by default.
    static var showQuickActionsOnHover: Bool {
        UserDefaults.standard.bool(forKey: showQuickActionsOnHoverKey)
    }

    /// "Animate changes", on by default. When off, the dots crossfade.
    static var animatesDots: Bool {
        UserDefaults.standard.bool(forKey: animateDotsKey)
    }

    /// "Show on", the main display by default.
    static var displayChoice: DisplayChoice {
        UserDefaults.standard.string(forKey: displayChoiceKey).flatMap(DisplayChoice.init) ?? .main
    }
}
