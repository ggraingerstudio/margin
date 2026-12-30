import AppKit
import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

/// Where a to-do typed on Home goes: Today, unless another list is picked for it.
extension HomeModel {
    /// The capture field's menu, among the panel's others.
    static let destinationMenuID = UUID()

    /// The picked list, or Today if it's gone.
    var destination: TaskList? {
        lists.first { $0.id == destinationID } ?? lists.first { $0.id == TaskList.todayID }
    }

    /// Every list, with a check on the one the to-do is going to, then making a new one.
    var destinationMenu: MenuContent {
        let current = (preview(draft).list ?? destination)?.id
        return MenuContent(
            name: "Add to",
            groups: [
                lists.map { list in
                    .init(title: list.displayTitle, mark: list.id == current ? .check : nil) { self.pick(list) }
                },
                [.init(title: "New list…") { self.newListTitle = "" }],
            ]
        )
    }

    /// Sends what's typed to `list`, even if the text already named another one.
    private func pick(_ list: TaskList) {
        if let chip = preview(draft).chips.first(where: { $0.kind == .list }) {
            draft.removeSubrange(chip.range)
            draft = draft.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
        }
        destinationID = list.id
    }

    /// ↵ in the new list's name: makes the list and picks it. A name that's taken picks that list.
    func createDestination() async {
        guard let title = newListTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
            return NSSound.beep()
        }
        if let existing = lists.first(where: { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }) {
            pick(existing)
        } else if let new = await addList(title) {
            pick(new)
        } else {
            return
        }
        newListTitle = nil
    }

    /// The next to-do goes to Today again, unless one is still being typed. So does the field
    /// go back to making to-dos.
    func resetDestination() {
        newListTitle = nil
        dismissedSuggestionsFor = nil
        if draft.isEmpty {
            destinationID = nil
            mode = .todo
            isModeLocked = false
        }
    }
}

/// "↵ Today" at the end of the capture field. Clicking the name picks another list.
struct DestinationButton: View {
    let list: TaskList
    let isMenuOpen: Bool
    let onOpenMenu: () -> Void
    @State private var isHovered = false

    var body: some View {
        let isLit = isHovered || isMenuOpen
        HStack(spacing: 2) {
            Text("↵")
                .marginText(.monoMeta)
                .foregroundStyle(Color.Margin.textDim)
                .accessibilityHidden(true)
            Button(action: onOpenMenu) {
                HStack(spacing: 2) {
                    Text(list.displayTitle)
                        .marginText(.monoMeta)
                        .foregroundStyle(isLit ? Color.Margin.textPrimary : Color.Margin.textSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: 160, alignment: .trailing)
                        .fixedSize()
                    Image(decorative: "icon-chevron")
                        .accessibilityHidden(true)
                }
                .padding(.leading, 8)
                .padding(.trailing, 4)
                .frame(height: 26)
                .background(
                    isLit ? Color.Margin.stateHover : .clear,
                    in: RoundedRectangle(cornerRadius: Size.radiusMd, style: .continuous)
                )
                // As tall as the field, so it's easy to hit.
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .menuAnchor(isOpen: isMenuOpen)
            .onHover { isHovered = $0 }
            .animation(Motion.hover, value: isLit)
            .tip("Pick a list")
            .accessibilityLabel("Add to \(list.title)")
            .accessibilityHint("Picks another list")
        }
    }
}
