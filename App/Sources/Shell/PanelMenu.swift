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
    /// The row the arrow keys are on, counting down from the top.
    private(set) var highlighted: Int?
    /// ↵ is down on "Hold to delete".
    var isHoldingKey = false

    func open(_ id: UUID) {
        highlighted = nil
        isHoldingKey = false
        withAnimation(Motion.hover) { openID = id }
    }

    func close() {
        guard openID != nil else { return }
        isHoldingKey = false
        withAnimation(Motion.hover) { openID = nil }
    }

    /// To the next row that can be picked, if there is one.
    func moveHighlight(by step: Int, in content: MenuContent) {
        let entries = content.groups.flatMap(\.self)
        let rows = entries.indices.filter { entries[$0].isEnabled }
            + (content.deletion == nil ? [] : [entries.count])
        isHoldingKey = false
        guard let current = highlighted else {
            highlighted = step > 0 ? rows.first : rows.last
            return
        }
        highlighted = (step > 0 ? rows.first { $0 > current } : rows.last { $0 < current }) ?? current
    }

    /// The highlighted row, for VoiceOver.
    func spokenHighlight(in content: MenuContent) -> String? {
        guard let highlighted else { return nil }
        let entries = content.groups.flatMap(\.self)
        guard entries.indices.contains(highlighted) else {
            return content.deletion.map { "Delete \($0.name). Hold Return to delete" }
        }
        let entry = entries[highlighted]
        return entry.mark == nil ? entry.title : "\(entry.title), selected"
    }

    /// The key on the right of a row. False if this menu has no such keys.
    func pick(_ shortcut: RowShortcut, in content: MenuContent) -> Bool {
        let entries = content.groups.flatMap(\.self)
        guard entries.contains(where: { $0.shortcut != nil }) else { return false }
        if let entry = entries.first(where: { $0.shortcut == shortcut }), entry.isEnabled {
            close()
            entry.action()
        } else if shortcut == .details {
            // Only → in a menu without details: it closes the menu, like ←.
            return false
        } else {
            NSSound.beep()
        }
        return true
    }

    /// ↵. Deleting still takes holding it.
    func pickHighlighted(in content: MenuContent) {
        guard let highlighted else { return }
        let entries = content.groups.flatMap(\.self)
        if entries.indices.contains(highlighted) {
            close()
            entries[highlighted].action()
        } else {
            isHoldingKey = true
        }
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
        /// Shown on the right. Picks it while the menu is open.
        var shortcut: RowShortcut?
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

@MainActor
extension MenuContent {
    /// Whichever ••• menu is open: the capture field's, a note folder's, or a list's.
    static func open(lists: ListsModel, home: HomeModel, notes: NotesModel) -> MenuContent? {
        guard let id = lists.menu.openID else { return nil }
        if id == HomeModel.destinationMenuID {
            return home.destinationMenu
        }
        return notes.folderMenu(for: id) ?? lists.menuContent
    }
}

/// The menu every ••• in the panel opens, and the capture field's list picker.
///
/// Drawn inside the panel because a macOS menu can't hold a button you press and hold.
private struct PanelMenu: View {
    let content: MenuContent
    let menu: MenuModel
    let onClose: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MenuMetrics.radius, style: .continuous)
        VStack(spacing: 0) {
            ForEach(content.groups.indices, id: \.self) { group in
                if group > 0 {
                    line
                }
                rows(
                    content.groups[group],
                    firstIndex: content.groups[..<group].map(\.count).reduce(0, +)
                )
            }
            if let deletion = content.deletion {
                line
                HoldToDelete(
                    title: deletion.title,
                    name: deletion.name,
                    isHighlighted: menu.highlighted == content.groups.map(\.count).reduce(0, +),
                    isHoldingKey: menu.isHoldingKey
                ) {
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

    private func rows(_ entries: [MenuContent.Entry], firstIndex: Int) -> some View {
        ScrollViewReader { scroller in
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    ForEach(entries.indices, id: \.self) { index in
                        row(entries[index], isHighlighted: menu.highlighted == firstIndex + index)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.never)
            .onChange(of: menu.highlighted) { _, new in
                if let new, entries.indices.contains(new - firstIndex) {
                    scroller.scrollTo(new - firstIndex)
                }
            }
        }
        .frame(height: MenuContent.shownRows(entries) * MenuMetrics.rowHeight)
    }

    private func row(_ entry: MenuContent.Entry, isHighlighted: Bool) -> some View {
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
                if let shortcut = entry.shortcut {
                    Text(shortcut.label)
                        .marginText(.body)
                        .foregroundStyle(entry.isEnabled ? Color.Margin.textSecondary : Color.Margin.textMuted)
                }
            }
        }
        .buttonStyle(MenuRowStyle(isHighlighted: isHighlighted))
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
    let isHighlighted: Bool
    /// ↵ is down, which holds it like the pointer does.
    let isHoldingKey: Bool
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
                    isHovered || isHighlighted ? Color.Margin.stateHover : .clear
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
            } onPressingChanged: { press($0) }
            .task(id: isHoldingKey) {
                guard isHoldingKey != isPressing else { return }
                press(isHoldingKey)
                guard isHoldingKey else { return }
                try? await Task.sleep(for: .seconds(MenuMetrics.holdTime))
                if !Task.isCancelled {
                    onDelete()
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Delete \(name)")
            .accessibilityAddTraits(.isButton)
            // Holding is awkward with VoiceOver, and Undo still brings it back.
            .accessibilityAction(.default, onDelete)
    }

    private func press(_ pressing: Bool) {
        isPressing = pressing
        withAnimation(pressing ? .linear(duration: MenuMetrics.holdTime) : .easeOut(duration: 0.2)) {
            progress = pressing ? 1 : 0
        }
    }
}

private struct MenuRowStyle: ButtonStyle {
    let isHighlighted: Bool

    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration, isHighlighted: isHighlighted)
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        let isHighlighted: Bool
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        private var background: Color {
            guard isEnabled else { return .clear }
            if configuration.isPressed {
                return Color.Margin.statePressed
            }
            return isHovered || isHighlighted ? Color.Margin.stateHover : .clear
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
/// its button, or above it near the bottom, and opens toward the middle of the panel: rightward
/// from a button on the left half, leftward from one on the right. A click anywhere else closes it.
struct MenuOverlay: View {
    let anchor: Anchor<CGRect>?
    let content: MenuContent?
    let menu: MenuModel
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
                    PanelMenu(content: content, menu: menu, onClose: onClose)
                        .offset(
                            x: MenuMetrics.x(for: button, in: proxy.size.width),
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
    /// Kept clear of the panel's sides.
    static let edge: CGFloat = 8

    /// Where a popup `width` wide starts, under `button` in a container `bounds` wide: it opens
    /// toward the middle, lined up with the button's near edge, and never past a side.
    static func x(for button: CGRect, width: CGFloat = width, in bounds: CGFloat) -> CGFloat {
        let wanted = button.midX < bounds / 2 ? button.minX : button.maxX - width
        return min(max(wanted, edge), bounds - width - edge)
    }
}
