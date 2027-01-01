import AppKit
import MarginDesign
import MarginKit
import SwiftUI

/// Settings (spec: Settings & AI connections; Figma H3.1 52:7985). One scrolling page; every
/// change applies at once.
struct SettingsView: View {
    /// Opens Connect for an AI app (H3.2).
    let onConnect: (AIClient) -> Void
    /// Opens the Send feedback form.
    let onFeedback: () -> Void
    let connections: ConnectionsModel
    let feedback: FeedbackModel

    @AppStorage(ShellPreferences.showQuickActionsOnHoverKey) private var quickActionsOnHover = true
    @AppStorage(ShellPreferences.displayChoiceKey) private var display = DisplayChoice.main
    @AppStorage(ShellPreferences.accentKey) private var accent = MarginAccent.yellow
    @AppStorage(ShellPreferences.colorlessKey) private var isColorless = false
    @AppStorage(ShellPreferences.animateDotsKey) private var animates = true
    @AppStorage(ShellPreferences.notchIdleKey) private var idle = NotchIdle.dots
    @AppStorage(ShellPreferences.lineDotsKey) private var lineDots = false
    @State private var launchesAtLogin = LoginItem.isEnabled
    @State private var loginError: String?
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageTitle(title: "Settings", detail: "Margin \(AppInfo.version) · open source")
            SettingsSearchField(query: $query)
            Group {
                general
                appearance
                notch
                ShortcutsSection()
                ConnectionsSection(model: connections, onConnect: onConnect)
                PermissionsSection(model: connections)
                help
                about
            }
            .environment(\.settingsFilter, SettingsFilter(query: query))
            if !SettingsSearchIndex.anything(matches: query) {
                Text("No setting has “\(query.trimmingCharacters(in: .whitespaces))”.")
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textMuted)
                    .padding(.horizontal, 8)
            }
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
        .onAppear { launchesAtLogin = LoginItem.isEnabled }
    }

    private var general: some View {
        SettingsGroup(title: "General", searches: SettingsSearchIndex.general) {
            SettingsRow(
                title: "Launch at login",
                detail: loginError ?? loginDetail,
                also: ["startup", "boot", "open at login"]
            ) {
                MarginSwitch(isOn: loginBinding, label: "Launch at login", target: .setting("login"))
            }
            RowDivider()
            SettingsRow(
                title: "Show quick actions on hover",
                detail: "Off: \(ShortcutStore.shared.label(for: .quickActions) ?? "the shortcut") only",
                tip: OptionTip(
                    detail: "Rest the pointer on the notch and Lists, Home and Notes slide out under it.",
                    preview: .quickActions
                )
            ) {
                MarginSwitch(
                    isOn: $quickActionsOnHover,
                    label: "Show quick actions on hover",
                    target: .setting("hover")
                )
            }
            RowDivider()
            SettingsRow(title: "Show on", also: ["display", "monitor", "screen"]) {
                SegmentedChoice(
                    options: [(.main, "Main display"), (.pointer, "Where the pointer is")],
                    selection: $display,
                    name: "Show on",
                    tip: { choice in
                        switch choice {
                        case .main: OptionTip(
                                detail: "Margin stays on the display with the menu bar, wherever you're working.",
                                preview: .display(.main)
                            )
                        case .pointer: OptionTip(
                                detail: "With more than one display, Margin opens on the one your pointer is on.",
                                preview: .display(.pointer)
                            )
                        }
                    }
                )
            }
        }
    }

    private var appearance: some View {
        SettingsGroup(title: "Appearance", searches: SettingsSearchIndex.appearance) {
            SettingsRow(
                title: "Accent",
                detail: isColorless ? "Off while Colorless is on" : accent.title,
                also: ["color", "theme", "highlight"] + MarginAccent.allCases.map(\.title)
            ) {
                AccentSwatches(selection: $accent, isColorless: isColorless)
                    .disabled(isColorless)
            }
            RowDivider()
            SettingsRow(
                title: "Colorless",
                detail: "Everything in greys; the dots tell apart by line weight",
                also: ["grey", "gray", "monochrome", "accessibility", "theme"],
                tip: OptionTip(
                    detail: "Drops every color, accent included. The dots switch to line weights.",
                    preview: .dots(line: true)
                )
            ) {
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
        SettingsGroup(title: "Notch", searches: SettingsSearchIndex.notch) {
            SettingsRow(
                title: "When closed, show",
                detail: idleDetail,
                also: ["idle", "dots", "logo", "nothing", "hide"]
            ) {
                SegmentedChoice(
                    options: NotchIdle.allCases.map { ($0, $0.title) },
                    selection: $idle,
                    name: "When closed, show",
                    tip: { OptionTip(detail: Self.idleTip($0), preview: .notch($0)) }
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
                    name: "Dot color",
                    tip: { line in
                        OptionTip(
                            detail: line
                                ? "Greys only. Overdue is solid, next has a thick ring, later a thin one."
                                : "Overdue in red, next in your accent, later in grey.",
                            preview: .dots(line: line)
                        )
                    }
                )
                .disabled(idle != .dots || isColorless)
            }
        }
    }

    private var help: some View {
        SettingsGroup(title: "Help & feedback", searches: SettingsSearchIndex.help) {
            SettingsRow(title: "Send feedback", detail: feedback.status ?? "A bug, an idea or a question") {
                HStack(spacing: 8) {
                    if feedback.canCancel {
                        SettingsButton(
                            title: feedback.waiting.count == 1 ? "Cancel" : "Cancel all",
                            target: .setting("feedback.cancel")
                        ) { feedback.cancelWaiting() }
                    }
                    SettingsButton(title: "Write", target: .setting("feedback"), action: onFeedback)
                }
            }
            RowDivider()
            SettingsRow(title: "User manual", also: ["help", "docs", "guide"]) {
                SettingsButton(title: "Open", target: .setting("manual"), leavesApp: true) { open(AppInfo.manual) }
            }
            RowDivider()
            SettingsRow(title: "Margin on the web", also: ["site", "website"]) {
                SettingsButton(title: "Open", target: .setting("site"), leavesApp: true) { open(AppInfo.site) }
            }
        }
    }

    private var about: some View {
        SettingsGroup(title: "About", searches: SettingsSearchIndex.about) {
            SettingsRow(
                title: "Margin \(AppInfo.version) (\(AppInfo.build))",
                detail: "MIT License · Made by Garrett Grainger"
            ) {
                HStack(spacing: 8) {
                    // The App Store updates its own build, and doesn't allow another way (2.4.5 vii).
                    #if !APPSTORE
                        SettingsButton(title: "Check for updates", target: .setting("updates"), leavesApp: true) {
                            open(AppInfo.releases)
                        }
                    #endif
                    SettingsButton(title: "GitHub", target: .setting("github"), leavesApp: true) {
                        open(AppInfo.repository)
                    }
                    SettingsButton(title: "Quit", target: .setting("quit")) { NSApp.terminate(nil) }
                }
            }
            RowDivider()
            SettingsRow(title: "Privacy policy", also: ["data", "tracking"]) {
                SettingsButton(title: "Open", target: .setting("privacy"), leavesApp: true) { open(AppInfo.privacy) }
            }
            RowDivider()
            SettingsRow(title: "Open-source licenses", also: ["credits", "acknowledgements", "notices"]) {
                SettingsButton(title: "Open", target: .setting("licenses"), leavesApp: true) {
                    if let licenses = AppInfo.licenses {
                        open(licenses)
                    }
                }
            }
            RowDivider()
            ResetSettingsRow()
        }
    }

    static func idleTip(_ idle: NotchIdle) -> String {
        switch idle {
        case .dots: "Up to five dots under the notch: your most pressing to-dos, overdue first."
        case .logo: "Just the small Margin mark under the notch. No to-dos showing."
        case .nothing: "The notch looks untouched. Rest the pointer on it and Quick actions still come out."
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
    static let site = URL(string: "https://marginapp.studio")!
    /// The App Store requires this link in the app as well as on the listing (5.1.1 i).
    static let privacy = URL(string: "https://marginapp.studio/privacy")!
    /// The licenses of the libraries and fonts inside the app, which ask to be shipped with it.
    static let licenses = Bundle.main.url(forResource: "Acknowledgements", withExtension: "txt")
    /// Where Send feedback goes (services/feedback).
    static let feedback = URL(string: "https://feedback.marginapp.studio/v1/reports")!

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }
}
