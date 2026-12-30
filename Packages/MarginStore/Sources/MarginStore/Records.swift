import Foundation
import GRDB
import MarginKit

// How the MarginKit models map to rows. `@retroactive` is safe here: both packages are ours.
// UUIDs are stored as 16-byte blobs, GRDB's default, so `fetchOne(db, id:)` just works.

extension TaskList: @retroactive TableRecord {}
extension TaskList: @retroactive FetchableRecord, @retroactive MutablePersistableRecord,
    @retroactive PersistableRecord
{
    public static let databaseTableName = "list"

    public init(row: Row) throws {
        try self.init(
            id: row.decode(forColumn: "id"),
            title: row.decode(forColumn: "title"),
            emoji: row.decode(forColumn: "emoji"),
            dueAt: row.decode(forColumn: "dueAt"),
            templateID: row.decode(forColumn: "templateId"),
            sortKey: row.decode(forColumn: "sortKey"),
            archivedAt: row.decode(forColumn: "archivedAt"),
            record: RecordInfo(row: row)
        )
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container["id"] = id
        container["title"] = title
        container["emoji"] = emoji
        container["dueAt"] = dueAt
        container["templateId"] = templateID
        container["sortKey"] = sortKey
        container["archivedAt"] = archivedAt
        record.encode(to: &container)
    }
}

extension Item: @retroactive TableRecord {}
extension Item: @retroactive FetchableRecord, @retroactive MutablePersistableRecord,
    @retroactive PersistableRecord
{
    public static let databaseTableName = "item"

    public init(row: Row) throws {
        let dueAt: Date? = try row.decode(forColumn: "dueAt")
        let hasTime: Bool = try row.decode(forColumn: "dueHasTime")
        let noteID: UUID? = try row.decode(forColumn: "noteId")
        let lineID: String? = try row.decode(forColumn: "noteLineId")
        var noteLine: NoteLine?
        if let noteID, let lineID {
            noteLine = NoteLine(noteID: noteID, lineID: lineID)
        }
        try self.init(
            id: row.decode(forColumn: "id"),
            listID: row.decode(forColumn: "listId"),
            parentID: row.decode(forColumn: "parentId"),
            kind: row.decodeRaw(forColumn: "kind"),
            text: row.decode(forColumn: "text"),
            notes: row.decode(forColumn: "notes"),
            sortKey: row.decode(forColumn: "sortKey"),
            state: row.decodeRaw(forColumn: "state"),
            due: dueAt.map { DueDate(date: $0, hasTime: hasTime) },
            priority: row.decodeRaw(forColumn: "priority"),
            completedAt: row.decode(forColumn: "completedAt"),
            source: row.decodeRaw(forColumn: "source"),
            noteLine: noteLine,
            isFolded: row.decode(forColumn: "folded"),
            record: RecordInfo(row: row)
        )
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container["id"] = id
        container["listId"] = listID
        container["parentId"] = parentID
        container["kind"] = kind.rawValue
        container["text"] = text
        container["notes"] = notes
        container["sortKey"] = sortKey
        container["state"] = state.rawValue
        container["dueAt"] = due?.date
        container["dueHasTime"] = due?.hasTime ?? false
        container["priority"] = priority.rawValue
        container["completedAt"] = completedAt
        container["source"] = source.rawValue
        container["noteId"] = noteLine?.noteID
        container["noteLineId"] = noteLine?.lineID
        container["folded"] = isFolded
        record.encode(to: &container)
    }
}

extension ItemLink: @retroactive TableRecord {}
extension ItemLink: @retroactive FetchableRecord, @retroactive MutablePersistableRecord,
    @retroactive PersistableRecord
{
    public static let databaseTableName = "itemLink"

    public init(row: Row) throws {
        let provider: String? = try row.decode(forColumn: "provider")
        let ticketID: String? = try row.decode(forColumn: "externalId")
        try self.init(
            id: row.decode(forColumn: "id"),
            itemID: row.decode(forColumn: "itemId"),
            url: row.decode(forColumn: "url"),
            // One a later version knows is still a link.
            provider: provider.flatMap(TicketLink.Provider.init),
            ticketID: ticketID ?? "link",
            record: RecordInfo(row: row)
        )
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container["id"] = id
        container["itemId"] = itemID
        container["url"] = url
        container["provider"] = provider?.rawValue
        container["externalId"] = ticketID
        record.encode(to: &container)
    }
}

