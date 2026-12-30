import MarginDesign
import SwiftUI

/// "Reset all settings", asking once before it does: the first click turns the button into
/// "Reset" and "Cancel", which go back after a few seconds untouched.
struct ResetSettingsRow: View {
    @State private var isConfirming = false
    @State private var didReset = false
    @State private var timeout: Task<Void, Never>?
    @Environment(\.marginPalette) private var palette

    var body: some View {
        SettingsRow(
            title: "Reset all settings",
            detail: didReset
                ? "Done. Everything here is back as it came."
                : "Appearance, notch, shortcuts and the rest. Launch at login and AI connections stay.",
            also: ["defaults", "restore", "factory"]
        ) {
            if isConfirming {
                HStack(spacing: 8) {
                    SettingsButton(title: "Cancel", target: .setting("reset.cancel")) { settle(confirming: false) }
                    Button("Reset", action: reset)
                        .buttonStyle(.margin(.secondary))
                        .foregroundStyle(palette.overdue)
                        .keyTarget(.setting("reset.confirm"), action: reset)
                }
            } else {
                SettingsButton(title: "Reset…", target: .setting("reset")) { settle(confirming: true) }
            }
        }
        .onDisappear { timeout?.cancel() }
    }

    private func reset() {
        ShellPreferences.resetToDefaults()
        didReset = true
        settle(confirming: false)
    }

    private func settle(confirming: Bool) {
        timeout?.cancel()
        withAnimation(Motion.hover) { isConfirming = confirming }
        guard confirming else { return }
        didReset = false
        timeout = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.hover) { isConfirming = false }
        }
    }
}
