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
    /// The first 400 characters of the body, enough to skip a heading or two.
    public var preview: String
    public var isPinned: Bool
    /// The folder it's in, if any (N12).
    public var folderID: UUID?
    public var updatedAt: Date
    /// Its tags, without the `#`: the oldest first, then by name.
    public var tags: [String]
    /// Open to-dos made from its lines.
    public var openTodos: Int

    public init(row: Row) throws {
        id = try row.decode(forColumn: "id")
        title = try row.decode(forColumn: "title")
        preview = try row.decode(forColumn: "preview")
        isPinned = try row.decode(forColumn: "pinned")
        folderID = row["folderId"]
        updatedAt = try row.decode(forColumn: "updatedAt")
        let tags: String? = row["tags"]
        // A tab can't be in a tag, so it separates them.
        self.tags = tags.map { $0.components(separatedBy: "\t") } ?? []
        openTodos = row["openTodos"] ?? 0
    }
}

/// A to-do made from a line in a note, as the note shows it.
public struct NoteTodo: Hashable, Sendable {
    public var itemID: UUID
    public var lineID: String
    public var state: Item.State
    public var listID: UUID
    public var listTitle: String

    init(row: Row) throws {
        itemID = try row.decode(forColumn: "id")
        lineID = try row.decode(forColumn: "noteLineId")
        let state: String = try row.decode(forColumn: "state")
        self.state = Item.State(rawValue: state) ?? .open
        listID = try row.decode(forColumn: "listId")
        listTitle = try row.decode(forColumn: "listTitle")
    }
}

public struct NotesIndex: Hashable, Sendable {
    /// In the user's order, whatever folder they're in.
    public var pinned: [NoteSummary]
    /// Folders in the user's order, each with its notes, newest change first (N12). Pinned
    /// notes show under `pinned` only, and go back to their folder when unpinned.
    public var folders: [FolderContents] = []
    /// The rest, in no folder, newest change first.
    public var recent: [NoteSummary]
}

/// A folder and the notes in it.
public struct FolderContents: Identifiable, Hashable, Sendable {
    public var folder: NoteFolder
    public var notes: [NoteSummary]

    public var id: UUID {
        folder.id
    }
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

    /// One note, whole. Nil once it's deleted, or until it's saved.
    func note(_ id: UUID) -> AsyncThrowingStream<Note?, any Error> {
        stream { db in try Note.fetchOne(db, id: id).flatMap { $0.record.deletedAt == nil ? $0 : nil } }
    }

    /// The to-dos made from a note's lines, by line id.
    func noteTodos(_ id: UUID) -> AsyncThrowingStream<[String: NoteTodo], any Error> {
        stream { db in
            let rows = try Row.fetchAll(db, sql: """
            SELECT item.id, item.noteLineId, item.state, list.title AS listTitle, list.id AS listId
            FROM item JOIN list ON list.id = item.listId
            WHERE item.noteId = ? AND item.deletedAt IS NULL AND item.kind = 'task'
                AND list.deletedAt IS NULL
            ORDER BY item.createdAt
            """, arguments: [id])
            var todos: [String: NoteTodo] = [:]
            for row in rows {
                let todo = try NoteTodo(row: row)
                todos[todo.lineID] = todos[todo.lineID] ?? todo
            }
            return todos
        }
    }

    /// Every note's id and title, for `[[` links. Newest change first.
    func noteTitles() async throws -> [(id: UUID, title: String)] {
        try await writer.read { db in
            try Row.fetchAll(db, sql: "SELECT id, title FROM note WHERE deletedAt IS NULL ORDER BY updatedAt DESC")
                .map { try ($0.decode(forColumn: "id"), $0.decode(forColumn: "title")) }
        }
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
        let liveFolders = "(SELECT id FROM folder WHERE deletedAt IS NULL)"
        let folders = try NoteFolder.filter(Column("deletedAt") == nil).order(Column("sortKey"), Column("id"))
            .fetchAll(db)
        let filed = try fetchNoteSummaries(
            db,
            where: "pinned = 0 AND folderId IN \(liveFolders)",
            order: "updatedAt DESC"
        )
        let byFolder = Dictionary(grouping: filed) { $0.folderID }
        return try NotesIndex(
            pinned: fetchNotes(db, pinned: true),
            folders: folders.map { FolderContents(folder: $0, notes: byFolder[$0.id] ?? []) },
            recent: fetchNoteSummaries(
                db,
                where: "pinned = 0 AND (folderId IS NULL OR folderId NOT IN \(liveFolders))",
                order: "updatedAt DESC"
            )
        )
    }

    /// Pinned notes in the user's order, or the others with the newest change first.
    static func fetchNotes(_ db: Database, pinned: Bool, limit: Int = -1) throws -> [NoteSummary] {
        try fetchNoteSummaries(
            db,
            where: "pinned = \(pinned ? 1 : 0)",
            order: pinned ? "sortKey" : "updatedAt DESC",
            limit: limit
        )
    }

    private static func fetchNoteSummaries(
        _ db: Database,
        where condition: String,
        order: String,
        limit: Int = -1
    ) throws -> [NoteSummary] {
        try NoteSummary.fetchAll(db, sql: """
        SELECT id, title, substr(body, 1, 400) AS preview, pinned, folderId, updatedAt,
            (SELECT group_concat(name, char(9)) FROM (
                SELECT tag.name FROM noteTag JOIN tag ON tag.id = noteTag.tagId
                WHERE noteTag.noteId = note.id AND noteTag.deletedAt IS NULL
                ORDER BY noteTag.createdAt, tag.name
            )) AS tags,
            (SELECT count(*) FROM item
                WHERE item.noteId = note.id AND item.deletedAt IS NULL
                    AND item.state = 'open' AND item.kind = 'task'
            ) AS openTodos
        FROM note
        WHERE deletedAt IS NULL AND \(condition)
        ORDER BY \(order), id LIMIT ?
        """, arguments: [limit])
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
