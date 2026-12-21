import Foundation
import GRDB
import MarginKit

/// A list and its lines, in reading order.
public struct ListContents: Hashable, Sendable {
    public var list: TaskList
    public var rows: [OutlineRow]
    /// The tickets its tasks point to, by task.
    public var links: [UUID: ItemLink]
}

/// A note as an index shows it: no full body, so thousands stay cheap.
public struct NoteSummary: Identifiable, Hashable, Sendable, FetchableRecord {
    public var id: UUID
    public var title: String
    /// The first 200 characters of the body.
    public var preview: String
    public var isPinned: Bool
    public var updatedAt: Date

    public init(row: Row) throws {
        id = try row.decode(forColumn: "id")
        title = try row.decode(forColumn: "title")
        preview = try row.decode(forColumn: "preview")
        isPinned = try row.decode(forColumn: "pinned")
        updatedAt = try row.decode(forColumn: "updatedAt")
    }
}

public struct NotesIndex: Hashable, Sendable {
    /// In the user's order.
    public var pinned: [NoteSummary]
    /// Everything else, newest change first.
    public var recent: [NoteSummary]
}

public extension MarginDatabase {
    /// What's planned for today, in Up next order.
    ///
    /// Values are worked out when data changes. When the day changes, ask for a new stream.
    func upNext(
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> AsyncThrowingStream<[Item], any Error> {
        stream { try Self.fetchUpNext($0, now: now(), calendar: calendar) }
    }

    /// One list and its lines. Nil once the list is deleted.
    func contents(ofList id: UUID) -> AsyncThrowingStream<ListContents?, any Error> {
        stream { try Self.fetchContents($0, ofList: id) }
    }

    /// Folds or unfolds a section. It's how the list looks, not what's in it, so it isn't a
    /// command and ⌘Z leaves it alone.
    func setFolded(_ isFolded: Bool, section id: UUID) async throws {
        try await writer.write { db in
            try db.execute(
                sql: "UPDATE item SET folded = ? WHERE id = ? AND kind = 'section'",
                arguments: [isFolded, id]
            )
        }
    }

    /// Pinned notes, then recent ones.
    func notesIndex() -> AsyncThrowingStream<NotesIndex, any Error> {
        stream { try Self.fetchNotesIndex($0) }
    }
}

extension MarginDatabase {
    static func fetchUpNext(_ db: Database, now: Date, calendar: Calendar) throws -> [Item] {
        let others = try Item.fetchAll(db, sql: """
        SELECT item.* FROM item JOIN list ON list.id = item.listId
        WHERE item.deletedAt IS NULL AND item.state = 'open' AND item.kind = 'task'
            AND item.dueAt < ? AND item.listId <> ?
            AND list.deletedAt IS NULL AND list.archivedAt IS NULL
        """, arguments: [UpNext.startOfTomorrow(now: now, calendar: calendar), TaskList.todayID])
        return try UpNext.tasks(
            today: fetchItems(db, inList: TaskList.todayID),
            others: others,
            now: now,
            calendar: calendar
        )
    }

    static func fetchContents(_ db: Database, ofList id: UUID) throws -> ListContents? {
        guard let list = try TaskList.fetchOne(db, id: id), list.record.deletedAt == nil else { return nil }
        let items = try fetchItems(db, inList: id)
        return try ListContents(list: list, rows: Outline.rows(items), links: fetchLinks(db, of: items.map(\.id)))
    }

    static func fetchNotesIndex(_ db: Database) throws -> NotesIndex {
        try NotesIndex(pinned: fetchNotes(db, pinned: true), recent: fetchNotes(db, pinned: false))
    }

    /// Pinned notes in the user's order, or the others with the newest change first.
    static func fetchNotes(_ db: Database, pinned: Bool, limit: Int = -1) throws -> [NoteSummary] {
        try NoteSummary.fetchAll(db, sql: """
        SELECT id, title, substr(body, 1, 200) AS preview, pinned, updatedAt FROM note
        WHERE deletedAt IS NULL AND pinned = ?
        ORDER BY \(pinned ? "sortKey" : "updatedAt DESC"), id LIMIT ?
        """, arguments: [pinned, limit])
    }

    static func fetchLinks(_ db: Database, of items: [UUID]) throws -> [UUID: ItemLink] {
        // Every link, not `IN (items)`: SQLite caps how many values that can have.
        let wanted = Set(items)
        return try ItemLink.filter(Column("deletedAt") == nil).fetchAll(db)
            .filter { wanted.contains($0.itemID) }
            .reduce(into: [:]) { $0[$1.itemID] = $1 }
    }

    static func fetchItems(_ db: Database, inList id: UUID) throws -> [Item] {
        try Item.filter(Column("listId") == id && Column("deletedAt") == nil).fetchAll(db)
    }
}
