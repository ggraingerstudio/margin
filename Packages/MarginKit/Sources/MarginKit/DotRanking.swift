import Foundation

/// A task in the top five of Up next, with the color of its dot.
public struct RankedTask: Identifiable, Hashable, Sendable {
    public enum Dot: Hashable, Sendable {
        /// Red.
        case overdue
        /// Yellow: the first task that isn't overdue.
        case next
        /// Hollow yellow: a task under the next one, to finish before it.
        case nextSubtask
        /// Gray.
        case later
    }

    public var item: Item
    public var dot: Dot

    public var id: UUID {
        item.id
    }

    public init(item: Item, dot: Dot) {
        self.item = item
        self.dot = dot
    }
}

public extension UpNext {
    /// One dot is one task, at most this many.
    static let dotLimit = 5

    /// The tasks that get a dot: overdue ones first, in the order given, then the rest.
    /// `tasks` is in Up next order. Home's rows and the notch dots both come from here.
    static func ranked(_ tasks: [Item], now: Date, calendar: Calendar) -> [RankedTask] {
        let overdue = tasks.filter { $0.due?.isOverdue(now: now, calendar: calendar) == true }
        let rest = tasks.filter { $0.due?.isOverdue(now: now, calendar: calendar) != true }
        let parents = Dictionary(tasks.compactMap { item in item.parentID.map { (item.id, $0) } }) { first, _ in first }
        let ranked = overdue.map { RankedTask(item: $0, dot: .overdue) }
            + rest.enumerated().map { index, item in
                RankedTask(
                    item: item,
                    dot: index == 0 ? .next : isUnder(rest[0], item, in: parents) ? .nextSubtask : .later
                )
            }
        return Array(ranked.prefix(dotLimit))
    }

    /// Whether `item` is nested under `top`, at any depth.
    private static func isUnder(_ top: Item, _ item: Item, in parents: [UUID: UUID]) -> Bool {
        var parent = item.parentID
        // Lists are only a few levels deep; the limit is in case of a loop.
        for _ in 0 ..< Outline.maxDepth {
            guard let id = parent else { return false }
            if id == top.id {
                return true
            }
            parent = parents[id]
        }
        return false
    }

    /// When the ranking can next change by itself: a task falls due, or the day ends.
    static func nextChange(in tasks: [Item], now: Date, calendar: Calendar) -> Date {
        let due = tasks.compactMap(\.due).filter { $0.hasTime && $0.date > now }.map(\.date)
        return min(due.min() ?? .distantFuture, startOfTomorrow(now: now, calendar: calendar))
    }
}

public extension DueDate {
    /// Past its time, or for a whole day, past that day.
    func isOverdue(now: Date, calendar: Calendar) -> Bool {
        hasTime ? date <= now : date < calendar.startOfDay(for: now)
    }
}