extension Note: @retroactive TableRecord {}
extension Note: @retroactive FetchableRecord, @retroactive MutablePersistableRecord,
    @retroactive PersistableRecord
{
    public static let databaseTableName = "note"

    public init(row: Row) throws {
        try self.init(
            id: row.decode(forColumn: "id"),
            title: row.decode(forColumn: "title"),
            body: row.decode(forColumn: "body"),
            isPinned: row.decode(forColumn: "pinned"),
            sortKey: row.decode(forColumn: "sortKey"),
            folderID: row.decode(forColumn: "folderId"),
            record: RecordInfo(row: row)
        )
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container["id"] = id
        container["title"] = title
        container["body"] = body
        container["pinned"] = isPinned
        container["sortKey"] = sortKey
        container["folderId"] = folderID
        record.encode(to: &container)
    }
}

extension NoteFolder: @retroactive TableRecord {}
extension NoteFolder: @retroactive FetchableRecord, @retroactive MutablePersistableRecord,
    @retroactive PersistableRecord
{
    public static let databaseTableName = "folder"

    public init(row: Row) throws {
        try self.init(
            id: row.decode(forColumn: "id"),
            title: row.decode(forColumn: "title"),
            datesNotes: row.decode(forColumn: "datesNotes"),
            sortKey: row.decode(forColumn: "sortKey"),
            record: RecordInfo(row: row)
        )
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container["id"] = id
        container["title"] = title
        container["datesNotes"] = datesNotes
        container["sortKey"] = sortKey
        record.encode(to: &container)
    }
}

extension Tag: @retroactive TableRecord {}
extension Tag: @retroactive FetchableRecord, @retroactive MutablePersistableRecord,
    @retroactive PersistableRecord
{
    public static let databaseTableName = "tag"

    public init(row: Row) throws {
        try self.init(
            id: row.decode(forColumn: "id"),
            name: row.decode(forColumn: "name"),
            record: RecordInfo(row: row)
        )
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container["id"] = id
        container["name"] = name
        record.encode(to: &container)
    }
}

extension Template: @retroactive TableRecord {}
extension Template: @retroactive FetchableRecord, @retroactive MutablePersistableRecord,
    @retroactive PersistableRecord
{
    public static let databaseTableName = "template"

    public init(row: Row) throws {
        let body: String = try row.decode(forColumn: "body")
        try self.init(
            id: row.decode(forColumn: "id"),
            name: row.decode(forColumn: "name"),
            command: row.decode(forColumn: "command"),
            body: JSONDecoder().decode([Line].self, from: Data(body.utf8)),
            record: RecordInfo(row: row)
        )
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container["id"] = id
        container["name"] = name
        container["command"] = command
        container["body"] = try String(bytes: JSONEncoder().encode(body), encoding: .utf8)
        record.encode(to: &container)
    }
}

extension RecordInfo {
    init(row: Row) throws {
        try self.init(
            createdAt: row.decode(forColumn: "createdAt"),
            updatedAt: row.decode(forColumn: "updatedAt"),
            deletedAt: row.decode(forColumn: "deletedAt")
        )
    }

    func encode(to container: inout PersistenceContainer) {
        container["createdAt"] = createdAt
        container["updatedAt"] = updatedAt
        container["deletedAt"] = deletedAt
    }
}

/// A value in the database that this version of Margin doesn't know.
struct UnknownValueError: Error, CustomStringConvertible {
    var column: String
    var value: String

    var description: String {
        "Unknown \(column) in the database: \(value)"
    }
}

private extension Row {
    /// Throws on a value the type doesn't know, where GRDB's subscripts would crash.
    func decodeRaw<Value: RawRepresentable>(forColumn column: String) throws -> Value
        where Value.RawValue: DatabaseValueConvertible
    {
        let raw: Value.RawValue = try decode(forColumn: column)
        guard let value = Value(rawValue: raw) else {
            throw UnknownValueError(column: column, value: "\(raw)")
        }
        return value
    }
}
