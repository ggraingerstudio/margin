import Foundation

/// A task in the top five of Up next, with the color of its dot.
public struct RankedTask: Identifiable, Hashable, Sendable {
    public enum Dot: Hashable, Sendable {
        /// Red.
        case overdue
        /// Yellow: the first task that isn't overdue.
        case next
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
        let ranked = overdue.map { RankedTask(item: $0, dot: .overdue) }
            + rest.enumerated().map { RankedTask(item: $1, dot: $0 == 0 ? .next : .later) }
        return Array(ranked.prefix(dotLimit))
    }

    /// "7 tasks, 2 overdue", what VoiceOver says for the notch. Counts every task, not only the
    /// ones with a dot.
    static func summary(_ tasks: [Item], now: Date, calendar: Calendar) -> String {
        guard !tasks.isEmpty else { return "No tasks" }
        let overdue = tasks.count { $0.due?.isOverdue(now: now, calendar: calendar) == true }
        return (tasks.count == 1 ? "1 task" : "\(tasks.count) tasks") + (overdue > 0 ? ", \(overdue) overdue" : "")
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
