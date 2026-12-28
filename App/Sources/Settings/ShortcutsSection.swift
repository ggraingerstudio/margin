import MarginDesign
import MarginKit
import SwiftUI

/// Settings → Shortcuts: every command and its keys. Click the keys and press new ones; Esc
/// cancels, ⌫ clears. Keys another command has are refused, saying which.
struct ShortcutsSection: View {
    private let store = ShortcutStore.shared
    /// Folded until opened: most people never change a shortcut.
    @AppStorage("settings.shortcutsOpen") private var isOpen = false

    var body: some View {
        SettingsGroup(title: "Shortcuts") {
            Button(action: toggle) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keyboard shortcuts")
                            .marginText(.small)
                            .foregroundStyle(Color.Margin.textPrimary)
                        Text(summary)
                            .marginText(.small)
                            .foregroundStyle(Color.Margin.textMuted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.Margin.textMuted)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyTarget(.setting("shortcuts.toggle"), radius: NotchMetrics.cardRadius, action: toggle)
            .accessibilityLabel(isOpen ? "Hide keyboard shortcuts" : "Show keyboard shortcuts")
            if isOpen {
                RowDivider()
                list
            }
        }
        .onDisappear { store.stopRecording() }
    }

    private var summary: String {
        let changed = ShortcutCommand.allCases.filter { store.combos(for: $0) != $0.defaults }.count
        return switch changed {
        case 0: "\(ShortcutCommand.allCases.count) shortcuts, all as they came"
        case 1: "1 changed"
        default: "\(changed) changed"
        }
    }

    private func toggle() {
        if isOpen {
            store.stopRecording()
        }
        withAnimation(Motion.hover) { isOpen.toggle() }
    }

    @ViewBuilder
    private var list: some View {
        ForEach(Array(ShortcutCommand.Group.allCases.enumerated()), id: \.offset) { index, group in
            if index > 0 {
                RowDivider()
            }
            Text(group.rawValue)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 2)
            ForEach(ShortcutCommand.allCases.filter { $0.group == group }) { command in
                ShortcutRow(command: command, store: store)
            }
        }
        RowDivider()
        SettingsRow(title: "Arrows, ↵, Esc, Tab and ⌫ keep their jobs") {
            SettingsButton(title: "Reset all", target: .setting("shortcuts.reset")) { store.resetAll() }
                .disabled(store.isDefault)
        }
    }
}

private struct ShortcutRow: View {
    let command: ShortcutCommand
    let store: ShortcutStore
    @Environment(\.marginPalette) private var palette

    private var isRecording: Bool {
        store.recording == command
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(command.title)
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textPrimary)
                if isRecording, let refusal = store.refusal {
                    Text(refusal)
                        .marginText(.small)
                        .foregroundStyle(palette.overdue)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isRecording, store.combos(for: command) != command.defaults {
                Button { store.reset(command) } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.Margin.textMuted)
                    .tip("Back to \(command.defaults.first.map(ShortcutStore.label) ?? "none")")
                    .accessibilityLabel("Reset \(command.title)")
            }
            Button(action: toggle) { keys }
                .buttonStyle(.plain)
                .accessibilityLabel("\(command.title) shortcut")
                .accessibilityValue(isRecording ? "Press the new keys" : store.label(for: command) ?? "None")
                .keyTarget(.setting("shortcut.\(command.rawValue)"), action: toggle)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 34)
    }

    private var keys: some View {
        Text(isRecording ? "Press keys…" : store.label(for: command) ?? "None")
            .marginText(.monoID)
            .foregroundStyle(isRecording ? palette.accentColor : Color.Margin.textSecondary)
            .padding(.horizontal, 8)
            .frame(minWidth: 64, minHeight: 24)
            .background(Color.Margin.bgRaised, in: RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isRecording ? palette.accentColor : Color.Margin.borderRule)
            )
    }

    private func toggle() {
        if isRecording {
            store.stopRecording()
        } else {
            store.startRecording(command)
        }
    }
}
