import MarginDesign
import MarginKit
import MarginStore
import SwiftUI

extension ListsModel {
    /// What the open ••• menu offers, for a list or for a row in one. Nil when none is open.
    var menuContent: MenuContent? {
        guard let id = menu.openID else { return nil }
        if id == OutlineEditor.priorityMenuID {
            return editor.priorityMenu
        }
        if let list = index.first(where: { $0.id == id })?.list {
            return menuContent(for: list)
        }
        return editor.menuContent(for: id)
    }

    /// Track it in the notch, rename it, or delete it. Today can only be tracked.
    private func menuContent(for list: TaskList) -> MenuContent {
        let isToday = list.id == TaskList.todayID
        let isTracked = trackedID == list.id
        // Something is always tracked, so Today can't be turned off, only replaced.
        let track = MenuContent.Entry(
            title: !isTracked ? "Track in notch" : isToday ? "Tracked in notch" : "Stop tracking",
            mark: isTracked ? .dot : nil,
            isEnabled: !(isTracked && isToday)
        ) { self.toggleTracking(list) }
        guard !isToday else {
            return MenuContent(name: list.title, groups: [[track]])
        }
        return MenuContent(
            name: list.title,
            groups: [[
                track,
                .init(title: "Rename") { self.startRenaming(list) },
                .init(title: "Save as template") { self.saveAsTemplate(list) },
            ]],
            deletion: .init(name: list.title) { self.delete(list) }
        )
    }
}

extension OutlineEditor {
    /// What a task's or section's ••• offers.
    func menuContent(for id: UUID) -> MenuContent? {
        guard let item = row(id)?.item else { return nil }
        let move: [MenuContent.Entry] = [
            .init(title: "Move up", shortcut: .moveUp) { self.shift(id, down: false) },
            .init(title: "Move down", shortcut: .moveDown) { self.shift(id, down: true) },
        ]
        guard item.kind == .task else {
            return MenuContent(
                name: item.text,
                groups: [move],
                deletion: .init(title: "Hold to delete section", name: item.text) { self.delete(item) }
            )
        }
        let isSkipped = item.state == .skipped
        var state = [
            MenuContent.Entry(title: isSkipped ? "Don't skip" : "Skip", shortcut: isSkipped ? .unskip : .skip) {
                self.skip(item)
            },
        ]
        if item.state == .open {
            let title = item.due == nil ? "Add due date…" : "Change due date…"
            state.insert(.init(title: title, shortcut: .due) { self.editDue(of: item) }, at: 0)
        }
        let isOpen = detailsID == id
        let details = MenuContent.Entry(
            title: isOpen ? "Close details" : "Open details",
            shortcut: isOpen ? nil : .details
        ) { self.toggleDetails(id) }
        state.insert(details, at: 0)
        let nest: [MenuContent.Entry] = [
            .init(title: "Nest", shortcut: .nest, isEnabled: Outline.nesting(id, in: rows) != nil) { self.nest(id) },
            .init(title: "Un-nest", shortcut: .unnest, isEnabled: item.parentID != nil) { self.unnest(id) },
        ]
        return MenuContent(
            name: item.text,
            groups: [state, nest + move],
            deletion: .init(name: item.text) { self.delete(item) }
        )
    }
}

/// Marks the tracked list, in the color of the next task's dot.
struct TrackedDot: View {
    @Environment(\.marginPalette) private var palette
    var body: some View {
        Circle()
            .fill(palette.accentColor)
            .frame(width: ChinDotMetrics.size, height: ChinDotMetrics.size)
            .accessibilityHidden(true)
    }
}
