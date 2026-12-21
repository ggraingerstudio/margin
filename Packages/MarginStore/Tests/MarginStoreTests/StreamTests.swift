import Foundation
import GRDB
import MarginKit
import Testing
@testable import MarginStore

@Suite(.timeLimit(.minutes(1)))
struct StreamTests {
    @Test func upNextFollowsChanges() async throws {
        let database = try MarginDatabase.inMemory()
        let work = makeList("Work")
        var archived = makeList("Archived")
        archived.archivedAt = testNow
        try await database.writer.write { [archived] db in
            try work.insert(db)
            try archived.insert(db)
            try makeItem("second", key: "a1").insert(db)
            try makeItem("due tonight", in: work.id, due: testNow.addingTimeInterval(3600)).insert(db)
            try makeItem("due tomorrow", in: work.id, due: testNow.addingTimeInterval(86400)).insert(db)
            try makeItem("put away", in: archived.id, due: testNow).insert(db)
        }

        var stream = database.upNext(calendar: utcCalendar, now: { testNow }).makeAsyncIterator()
        #expect(try await stream.next()?.map(\.text) == ["second", "due tonight"])

        var first = makeItem("first", key: "a0")
        try await database.writer.write { [first] in try first.insert($0) }
        #expect(try await stream.next()?.map(\.text) == ["first", "second", "due tonight"])

        first.state = .done
        try await database.writer.write { [first] in try first.update($0) }
        #expect(try await stream.next()?.map(\.text) == ["second", "due tonight"])
    }

    @Test func listContentsNestAndEndWithTheList() async throws {
        let database = try MarginDatabase.inMemory()
        var list = makeList("Release")
        let parent = makeItem("Build", in: list.id)
        var child = makeItem("Sign", in: list.id)
        child.parentID = parent.id
        try await database.writer.write { [list, child] db in
            try list.insert(db)
            try parent.insert(db)
            try child.insert(db)
        }

        var stream = database.contents(ofList: list.id).makeAsyncIterator()
        let contents = try #require(try await stream.next() ?? nil)
        #expect(contents.list == list)
        #expect(contents.rows.map(\.item.text) == ["Build", "Sign"])
        #expect(contents.rows.map(\.depth) == [0, 1])

        list.record.deletedAt = testNow
        try await database.writer.write { [list] in try list.update($0) }
        let afterDelete = try #require(try await stream.next())
        #expect(afterDelete == nil)
    }

    @Test func notesIndexPutsPinnedFirst() async throws {
        let database = try MarginDatabase.inMemory()
        try await database.writer.write { db in
            try makeNote("old", age: 100).insert(db)
            try makeNote("new", String(repeating: "x", count: 5000)).insert(db)
            try makeNote("pin b", pinned: true, key: "a1").insert(db)
            try makeNote("pin a", pinned: true, key: "a0", age: 500).insert(db)
        }
        var stream = database.notesIndex().makeAsyncIterator()
        let index = try #require(try await stream.next())
        #expect(index.pinned.map(\.title) == ["pin a", "pin b"])
        #expect(index.recent.map(\.title) == ["new", "old"])
        #expect(index.recent.first?.preview.count == 200)
    }
}
