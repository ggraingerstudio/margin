import Foundation
import GRDB
import MarginKit

/// A list and how much of it is done. Skipped tasks and headings don't count.
public struct ListProgress: Identifiable, Hashable, Sendable {
    public var list: TaskList
    public var done: Int
    public var total: Int

    public var id: UUID {
        list.id
    }
}

/// Everything Home shows.
public struct HomeContents: Hashable, Sendable {
    /// Open tasks in Up next order, all of them.
    public var upNext: [Item]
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
        return try HomeContents(
            upNext: fetchUpNext(db, now: now, calendar: calendar),
            doneToday: doneToday,
            pinnedNotes: fetchNotes(db, pinned: true),
            recentNotes: fetchNotes(db, pinned: false, limit: 3),
            lists: fetchListProgress(db)
        )
    }

    private static func fetchListProgress(_ db: Database) throws -> [ListProgress] {
        let rows = try Row.fetchAll(db, sql: """
        SELECT list.*,
            count(item.id) FILTER (WHERE item.state = 'done') AS doneCount,
            count(item.id) FILTER (WHERE item.state <> 'skipped') AS totalCount
        FROM list
            LEFT JOIN item ON item.listId = list.id AND item.deletedAt IS NULL AND item.kind = 'task'
        WHERE list.deletedAt IS NULL AND list.archivedAt IS NULL
        GROUP BY list.id
        ORDER BY list.id <> ?, list.sortKey, list.id
        """, arguments: [TaskList.todayID])
        return try rows.map { row in
            try ListProgress(
                list: TaskList(row: row),
                done: row.decode(forColumn: "doneCount"),
                total: row.decode(forColumn: "totalCount")
            )
        }
    }
}
