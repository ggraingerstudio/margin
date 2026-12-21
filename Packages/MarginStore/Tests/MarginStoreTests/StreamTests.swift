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

    @Test func homeCountsTodayAndProgress() async throws {
        let database = try MarginDatabase.inMemory()
        let work = makeList("Work", key: "a2")
        let errands = makeList("Errands", key: "a1")
        try await database.writer.write { db in
            try work.insert(db)
            try errands.insert(db)
            try makeItem("open").insert(db)
            var done = makeItem("done", in: work.id)
            done.state = .done
            done.completedAt = testNow
            try done.insert(db)
            done.id = UUID()
            done.completedAt = testNow.addingTimeInterval(-86400)
            try done.insert(db)
            var skipped = makeItem("skipped", in: work.id)
            skipped.state = .skipped
            try skipped.insert(db)
            try makeItem("left", in: work.id).insert(db)
            for index in 0 ..< 5 {
                try makeNote("note \(index)", age: Double(index)).insert(db)
            }
            try makeNote("pinned", pinned: true).insert(db)
        }
        var stream = database.home(calendar: utcCalendar, now: { testNow }).makeAsyncIterator()
        let home = try #require(try await stream.next())
        #expect(home.upNext.map(\.text) == ["open"])
        #expect(home.doneToday.count == 1)
        #expect(home.pinnedNotes.map(\.title) == ["pinned"])
        #expect(home.recentNotes.map(\.title) == ["note 0", "note 1", "note 2"])
        #expect(home.lists.map(\.list.title) == ["Today", "Errands", "Work"])
        #expect(home.lists.map(\.done) == [0, 0, 2])
        #expect(home.lists.map(\.total) == [1, 0, 3])
    }

    @Test func trackedListIsTheDots() async throws {
        let database = try MarginDatabase.inMemory()
        let commands = CommandLog(database)
        let trip = makeList("Trip")
        try await database.writer.write { db in
            try trip.insert(db)
            try makeItem("today").insert(db)
            var section = makeItem("Pack", in: trip.id, key: "a0")
            section.kind = .section
            try section.insert(db)
            var socks = makeItem("socks", in: trip.id)
            socks.parentID = section.id
            try socks.insert(db)
            try makeItem("next week", in: trip.id, key: "a1", due: testNow.addingTimeInterval(7 * 86400)).insert(db)
            var done = makeItem("done", in: trip.id, key: "a2")
            done.state = .done
            done.completedAt = testNow
            try done.insert(db)
        }
        func home() async throws -> HomeContents {
            try await database.writer.read { try MarginDatabase.fetchHome($0, now: testNow, calendar: utcCalendar) }
        }
        #expect(try await home().trackedListID == TaskList.todayID)

        try await database.track(trip.id)
        let tracked = try await home()
        #expect(tracked.trackedListID == trip.id)
        #expect(tracked.upNext.map(\.text) == ["socks", "next week"])
        #expect(tracked.today.map(\.text) == ["today"])

        // Deleting it goes back to Today, and undo tracks it again.
        let deletion = try await commands.perform(.deleteList(trip.id))
        #expect(try await home().trackedListID == TaskList.todayID)
        #expect(try await home().upNext.map(\.text) == ["today"])
        await #expect(throws: CommandError.notFound(trip.id)) { try await database.track(trip.id) }
        try await commands.undo(deletion?.id)
        #expect(try await home().trackedListID == trip.id)

        // Only one at a time.
        try await database.track(TaskList.todayID)
        #expect(try await home().trackedListID == TaskList.todayID)
        let rows = try await database.writer.read { try Int.fetchOne($0, sql: "SELECT count(*) FROM setting") }
        #expect(rows == 1)
    }

    @Test func listsCountOverdueAndTodayStartsFreshEachDay() async throws {
        let database = try MarginDatabase.inMemory()
        let work = makeList("Work")
        let midnight = utcCalendar.startOfDay(for: testNow)
        try await database.writer.write { db in
            try work.insert(db)
            for (offset, list) in [(-1.0, TaskList.todayID), (-13 * 3600, TaskList.todayID), (-13 * 3600, work.id)] {
                var done = makeItem("done", in: list)
                done.state = .done
                done.completedAt = testNow.addingTimeInterval(offset)
                try done.insert(db)
            }
            try makeItem("late", in: work.id, due: testNow.addingTimeInterval(-60)).insert(db)
            try makeItem("soon", in: work.id, due: testNow.addingTimeInterval(60)).insert(db)
            var allDay = makeItem("all day", in: work.id)
            allDay.due = DueDate(date: midnight, hasTime: false)
            try allDay.insert(db)
        }
        var stream = database.home(calendar: utcCalendar, now: { testNow }).makeAsyncIterator()
        let lists = try #require(try await stream.next()).lists
        #expect(lists.map(\.done) == [1, 1])
        #expect(lists.map(\.total) == [1, 4])
        #expect(lists.map(\.overdue) == [0, 1])
        #expect(lists.map(\.hasDates) == [false, true])
    }
}
