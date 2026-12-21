import Foundation
import GRDB
import MarginKit

/// A list and how much of it is done. Skipped tasks and headings don't count, and neither do
/// tasks in Today that were finished before today.
public struct ListProgress: Identifiable, Hashable, Sendable {
    public var list: TaskList
    public var done: Int
    public var total: Int
    /// Open tasks past their due time.
    public var overdue: Int
    /// Any open task has a due date.
    public var hasDates: Bool

    public var id: UUID {
        list.id
    }
}

/// Everything Home shows.
public struct HomeContents: Hashable, Sendable {
    /// Open tasks in Up next order, all of them. The first five are the notch dots.
    public var upNext: [Item]
    /// The tickets those point to, by task.
    public var links: [UUID: ItemLink]
    /// The list the dots come from. Today unless the user tracks another.
    public var trackedListID: UUID
    /// What's planned for today, whichever list is tracked. The same as `upNext` for Today.
    public var today: [Item]
    /// Tasks checked off today, in any list.
    public var doneToday: Set<UUID>
    public var pinnedNotes: [NoteSummary]
    /// The three changed last, not counting pinned ones.
    public var recentNotes: [NoteSummary]
    /// Every list that isn't archived, Today first, then in the user's order.
    public var lists: [ListProgress]
}

public extension MarginDatabase {
    /// What Home shows. Worked out when data changes; ask again when the day changes.
    func home(
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> AsyncThrowingStream<HomeContents, any Error> {
        stream { try Self.fetchHome($0, now: now(), calendar: calendar) }
    }
}

extension MarginDatabase {
    static func fetchHome(_ db: Database, now: Date, calendar: Calendar) throws -> HomeContents {
        let doneToday = try UUID.fetchSet(db, sql: """
        SELECT item.id FROM item JOIN list ON list.id = item.listId
        WHERE item.deletedAt IS NULL AND list.deletedAt IS NULL
            AND item.state = 'done' AND item.completedAt >= ? AND item.completedAt < ?
        """, arguments: [calendar.startOfDay(for: now), UpNext.startOfTomorrow(now: now, calendar: calendar)])
        let today = try fetchUpNext(db, now: now, calendar: calendar)
        let tracked = try fetchTrackedList(db)
        let upNext = try tracked == TaskList.todayID
            ? today
            : UpNext.tasks(tracked: fetchItems(db, inList: tracked))
        return try HomeContents(
            upNext: upNext,
            links: fetchLinks(db, of: upNext.map(\.id)),
            trackedListID: tracked,
            today: today,
            doneToday: doneToday,
            pinnedNotes: fetchNotes(db, pinned: true),
            recentNotes: fetchNotes(db, pinned: false, limit: 3),
            lists: fetchListProgress(db, now: now, calendar: calendar)
        )
    }

    private static func fetchListProgress(
        _ db: Database,
        now: Date,
        calendar: Calendar
    ) throws -> [ListProgress] {
        let startOfDay = calendar.startOfDay(for: now)
        let rows = try Row.fetchAll(db, sql: """
        SELECT list.*,
            count(item.id) FILTER (WHERE item.state = 'done') AS doneCount,
            count(item.id) FILTER (WHERE item.state <> 'skipped') AS totalCount,
            count(item.id) FILTER (
                WHERE item.state = 'open' AND item.dueAt < iif(item.dueHasTime, :now, :startOfDay)
            ) AS overdueCount,
            count(item.dueAt) FILTER (WHERE item.state = 'open') AS datedCount
        FROM list
            LEFT JOIN item ON item.listId = list.id AND item.deletedAt IS NULL AND item.kind = 'task'
                AND NOT (list.id = :today AND item.state = 'done' AND item.completedAt < :startOfDay)
        WHERE list.deletedAt IS NULL AND list.archivedAt IS NULL
        GROUP BY list.id
        ORDER BY list.id <> :today, list.sortKey, list.id
        """, arguments: ["today": TaskList.todayID, "now": now, "startOfDay": startOfDay])
        return try rows.map { row in
            try ListProgress(
                list: TaskList(row: row),
                done: row.decode(forColumn: "doneCount"),
                total: row.decode(forColumn: "totalCount"),
                overdue: row.decode(forColumn: "overdueCount"),
                hasDates: row.decode(Int.self, forColumn: "datedCount") > 0
            )
        }
    }
}
