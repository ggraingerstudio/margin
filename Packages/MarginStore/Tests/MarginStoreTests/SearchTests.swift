import Foundation
import GRDB
import MarginKit
import Testing
@testable import MarginStore

struct SearchTests {
    @Test func findsNotesAndItemsByTheStartOfWords() async throws {
        let database = try MarginDatabase.inMemory()
        try await database.writer.write { db in
            try makeNote("Café ideas", "Try the new roaster downtown").insert(db)
            try makeNote("Standup", "Nothing here").insert(db)
            try makeItem("Order roasted beans").insert(db)
        }
        let roast = try await database.search("ROAS")
        #expect(roast.notes.map(\.title) == ["Café ideas"])
        #expect(roast.notes.first?.snippet.contains("roaster") == true)
        #expect(roast.items.map(\.item.text) == ["Order roasted beans"])
        #expect(roast.items.map(\.listTitle) == ["Today"])

        #expect(try await database.search("cafe").notes.count == 1)
        #expect(try await database.search("café").notes.count == 1)
        #expect(try await database.search("roas down").notes.count == 1)
        #expect(try await database.search("roas zebra").notes.isEmpty)
    }

    @Test func titleMatchesComeFirst() async throws {
        let database = try MarginDatabase.inMemory()
        try await database.writer.write { db in
            try makeNote("Monday", "launch").insert(db)
            try makeNote("Launch", "plans for monday").insert(db)
        }
        #expect(try await database.search("launch").notes.map(\.title) == ["Launch", "Monday"])
    }

    @Test func symbolsAndEmptyTextAreSafe() async throws {
        let database = try MarginDatabase.inMemory()
        for text in ["", "  ", "\"", "*", "a AND", "NEAR(", "title:x", "'; DROP TABLE note", "-", "🎉"] {
            _ = try await database.search(text)
        }
    }

    @Test func editsDeletesAndUndoKeepTheIndexInStep() async throws {
        let database = try MarginDatabase.inMemory()
        var note = makeNote("Groceries", "apples")
        try await database.writer.write { [note] in try note.insert($0) }

        note.body = "oranges"
        try await database.writer.write { [note] in try note.update($0) }
        #expect(try await database.search("apples").notes.isEmpty)
        #expect(try await database.search("oranges").notes.count == 1)

        note.record.deletedAt = testNow
        try await database.writer.write { [note] in try note.update($0) }
        #expect(try await database.search("oranges").notes.isEmpty)

        note.body = "pears"
        try await database.writer.write { [note] in try note.update($0) }
        #expect(try await database.search("pears").notes.isEmpty)

        note.record.deletedAt = nil
        try await database.writer.write { [note] in try note.update($0) }
        #expect(try await database.search("pears").notes.count == 1)

        try await database.writer.write { [note] in _ = try note.delete($0) }
        #expect(try await database.search("pears").notes.isEmpty)
        let leftovers = try await database.writer.read { db in
            try Int.fetchOne(db, sql: "SELECT (SELECT count(*) FROM search) + (SELECT count(*) FROM searchDocument)")
        }
        #expect(leftovers == 0)
    }

    @Test func findsTasksByTheirNotes() async throws {
        let database = try MarginDatabase.inMemory()
        let log = CommandLog(database, now: { testNow })
        let item = NewItem(text: "Installer")
        try await log.perform(.add(item, to: Placement()))
        try await log.perform(.setNotes(item: item.id, "clean virtual machine"))
        #expect(try await database.search("virtual").items.map(\.id) == [item.id])
        try await log.undo()
        #expect(try await database.search("virtual").items.isEmpty)
        #expect(try await database.search("install").items.count == 1)
    }

    @Test func itemsInADeletedListAreNotFound() async throws {
        let database = try MarginDatabase.inMemory()
        var list = makeList("Old")
        list.record.deletedAt = testNow
        try await database.writer.write { [list] db in
            try list.insert(db)
            try makeItem("Hidden", in: list.id).insert(db)
        }
        #expect(try await database.search("hidden").items.isEmpty)
    }

    /// Spec: results within 50 ms for 10,000 notes. The test allows more, because CI machines are
    /// slow and busy; it's here to catch a query that stops using the index.
    @Test func staysFastWithTenThousandNotes() async throws {
        let words = ["launch", "design", "budget", "coffee", "review", "garden", "invoice", "travel"]
        try await withTemporaryDatabase { url in
            let database = try MarginDatabase(url: url)
            try await database.writer.write { db in
                for index in 0 ..< 10000 {
                    let body = (0 ..< 60).map { words[(index + $0 * 7 + $0 / 5) % words.count] }.joined(separator: " ")
                    try makeNote("Note \(index)", body).insert(db)
                }
            }
            for text in ["note 9876", "la", "coffee trav"] {
                var found = 0
                let time = try await ContinuousClock().measure {
                    found = try await database.search(text).notes.count
                }
                print("search \"\(text)\": \(found) notes in \(time)")
                #expect(found > 0)
                #expect(time < .milliseconds(500))
            }
        }
    }
}
