import Foundation

/// How a list's lines are laid out on its page.
public struct ListPage: Equatable, Sendable {
    public var rows: [OutlineRow]
    /// Tasks finished today, newest first. Only the Today list keeps them apart; in other lists
    /// a finished task stays in its place.
    public var doneToday: [Item] = []

    /// - Parameter finishing: tasks just checked off whose dots haven't popped yet. They stay
    ///   where they are until then.
    public init(_ rows: [OutlineRow], of listID: UUID, finishing: Set<UUID>, now: Date, calendar: Calendar) {
        guard listID == TaskList.todayID else {
            self.rows = rows
            return
        }
        let startOfDay = calendar.startOfDay(for: now)
        let items = rows.map(\.item)
        self.rows = Outline.rows(items.filter { item in
            switch item.state {
            case .open: true
            case .done: finishing.contains(item.id)
            case .skipped: item.record.updatedAt >= startOfDay
            }
        })
        doneToday = items
            .filter { $0.state == .done && !finishing.contains($0.id) }
            .filter { $0.completedAt.map { $0 >= startOfDay } ?? false }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    /// "2/4" beside each section, and each task with others under it. Skipped tasks don't count.
    public static func counts(_ rows: [OutlineRow]) -> [UUID: (done: Int, total: Int)] {
        var counts: [UUID: (done: Int, total: Int)] = [:]
        var above: [OutlineRow] = []
        for row in rows {
            above.removeAll { $0.depth >= row.depth }
            if row.item.kind == .section {
                counts[row.id] = (0, 0)
            } else if row.item.state != .skipped {
                for parent in above {
                    let count = counts[parent.id] ?? (0, 0)
                    counts[parent.id] = (count.done + (row.item.state == .done ? 1 : 0), count.total + 1)
                }
            }
            above.append(row)
        }
        return counts
    }
}
