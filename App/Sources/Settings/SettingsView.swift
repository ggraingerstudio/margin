import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// Settings (spec: Settings & AI connections; Figma H3.1 52:7985). One scrolling page; every
/// change applies at once.
struct SettingsView: View {
    /// Opens Connect for an AI app (H3.2).
    let onConnect: (AIClient) -> Void
    let connections: ConnectionsModel

    @AppStorage(ShellPreferences.showQuickActionsOnHoverKey) private var quickActionsOnHover = true
    @AppStorage(ShellPreferences.displayChoiceKey) private var display = DisplayChoice.main
    @AppStorage(ShellPreferences.accentKey) private var accent = MarginAccent.yellow
    @AppStorage(ShellPreferences.colorlessKey) private var isColorless = false
    @AppStorage(ShellPreferences.animateDotsKey) private var animates = true
    @AppStorage(ShellPreferences.notchIdleKey) private var idle = NotchIdle.dots
    @AppStorage(ShellPreferences.lineDotsKey) private var lineDots = false
    @State private var launchesAtLogin = LoginItem.isEnabled
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageTitle(title: "Settings", detail: "Margin \(AppInfo.version) · open source")
            general
            appearance
            notch
            ShortcutsSection()
            ConnectionsSection(model: connections, onConnect: onConnect)
            help
            about
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
        .onAppear { launchesAtLogin = LoginItem.isEnabled }
    }

    private var general: some View {
        SettingsGroup(title: "General") {
            SettingsRow(title: "Launch at login", detail: loginError ?? loginDetail) {
                MarginSwitch(isOn: loginBinding, label: "Launch at login", target: .setting("login"))
            }
            RowDivider()
            SettingsRow(
                title: "Show quick actions on hover",
                detail: "Off: \(ShortcutStore.shared.label(for: .quickActions) ?? "the shortcut") only"
            ) {
                MarginSwitch(
                    isOn: $quickActionsOnHover,
                    label: "Show quick actions on hover",
                    target: .setting("hover")
                )
            }
            RowDivider()
            SettingsRow(title: "Show on") {
                SegmentedChoice(
                    options: [(.main, "Main display"), (.pointer, "Where the pointer is")],
                    selection: $display,
                    name: "Show on"
                )
            }
        }
    }

    private var appearance: some View {
        SettingsGroup(title: "Appearance") {
            SettingsRow(title: "Accent", detail: isColorless ? "Off while Colorless is on" : accent.title) {
                AccentSwatches(selection: $accent, isColorless: isColorless)
                    .disabled(isColorless)
            }
            RowDivider()
            SettingsRow(title: "Colorless", detail: "Everything in greys; the dots tell apart by line weight") {
                MarginSwitch(isOn: $isColorless, label: "Colorless", target: .setting("colorless"))
            }
            RowDivider()
            SettingsRow(
                title: "Animate changes",
                detail: PanelController.reduceMotion ? "Off while Reduce Motion is on in System Settings" : nil
            ) {
                MarginSwitch(isOn: $animates, label: "Animate changes", target: .setting("animate"))
                    .disabled(PanelController.reduceMotion)
            }
        }
    }

    private var notch: some View {
        SettingsGroup(title: "Notch") {
            SettingsRow(title: "When closed, show", detail: idleDetail) {
                SegmentedChoice(
                    options: NotchIdle.allCases.map { ($0, $0.title) },
                    selection: $idle,
                    name: "When closed, show"
                )
            }
            RowDivider()
            SettingsRow(
                title: "Dot color",
                detail: isColorless
                    ? "Line while Colorless is on"
                    : "Line: solid overdue, thick ring next, thin ring later"
            ) {
                SegmentedChoice(
                    options: [(false, "Color"), (true, "Line")],
                    selection: isColorless ? .constant(true) : $lineDots,
                    name: "Dot color"
                )
                .disabled(idle != .dots || isColorless)
            }
        }
    }

    private var help: some View {
        SettingsGroup(title: "Help & feedback") {
            SettingsRow(
                title: "Send feedback",
                detail: "Ideas, bugs, anything. It goes to the person who makes Margin."
            ) {
                SettingsButton(title: "Send", target: .setting("feedback"), leavesApp: true) { open(AppInfo.feedback) }
            }
            RowDivider()
            SettingsRow(title: "User manual") {
                SettingsButton(title: "Open", target: .setting("manual"), leavesApp: true) { open(AppInfo.manual) }
            }
            RowDivider()
            SettingsRow(title: "Margin on the web") {
                SettingsButton(title: "Open", target: .setting("site"), leavesApp: true) { open(AppInfo.site) }
            }
        }
    }

    private var about: some View {
        SettingsGroup(title: "About") {
            SettingsRow(
                title: "Margin \(AppInfo.version) (\(AppInfo.build))",
                detail: "MIT License · Made by Garrett Grainger"
            ) {
                HStack(spacing: 8) {
                    SettingsButton(title: "Check for updates", target: .setting("updates"), leavesApp: true) {
                        open(AppInfo.releases)
                    }
                    SettingsButton(title: "GitHub", target: .setting("github"), leavesApp: true) {
                        open(AppInfo.repository)
                    }
                    SettingsButton(title: "Quit", target: .setting("quit")) { NSApp.terminate(nil) }
                }
            }
        }
    }

    private var idleDetail: String {
        switch idle {
        case .dots: "Your top 5, overdue first"
        case .logo: "The Margin mark under the notch"
        case .nothing: "Just the notch. Hover still shows quick actions."
        }
    }

    private var loginDetail: String? {
        LoginItem.needsApproval ? "Allow Margin in System Settings → General → Login Items" : nil
    }

    private var loginBinding: Binding<Bool> {
        Binding {
            launchesAtLogin
        } set: { isOn in
            do {
                try LoginItem.setEnabled(isOn)
                loginError = nil
            } catch {
                loginError = "Couldn't change it: \(error.localizedDescription)"
            }
            launchesAtLogin = LoginItem.isEnabled
        }
    }

    private func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}

/// Where Margin's links go, and its version.
enum AppInfo {
    static let repository = URL(string: "https://github.com/ggraingerstudio/Margin")!
    static let releases = URL(string: "https://github.com/ggraingerstudio/Margin/releases")!
    static let manual = URL(string: "https://github.com/ggraingerstudio/Margin/blob/main/docs/MANUAL.md")!
    /// The product site isn't up yet (GGS-172); until then, the project's page.
    static let site = repository
    /// Until the feedback form (GGS-236), a new GitHub issue.
    static let feedback = URL(string: "https://github.com/ggraingerstudio/Margin/issues/new")!

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }
}
