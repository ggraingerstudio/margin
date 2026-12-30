import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// Every list with its progress, Today first (Figma 25:1842). Templates join it with GGS-124.
struct ListsView: View {
    let model: ListsModel
    let onOpen: (UUID) -> Void
    let onNewList: () -> Void

    private var lists: [ListProgress] {
        model.index
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                PageTitle(title: "Lists", detail: lists.count == 1 ? "1 list" : "\(lists.count) lists")
                Button(action: onNewList) {
                    HStack(spacing: 6) {
                        Image(decorative: "icon-plus")
                        Text("New list")
                    }
                }
                .buttonStyle(.margin(.primary))
                .tip("New list", key: "⌘N")
                .keyTarget(.newList, action: onNewList)
            }
            VStack(alignment: .leading, spacing: 14) {
                Text("YOUR LISTS")
                    .marginText(.monoLabel)
                    .foregroundStyle(Color.Margin.textMuted)
                    .accessibilityLabel("Your lists")
                    .accessibilityAddTraits(.isHeader)
                    .frame(height: 13)
                    .padding(.top, 4)
                    .padding(.horizontal, 8)
                VStack(spacing: 8) {
                    ForEach(lists) { list in
                        ListCard(list: list, model: model) { onOpen(list.id) }
                    }
                }
            }
        }
        .padding(.horizontal, NotchMetrics.panelPadding)
    }
}

/// A page's heading with a line under it, filling the space between the buttons.
struct PageTitle: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .marginText(.heading)
                .foregroundStyle(Color.Margin.textPrimary)
                .frame(height: 19)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .marginText(.small)
                .foregroundStyle(Color.Margin.textMuted)
                .frame(height: 16)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A list on the Lists page. Clicking it opens the list; its count turns into ••• on hover.
private struct ListCard: View {
    let list: ListProgress
    let model: ListsModel
    let onOpen: () -> Void
    @State private var isHovered = false

    private var isTracked: Bool {
        model.trackedID == list.id
    }

    var body: some View {
        // The count is a button of its own, so it sits beside the card's button, not in it.
        ZStack(alignment: .trailing) {
            if model.renaming != nil, model.renamingID == list.id {
                content(isRenaming: true)
                    .background(Color.Margin.bgRaised, in: RoundedRectangle(cornerRadius: NotchMetrics.cardRadius))
            } else {
                Button(action: onOpen) { content(isRenaming: false) }
                    .buttonStyle(ListCardStyle(isHovered: isHovered))
                    .keyTarget(.list(list.id), radius: NotchMetrics.cardRadius, action: onOpen)
            }
            ListCount(list: list, isMenuOpen: model.menu.openID == list.id) { model.menu.open(list.id) }
                .keyTarget(.listMenu(list.id), showsRing: false) { model.menu.open(list.id) }
        }
        .onHover { isHovered = $0 }
    }

    private func content(isRenaming: Bool) -> some View {
        HStack(spacing: 12) {
            ProgressRing(value: list.fraction)
            VStack(alignment: .leading, spacing: 2) {
                if isRenaming {
                    RenameField(list: list.list, model: model)
                } else {
                    HStack(spacing: 8) {
                        Text(list.list.displayTitle)
                            .marginText(.bodyStrong)
                            .foregroundStyle(Color.Margin.textPrimary)
                        if isTracked {
                            TrackedDot()
                                .transition(.opacity)
                        }
                    }
                    .frame(height: 18)
                    .animation(Motion.hover, value: isTracked)
                }
                Text(isRenaming ? "↵ to rename · esc to cancel" : detail)
                    .marginText(.small)
                    .foregroundStyle(Color.Margin.textMuted)
                    .frame(height: 16)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if list.overdue > 0 {
                Text("\(list.overdue) overdue")
                    .marginText(.monoMeta)
                    .foregroundStyle(Color.Margin.statusOverdue)
            }
            // Room for the count, which is drawn on top.
            ListCount.Label(list: list)
                .frame(minWidth: Size.buttonHeight)
                .hidden()
        }
        .padding(12)
        .accessibilityElement(children: isRenaming ? .contain : .combine)
        .accessibilityValue(isTracked ? "Tracked in the notch" : "")
    }

    /// "Due Fri, Dec 4 · 4 open", "No dates · 14 open", "All done".
    private var detail: String {
        let open = list.total - list.done
        let count = list.total == 0 ? "Nothing here yet" : open == 0 ? "All done" : "\(open) open"
        if let due = list.list.dueLabel {
            return "\(due) · \(count)"
        }
        let isUndated = open > 0 && !list.hasDates && list.id != TaskList.todayID
        return isUndated ? "No dates · \(count)" : count
    }
}

/// "10/12" at the end of a card. Hovering it shows ••• instead.
private struct ListCount: View {
    let list: ListProgress
    let isMenuOpen: Bool
    let onOpenMenu: () -> Void
    @State private var isHovered = false
    @Environment(KeySelection.self) private var keys: KeySelection?

