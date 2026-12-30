import AppKit

/// Speaks up for things VoiceOver can't notice by itself: a toast, or a choice the arrow keys
/// moved to while the cursor stays in a field.
@MainActor
enum VoiceOver {
    static var isOn: Bool {
        NSWorkspace.shared.isVoiceOverEnabled
    }

    /// Sent from the key window, because Margin has no main window and is rarely the active app.
    static func say(_ text: String) {
        guard isOn, !text.isEmpty else { return }
        NSAccessibility.post(
            element: NSApp.keyWindow ?? NSApp as Any,
            notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
    }

    /// The choice at `index`, as the arrow keys reach it.
    static func say(_ choices: [String], at index: Int) {
        guard choices.indices.contains(index) else { return }
        say("\(choices[index]), \(index + 1) of \(choices.count)")
    }
}
