import Foundation
import GRDB
import MarginKit

/// The database schema (spec § Data model). Never edit a shipped migration; add a new one.
/// Migrations use plain values, not the model types, because those keep changing.
enum Schema {
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try createLists(db)
            try createNotes(db)
            try createItems(db)
            try createSettings(db)
            try createSearch(db)
            try insertToday(db)
        }
        migrator.registerMigration("v2-folded-sections") { db in
            try db.alter(table: "item") { table in
                table.add(column: "folded", .boolean).notNull().defaults(to: false)
            }
        }
        migrator.registerMigration("v3-task-notes") { db in
            try db.alter(table: "item") { table in
                table.add(column: "notes", .text).notNull().defaults(to: "")
            }
            // Search finds a task by its notes too. They're all empty now, so there's nothing to index.
            for event in ["insert", "update", "delete"] {
                try db.execute(sql: "DROP TRIGGER item_search_\(event)")
            }
            try createSearchTriggers(db, on: "item", title: "text", body: "notes")
        }
        migrator.registerMigration("v4-note-folders") { db in
            try db.create(table: "folder") { table in
                table.addRecordColumns()
                table.column("title", .text).notNull()
                table.column("datesNotes", .boolean).notNull().defaults(to: false)
                table.column("sortKey", .text).notNull()
            }
            try db.alter(table: "note") { table in
                table.add(column: "folderId", .blob).references("folder", onDelete: .setNull)
            }
            try db.create(index: "note_on_folderId", on: "note", columns: ["folderId"])
        }
        return migrator
    }

    private static func createLists(_ db: Database) throws {
        try db.create(table: "template") { table in
            table.addRecordColumns()
            table.column("name", .text).notNull()
            table.column("command", .text).notNull().collate(.nocase)
            table.column("body", .text).notNull()
        }
        try createLiveUniqueIndex(db, on: "template", columns: ["command"])

        try db.create(table: "list") { table in
            table.addRecordColumns()
            table.column("title", .text).notNull()
            table.column("emoji", .text)
            table.column("dueAt", .datetime)
            table.column("templateId", .blob).references("template", onDelete: .setNull)
            table.column("sortKey", .text).notNull()
            table.column("archivedAt", .datetime)
            // Today always exists: it can't be deleted or archived.
            table.check(sql: "id <> x'\(todayHex)' OR (deletedAt IS NULL AND archivedAt IS NULL)")
        }
    }

    private static func createNotes(_ db: Database) throws {
        try db.create(table: "note") { table in
            table.addRecordColumns()
            table.column("title", .text).notNull()
            table.column("body", .text).notNull()
            table.column("pinned", .boolean).notNull().defaults(to: false)
            table.column("sortKey", .text).notNull()
        }
        try db.create(index: "note_on_updatedAt", on: "note", columns: ["updatedAt"])

        try db.create(table: "tag") { table in
            table.addRecordColumns()
            table.column("name", .text).notNull().collate(.nocase)
        }
        try createLiveUniqueIndex(db, on: "tag", columns: ["name"])

        try db.create(table: "noteTag") { table in
            table.addRecordColumns()
            table.column("noteId", .blob).notNull().references("note", onDelete: .cascade)
            table.column("tagId", .blob).notNull().references("tag", onDelete: .cascade)
        }
        try createLiveUniqueIndex(db, on: "noteTag", columns: ["noteId", "tagId"])
        try db.create(index: "noteTag_on_tagId", on: "noteTag", columns: ["tagId"])
    }

    private static func createItems(_ db: Database) throws {
        try db.create(table: "item") { table in
            table.addRecordColumns()
            table.column("listId", .blob).notNull().references("list", onDelete: .cascade)
            table.column("parentId", .blob).references("item", onDelete: .cascade)
            table.column("kind", .text).notNull().check { ["task", "section"].contains($0) }
            table.column("text", .text).notNull()
            table.column("sortKey", .text).notNull()
            table.column("state", .text).notNull().check { ["open", "done", "skipped"].contains($0) }
            table.column("dueAt", .datetime)
            table.column("dueHasTime", .boolean).notNull().defaults(to: false)
            table.column("priority", .integer).notNull().defaults(to: 0).check { (0 ... 3).contains($0) }
            table.column("completedAt", .datetime)
            table.column("source", .text).notNull()
            table.column("noteId", .blob).references("note", onDelete: .setNull)
            table.column("noteLineId", .text)
        }
        try db.create(index: "item_on_listId", on: "item", columns: ["listId", "parentId", "sortKey"])
        try db.create(index: "item_on_parentId", on: "item", columns: ["parentId"])
        try db.create(index: "item_on_noteId", on: "item", columns: ["noteId"])
        try db.create(
            index: "item_on_dueAt",
            on: "item",
            columns: ["dueAt"],
            condition: Column("state") == "open" && Column("deletedAt") == nil
        )

        try db.create(table: "itemLink") { table in
            table.addRecordColumns()
            table.column("itemId", .blob).notNull().indexed().references("item", onDelete: .cascade)
            table.column("url", .text).notNull()
            table.column("provider", .text)
            table.column("externalId", .text)
            table.column("title", .text)
            table.column("status", .text)
            table.column("fetchedAt", .datetime)
        }
    }

    private static func createSettings(_ db: Database) throws {
        try db.create(table: "mcpClient") { table in
            table.addRecordColumns()
            table.column("name", .text).notNull()
            // A new AI app can do nothing until the user says so.
            table.column("canAdd", .boolean).notNull().defaults(to: false)
            table.column("canRead", .boolean).notNull().defaults(to: false)
            table.column("canComplete", .boolean).notNull().defaults(to: false)
            table.column("lastSeenAt", .datetime)
        }
        try db.create(table: "setting") { table in
            table.addRecordColumns()
            table.column("key", .text).notNull()
            table.column("value", .text).notNull()
        }
        try createLiveUniqueIndex(db, on: "setting", columns: ["key"])
    }

    /// One full-text table over notes and items. `searchDocument` gives each row a stable
    /// integer, because FTS5 finds rows by number and the other tables are keyed by UUID.
    private static func createSearch(_ db: Database) throws {
        try db.create(table: "searchDocument") { table in
            table.autoIncrementedPrimaryKey("number")
            table.column("recordId", .blob).notNull().unique()
        }
        try db.create(virtualTable: "search", using: FTS5()) { table in
            table.tokenizer = .unicode61(diacritics: .remove)
            table.prefixes = [2, 3]
            table.column("title")
            table.column("body")
        }
        try createSearchTriggers(db, on: "note", title: "title", body: "body")
        try createSearchTriggers(db, on: "item", title: "text", body: nil)
    }

    /// Keeps `search` in step with `table`. Soft-deleted rows leave the index and come back on undo.
    private static func createSearchTriggers(
        _ db: Database,
        on table: String,
        title: String,
        body: String?
    ) throws {
        let number = "(SELECT number FROM searchDocument WHERE recordId = %@.id)"
        let newNumber = number.replacingOccurrences(of: "%@", with: "new")
        let oldNumber = number.replacingOccurrences(of: "%@", with: "old")
        let index = """
        INSERT INTO search (rowid, title, body)
            SELECT \(newNumber), new.\(title), \(body.map { "new.\($0)" } ?? "''")
            WHERE new.deletedAt IS NULL;
        """
        let columns = [title, body, "deletedAt"].compactMap(\.self).joined(separator: ", ")
        try db.execute(sql: """
        CREATE TRIGGER \(table)_search_insert AFTER INSERT ON \(table) BEGIN
            INSERT INTO searchDocument (recordId) VALUES (new.id);
            \(index)
        END;
        CREATE TRIGGER \(table)_search_update AFTER UPDATE OF \(columns) ON \(table) BEGIN
            DELETE FROM search WHERE rowid = \(oldNumber);
            \(index)
        END;
        CREATE TRIGGER \(table)_search_delete AFTER DELETE ON \(table) BEGIN
            DELETE FROM search WHERE rowid = \(oldNumber);
            DELETE FROM searchDocument WHERE recordId = old.id;
        END;
        """)
    }

    private static func insertToday(_ db: Database) throws {
        let now = Date()
        try db.execute(
            sql: "INSERT INTO list (id, createdAt, updatedAt, title, sortKey) VALUES (?, ?, ?, 'Today', 'a0')",
            arguments: [TaskList.todayID, now, now]
        )
    }

    /// Unique among rows that aren't deleted, so a deleted `/release` doesn't block a new one.
    private static func createLiveUniqueIndex(_ db: Database, on table: String, columns: [String]) throws {
        try db.create(
            index: "\(table)_live_\(columns.joined(separator: "_"))",
            on: table,
            columns: columns,
            options: .unique,
            condition: Column("deletedAt") == nil
        )
    }

    private static let todayHex = TaskList.todayID.uuidString.replacingOccurrences(of: "-", with: "")
}

private extension TableDefinition {
    /// The fields every row has: id, created, updated and the soft delete.
    func addRecordColumns() {
        primaryKey("id", .blob)
        column("createdAt", .datetime).notNull()
        column("updatedAt", .datetime).notNull()
        column("deletedAt", .datetime)
    }
}