    struct Label: View {
        let list: ListProgress

        var body: some View {
            Text("\(list.done)/\(list.total)")
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textSecondary)
                .fixedSize()
        }
    }

    var body: some View {
        let isSelected = keys?.selected == .listMenu(list.id)
        let showsMore = isHovered || isMenuOpen || isSelected
        Button(action: onOpenMenu) {
            Label(list: list)
                .opacity(showsMore ? 0 : 1)
                .overlay(alignment: .trailing) {
                    Image(decorative: "icon-more")
                        .foregroundStyle(Color.Margin.textPrimary)
                        .frame(width: Size.buttonHeight, height: Size.buttonHeight)
                        .background(
                            Color.Margin.stateHover,
                            in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                                .strokeBorder(Color.Margin.textSecondary, lineWidth: 1.5)
                                .opacity(isSelected ? 1 : 0)
                        }
                        .menuAnchor(isOpen: isMenuOpen)
                        .opacity(showsMore ? 1 : 0)
                }
                // The card's whole right end, so it's easy to hit.
                .padding(.horizontal, 12)
                .frame(minWidth: 52)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Motion.hover, value: showsMore)
        .onHover { isHovered = $0 }
        .tip("Track, rename or delete")
        .accessibilityLabel("\(list.list.title) options, \(list.done) of \(list.total) done")
    }
}

/// The title of a card while it's being renamed. Clicking away saves it.
private struct RenameField: View {
    @Environment(\.marginPalette) private var palette
    let list: TaskList
    let model: ListsModel
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(
            "Title",
            text: Binding { model.renaming ?? "" } set: { model.setNewTitle($0) },
            prompt: Text("List name").foregroundStyle(Color.Margin.textDim)
        )
        .textFieldStyle(.plain)
        .marginText(.bodyStrong)
        .foregroundStyle(Color.Margin.textPrimary)
        .tint(palette.accentColor)
        .focused($isFocused)
        .onSubmit { model.finishRenaming(list) }
        .onAppear { isFocused = true }
        .onChange(of: isFocused) { _, isFocused in
            if !isFocused {
                model.finishRenaming(list)
            }
        }
        .frame(height: 18)
    }
}

/// How much of a list is done (Figma "Progress ring" 26:2176).
struct ProgressRing: View {
    @Environment(\.marginPalette) private var palette
    let value: Double

    var body: some View {
        ZStack {
            Circle()
                .inset(by: 1.75)
                .stroke(Color.Margin.borderRule, lineWidth: 3.5)
            Circle()
                .inset(by: 1.75)
                .trim(from: 0, to: value)
                .stroke(palette.accentColor, lineWidth: 3.5)
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

private struct ListCardStyle: ButtonStyle {
    /// Over the card or its count.
    let isHovered: Bool

    func makeBody(configuration: Configuration) -> some View {
        Card(configuration: configuration, isHovered: isHovered)
    }

    private struct Card: View {
        let configuration: ButtonStyleConfiguration
        let isHovered: Bool

        private var background: Color {
            if configuration.isPressed {
                return Color.Margin.statePressed
            }
            return isHovered ? Color.Margin.bgRaised : Color.Margin.bgPanel
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: NotchMetrics.cardRadius)
            configuration.label
                .background(background, in: shape)
                .contentShape(shape)
                .animation(configuration.isPressed ? Motion.press : Motion.hover, value: background)
        }
    }
}

extension ListProgress {
    var fraction: Double {
        total > 0 ? Double(done) / Double(total) : 0
    }
}

extension TaskList {
    /// The title with the emoji in front, if it has one.
    var displayTitle: String {
        [emoji, title].compactMap(\.self).joined(separator: " ")
    }

    /// "Due Fri, Dec 4".
    var dueLabel: String? {
        dueAt.map { "Due " + $0.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
    }
}
