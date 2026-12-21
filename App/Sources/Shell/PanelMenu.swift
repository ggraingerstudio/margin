import AppKit
import MarginDesign
import Observation
import SwiftUI

/// Which menu is open in the panel. Only one at a time.
@MainActor
@Observable
final class MenuModel {
    /// The list, task or section it belongs to, or the capture field's own id.
    private(set) var openID: UUID?

    func open(_ id: UUID) {
        withAnimation(Motion.hover) { openID = id }
    }

    func close() {
        guard openID != nil else { return }
        withAnimation(Motion.hover) { openID = nil }
    }
}

/// What a menu offers. Each group is set apart by a line, and deleting comes last, on its own.
struct MenuContent {
    enum Mark {
        /// The yellow dot of the tracked list.
        case dot
        /// The one that's picked.
        case check
    }

    struct Entry {
        let title: String
        var mark: Mark?
        var isEnabled = true
        let action: () -> Void
    }

    struct Deletion {
        var title = "Hold to delete"
        let name: String
        let action: () -> Void
    }

    let name: String
    let groups: [[Entry]]
    var deletion: Deletion?

    /// Known up front, so the menu can be placed before it's drawn.
    var height: CGFloat {
        let rows = groups.map(Self.shownRows).reduce(0, +) + (deletion == nil ? 0 : 1)
        let lines = groups.count - (deletion == nil ? 1 : 0)
        return rows * MenuMetrics.rowHeight
            + CGFloat(lines) * (1 + MenuMetrics.padding * 2)
            + MenuMetrics.padding * 2
    }

    /// A long group scrolls. The half row shows there's more.
    static func shownRows(_ group: [Entry]) -> CGFloat {
        min(CGFloat(group.count), MenuMetrics.mostRows)
    }
}

/// The menu every ••• in the panel opens, and the capture field's list picker.
///
/// Drawn inside the panel because a macOS menu can't hold a button you press and hold.
private struct PanelMenu: View {
    let content: MenuContent
    let onClose: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MenuMetrics.radius, style: .continuous)
        VStack(spacing: 0) {
            ForEach(content.groups.indices, id: \.self) { group in
                if group > 0 {
                    line
                }
                rows(content.groups[group])
            }
            if let deletion = content.deletion {
                line
                HoldToDelete(title: deletion.title, name: deletion.name) {
                    onClose()
                    deletion.action()
                }
            }
        }
        .padding(MenuMetrics.padding)
        .frame(width: MenuMetrics.width)
        .background(shape.fill(Color.Margin.bgRaised))
        .overlay(shape.strokeBorder(Color.Margin.borderRule, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(content.name) options")
        .accessibilityAddTraits(.isModal)
    }

    private func rows(_ entries: [MenuContent.Entry]) -> some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                ForEach(entries.indices, id: \.self) { row(entries[$0]) }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.never)
        .frame(height: MenuContent.shownRows(entries) * MenuMetrics.rowHeight)
    }

    private func row(_ entry: MenuContent.Entry) -> some View {
        Button {
            onClose()
            entry.action()
        } label: {
            HStack(spacing: 8) {
                Text(entry.title)
                    .lineLimit(1)
                Spacer(minLength: 0)
                switch entry.mark {
                case .dot: TrackedDot()
                case .check: Image("icon-check").accessibilityLabel("Selected")
                case nil: EmptyView()
                }
            }
        }
        .buttonStyle(MenuRowStyle())
        .disabled(!entry.isEnabled)
    }

    private var line: some View {
        Rectangle()
            .fill(Color.Margin.borderRule)
            .frame(height: 1)
            .padding(.vertical, MenuMetrics.padding)
            .padding(.horizontal, -MenuMetrics.padding)
    }
}

