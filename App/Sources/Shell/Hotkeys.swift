import Foundation
import KeyboardShortcuts
import MarginDesign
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
    /// What the closed notch shows: `NotchIdle`.
    static let notchIdleKey = "notchIdle"
    /// `MarginAccent`.
    static let accentKey = "accent"
    static let colorlessKey = "colorless"
    /// Settings → Notch → Dot color: Line.
    static let lineDotsKey = "lineDots"

    /// Registers defaults. Call once at launch.
    static func register(in defaults: UserDefaults = .standard) {
        // "Show task dots" off, from before the idle choice, becomes the logo.
        if defaults.object(forKey: notchIdleKey) == nil, defaults.object(forKey: showTaskDotsKey) as? Bool == false {
            defaults.set(NotchIdle.logo.rawValue, forKey: notchIdleKey)
        }
        defaults.register(defaults: [
            showQuickActionsOnHoverKey: true,
            showTaskDotsKey: true,
            animateDotsKey: true,
            notchIdleKey: NotchIdle.dots.rawValue,
            accentKey: MarginAccent.yellow.rawValue,
            colorlessKey: false,
            lineDotsKey: false,
        ])
    }

    /// Settings → Reset all settings: every choice on the page back as it came. Launch at login
    /// (a system setting) and AI connections stay as they are.
    @MainActor
    static func resetToDefaults(in defaults: UserDefaults = .standard) {
        let keys = [
            showQuickActionsOnHoverKey, displayChoiceKey, showTaskDotsKey, animateDotsKey, notchIdleKey,
            accentKey, colorlessKey, lineDotsKey, "settings.shortcutsOpen",
        ]
        keys.forEach(defaults.removeObject(forKey:))
        ShortcutStore.shared.resetAll()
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

/// Settings → Notch → "When closed, show". Quick actions still come out on hover and ⌥↓ with
/// every choice.
enum NotchIdle: String, CaseIterable, Identifiable {
    case dots
    case logo
    case nothing

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .dots: "Task dots"
        case .logo: "Logo"
        case .nothing: "Nothing"
        }
    }
}
