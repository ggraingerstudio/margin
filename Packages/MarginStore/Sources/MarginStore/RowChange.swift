import Foundation
import GRDB

/// What a command did to one row: the columns it changed, before and after.
///
/// Undo writes back only those columns, so it never overwrites something else that changed on
/// the same row since. A row that was added counts as one that was deleted before.
struct RowChange: Sendable {
    var table: String
    var id: UUID
    var before: [String: DatabaseValue]
    var after: [String: DatabaseValue]

    /// Nil when nothing differs.
    init?<Record: PersistableRecord & Identifiable>(from old: Record, to new: Record) throws where Record.ID == UUID {
        let oldValues = try old.databaseDictionary
        let newValues = try new.databaseDictionary
        let changed = newValues.keys.filter { oldValues[$0] != newValues[$0] }
        guard !changed.isEmpty else { return nil }
        table = Record.databaseTableName
        id = new.id
        before = oldValues.filter { changed.contains($0.key) }
        after = newValues.filter { changed.contains($0.key) }
    }

    init(added id: UUID, to table: String, at now: Date) {
        self.table = table
        self.id = id
        before = ["deletedAt": now.databaseValue]
        after = ["deletedAt": .null]
    }

    func undo(_ db: Database) throws {
        try write(before, db)
    }

    func redo(_ db: Database) throws {
        try write(after, db)
    }

    private func write(_ values: [String: DatabaseValue], _ db: Database) throws {
        let columns = values.keys.sorted()
        let assignments = columns.map { "\($0.quotedDatabaseIdentifier) = ?" }.joined(separator: ", ")
        let arguments = columns.map { values[$0] ?? .null } + [id.databaseValue]
        try db.execute(
            sql: "UPDATE \(table.quotedDatabaseIdentifier) SET \(assignments) WHERE id = ?",
            arguments: StatementArguments(arguments)
        )
    }
}