/// Fills up while it's pressed and deletes when it's full. Letting go early lets it drain.
private struct HoldToDelete: View {
    let title: String
    let name: String
    let onDelete: () -> Void
    @State private var progress: CGFloat = 0
    @State private var isPressing = false
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
        Text(isPressing ? "Keep holding…" : title)
            .marginText(.body)
            .foregroundStyle(Color.Margin.statusOverdue)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: MenuMetrics.rowHeight)
            .background {
                ZStack(alignment: .leading) {
                    isHovered ? Color.Margin.stateHover : .clear
                    Color.Margin.statusOverdue
                        .opacity(0.35)
                        .scaleEffect(x: progress, anchor: .leading)
                }
                .clipShape(shape)
            }
            .contentShape(shape)
            .onHover { isHovered = $0 }
            .animation(Motion.hover, value: isHovered)
            .onLongPressGesture(minimumDuration: MenuMetrics.holdTime, maximumDistance: 40) {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                onDelete()
            } onPressingChanged: { pressing in
                isPressing = pressing
                withAnimation(pressing ? .linear(duration: MenuMetrics.holdTime) : .easeOut(duration: 0.2)) {
                    progress = pressing ? 1 : 0
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Delete \(name)")
            .accessibilityAddTraits(.isButton)
            // Holding is awkward with VoiceOver, and Undo still brings it back.
            .accessibilityAction(.default, onDelete)
    }
}

private struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        private var background: Color {
            guard isEnabled else { return .clear }
            if configuration.isPressed {
                return Color.Margin.statePressed
            }
            return isHovered ? Color.Margin.stateHover : .clear
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
            configuration.label
                .marginText(.body)
                .foregroundStyle(isEnabled ? Color.Margin.textPrimary : Color.Margin.textMuted)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: MenuMetrics.rowHeight)
                .background(background, in: shape)
                .contentShape(shape)
                .animation(configuration.isPressed ? Motion.press : Motion.hover, value: background)
                .onHover { isHovered = $0 }
        }
    }
}

// MARK: - Where it goes

/// The ••• button whose menu is open.
struct MenuAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// Hangs the open menu from this button.
    func menuAnchor(isOpen: Bool) -> some View {
        anchorPreference(key: MenuAnchor.self, value: .bounds) { isOpen ? $0 : nil }
    }
}

/// The open menu, over the whole panel so the screen's scrolling can't crop it. It hangs under
/// its button, or above it near the bottom. A click anywhere else closes it.
struct MenuOverlay: View {
    let anchor: Anchor<CGRect>?
    let content: MenuContent?
    /// Where the panel's screen starts. A menu doesn't go above it.
    let top: CGFloat
    let onClose: () -> Void
    /// How tall the panel has to be for the menu, or 0 if any height will do.
    let onNeededHeight: (CGFloat) -> Void

    var body: some View {
        GeometryReader { proxy in
            let button = anchor.map { proxy[$0] }
            let needed = neededHeight(button)
            ZStack(alignment: .topLeading) {
                if let button, let content {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onClose)
                        .accessibilityHidden(true)
                    PanelMenu(content: content, onClose: onClose)
                        .offset(
                            x: button.maxX - MenuMetrics.width,
                            y: below(button, content) <= max(proxy.size.height, needed)
                                ? button.maxY + MenuMetrics.gap
                                : button.minY - MenuMetrics.gap - content.height
                        )
                        .transition(.opacity)
                }
            }
            .onChange(of: needed) { onNeededHeight(needed) }
        }
    }

    /// The bottom of a menu under its button.
    private func below(_ button: CGRect, _ content: MenuContent) -> CGFloat {
        button.maxY + MenuMetrics.gap + content.height + MenuMetrics.gap
    }

    /// A short panel grows when the menu fits neither above nor below its button.
    private func neededHeight(_ button: CGRect?) -> CGFloat {
        guard let button, let content else { return 0 }
        let fitsAbove = button.minY - MenuMetrics.gap - content.height >= top
        return fitsAbove ? 0 : below(button, content).rounded(.up)
    }
}

enum MenuMetrics {
    static let width: CGFloat = 184
    static let rowHeight: CGFloat = 32
    /// The most rows a group shows before it scrolls.
    static let mostRows: CGFloat = 7.5
    static let padding: CGFloat = 5
    static let radius: CGFloat = 12
    static let gap: CGFloat = 6
    /// Long enough not to happen by accident.
    static let holdTime: TimeInterval = 0.9
}
