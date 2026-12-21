import Foundation

/// The order of open tasks that Home and the notch dots share: Today in the user's order, then
/// tasks from other lists that are due today or overdue, by due time. While another list is
/// tracked, it's that list's tasks alone.
public enum UpNext {
    /// `today` is everything in the Today list; `others` is tasks from other lists.
    ///
    /// A task due after today waits its turn, even in the Today list: "call mom friday" doesn't
    /// take a dot until Friday.
    public static func tasks(today: [Item], others: [Item], now: Date, calendar: Calendar) -> [Item] {
        let tomorrow = startOfTomorrow(now: now, calendar: calendar)
        let mine = Outline.rows(today).map(\.item).filter { item in
            isOpenTask(item) && item.due.map { $0.date < tomorrow } ?? true
        }
        let due = others
            .compactMap { item in item.due.map { (item: item, date: $0.date) } }
            .filter { isOpenTask($0.item) && $0.date < tomorrow }
            .sorted { ($0.date, $0.item.id.uuidString) < ($1.date, $1.item.id.uuidString) }
            .map(\.item)
        return mine + due
    }

    /// Every open task in a tracked list, in the user's order, whenever it's due.
    public static func tasks(tracked items: [Item]) -> [Item] {
        Outline.rows(items).map(\.item).filter(isOpenTask)
    }

    public static func startOfTomorrow(now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86400)
    }

    private static func isOpenTask(_ item: Item) -> Bool {
        item.kind == .task && item.state == .open && item.record.deletedAt == nil
    }
}
