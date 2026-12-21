import Foundation
import GRDB
import MarginKit
import Testing
@testable import MarginStore

struct MarginStoreTests {
    @Test func defaultDatabaseLivesInApplicationSupport() throws {
        let url = try MarginStore.defaultDatabaseURL()
        #expect(url.lastPathComponent == "margin.sqlite")
        #expect(url.deletingLastPathComponent().lastPathComponent == "Margin")
    }

    @Test func firstRunCreatesTheFileAndToday() async throws {
        try await withTemporaryDatabase { url in
            let database = try MarginDatabase(url: url)
            let (lists, journal) = try await database.writer.read { db in
                try (TaskList.fetchAll(db), String.fetchOne(db, sql: "PRAGMA journal_mode"))
            }
            #expect(lists.map(\.id) == [TaskList.todayID])
            #expect(lists.map(\.title) == ["Today"])
            #expect(journal == "wal")
        }
    }

    @Test func openingAgainKeepsTheData() async throws {
        try await withTemporaryDatabase { url in
            let item = makeItem("Buy milk")
            do {
                let database = try MarginDatabase(url: url)
                try await database.writer.write { try item.insert($0) }
                try database.writer.close()
            }
            let (items, lists) = try await MarginDatabase(url: url).writer.read { db in
                try (Item.fetchAll(db), TaskList.fetchCount(db))
            }
            #expect(items == [item])
            #expect(lists == 1)
        }
    }

    @Test func updatingAddsNotesAndKeepsWhatWasThere() async throws {
        let queue = try DatabaseQueue()
        try Schema.migrator.migrate(queue, upTo: "v2-folded-sections")
        let id = UUID()
        try await queue.write { db in
            try db.execute(sql: """
            INSERT INTO item (id, createdAt, updatedAt, listId, kind, text, sortKey, state, source)
                VALUES (?, ?, ?, ?, 'task', 'Installer', 'a0', 'open', 'user')
            """, arguments: [id, testNow, testNow, TaskList.todayID])
        }
        try Schema.migrator.migrate(queue)
        try await queue.write { db in
            var item = try #require(try Item.fetchOne(db, id: id))
            #expect(item.text == "Installer")
            #expect(item.notes.isEmpty)
            #expect(try MarginDatabase.fetchSearch(db, text: "inst", limit: 5).items.count == 1)
            item.notes = "virtual machine"
            try item.update(db)
            #expect(try MarginDatabase.fetchSearch(db, text: "virtual", limit: 5).items.count == 1)
            #expect(try MarginDatabase.fetchSearch(db, text: "inst", limit: 5).items.count == 1)
        }
    }

    @Test func everyTableHasTheSharedFields() async throws {
        let tables = ["list", "item", "itemLink", "note", "tag", "noteTag", "template", "mcpClient", "setting"]
        let database = try MarginDatabase.inMemory()
        try await database.writer.read { db in
            for table in tables {
                let columns = try Set(db.columns(in: table).map(\.name))
                #expect(columns.isSuperset(of: ["id", "createdAt", "updatedAt", "deletedAt"]), "\(table)")
            }
        }
    }

    @Test func modelsComeBackUnchanged() async throws {
        let template = Template(
            name: "Release",
            command: "/release",
            body: [.init(kind: .section, text: "Build", children: [.init(text: "Tag it", relativeDue: "+2d")])],
            record: RecordInfo(createdAt: testNow)
        )
        var list = makeList("Release v0.3")
        list.emoji = "🚀"
        list.dueAt = testNow
        list.templateID = template.id
        list.archivedAt = testNow
        let note = makeNote("Standup", "- ship it #work", pinned: true)
        let tag = Tag(name: "work", record: RecordInfo(createdAt: testNow, deletedAt: testNow))
        let parent = makeItem("Parent", in: list.id)
        let child = Item(
            listID: list.id,
            parentID: parent.id,
            text: "Child",
            sortKey: "a0V",
            state: .done,
            due: DueDate(date: testNow, hasTime: false),
            priority: .high,
            completedAt: testNow,
            source: .mcp(app: "Claude"),
            noteLine: .init(noteID: note.id, lineID: "l1"),
            record: RecordInfo(createdAt: testNow, updatedAt: testNow.addingTimeInterval(60))
        )

        let database = try MarginDatabase.inMemory()
        try await database.writer.write { [list] db in
            try template.insert(db)
            try list.insert(db)
            try note.insert(db)
            try tag.insert(db)
            try parent.insert(db)
            try child.insert(db)
        }
        try await database.writer.read { [list] db in
            try #expect(Template.fetchOne(db, id: template.id) == template)
            try #expect(TaskList.fetchOne(db, id: list.id) == list)
            try #expect(Note.fetchOne(db, id: note.id) == note)
            try #expect(Tag.fetchOne(db, id: tag.id) == tag)
            try #expect(Item.fetchOne(db, id: child.id) == child)
        }
    }

    @Test func todayCannotBeDeletedOrArchived() async throws {
        let database = try MarginDatabase.inMemory()
        for column in ["deletedAt", "archivedAt"] {
            await #expect(throws: DatabaseError.self) {
                try await database.writer.write { db in
                    try db.execute(sql: "UPDATE list SET \(column) = ?", arguments: [testNow])
                }
            }
        }
    }

    @Test func aDeletedTagFreesItsName() async throws {
        let database = try MarginDatabase.inMemory()
        let old = Tag(name: "Work", record: RecordInfo(createdAt: testNow, deletedAt: testNow))
        let new = Tag(name: "work", record: RecordInfo(createdAt: testNow))
        let duplicate = Tag(name: "WORK", record: RecordInfo(createdAt: testNow))
        try await database.writer.write { db in
            try old.insert(db)
            try new.insert(db)
            #expect(throws: DatabaseError.self) { try duplicate.insert(db) }
        }
    }
}
