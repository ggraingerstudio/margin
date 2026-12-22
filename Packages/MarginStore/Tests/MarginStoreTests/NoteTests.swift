import Foundation
import GRDB
import MarginKit
import Testing
@testable import MarginStore

struct NoteTests {
    private let database: MarginDatabase
    private let log: CommandLog

    init() throws {
        database = try MarginDatabase.inMemory()
        log = CommandLog(database, now: { testNow })
    }

    @Test func savesANoteAndItsTags() async throws {
        let id = UUID()
        try await log.perform(.addNote(id: id, title: "Standup", body: "Cert #team #Work"))
        #expect(try await summary(id)?.tags == ["team", "Work"])
        try await log.perform(.editNote(id, title: "Standup", body: "Cert #work #later"), remembers: false)
        let edited = try #require(try await summary(id))
        #expect(edited.title == "Standup")
        #expect(edited.preview == "Cert #work #later")
        // The tag keeps the spelling it was first used with.
        #expect(edited.tags == ["later", "Work"])
        #expect(try await tagCount() == 3)
    }

    @Test func notesShareTags() async throws {
        let first = UUID()
        let second = UUID()
        try await log.perform(.addNote(id: first, title: "A", body: "#team"))
        try await log.perform(.addNote(id: second, title: "B", body: "#TEAM"))
        #expect(try await summary(second)?.tags == ["team"])
        #expect(try await tagCount() == 1)
    }

    @Test func typingIsntUndoneByTheLog() async throws {
        let id = UUID()
        try await log.perform(.addNote(id: id, title: "", body: ""), remembers: false)
        try await log.perform(.editNote(id, title: "Gift list", body: "Scarf"), remembers: false)
        #expect(try await log.undo() == nil)
        #expect(try await summary(id)?.title == "Gift list")
        try await #expect(log.perform(.editNote(id, title: "Gift list", body: "Scarf")) == nil)
    }

    @Test func undoingANewNoteTakesItAway() async throws {
        let id = UUID()
        try await log.perform(.addNote(id: id, title: "Reading", body: "#books"))
        try await log.undo()
        #expect(try await summary(id) == nil)
        try await log.redo()
        #expect(try await summary(id)?.tags == ["books"])
    }

    @Test func cantEditANoteThatIsntThere() async {
        let id = UUID()
        await #expect(throws: CommandError.notFound(id)) {
            try await log.perform(.editNote(id, title: "x", body: ""))
        }
    }

    @Test func countsTodosMadeFromANote() async throws {
        let id = UUID()
        try await log.perform(.addNote(id: id, title: "Standup", body: "Ask IT"))
        let line = Item.NoteLine(noteID: id, lineID: "1")
        try await log.perform(.promote(line: line, NewItem(text: "Ask IT"), to: Placement()))
        try await log.perform(.promote(line: line, NewItem(text: "Ask Dana"), to: Placement()))
        #expect(try await summary(id)?.openTodos == 2)
    }

    @Test func deletingAToDoLineDeletesItsTask() async throws {
        let id = UUID()
        let body = "Trip\n- [ ] Book the train ^abc123"
        try await log.perform(.addNote(id: id, title: "Lisbon", body: "Trip\nBook the train"))
        let line = Item.NoteLine(noteID: id, lineID: "abc123")
        let task = NewItem(text: "Book the train")
        try await log.perform(.promote(line: line, task, to: Placement(), body: body))
        #expect(try await openTasks(in: id) == 1)
        let entry = try await log.perform(.editNote(id, title: "Lisbon", body: "Trip\n"))
        #expect(try await openTasks(in: id) == 0)
        // Undo puts back both the line and its task.
        try await log.undo(entry?.id)
        #expect(try await openTasks(in: id) == 1)
        // So does typing the line back, as undo in the text does.
        try await log.perform(.editNote(id, title: "Lisbon", body: "Trip\n"), remembers: false)
        try await log.perform(.editNote(id, title: "Lisbon", body: body), remembers: false)
        #expect(try await openTasks(in: id) == 1)
    }

    @Test func convertsLinesToANewListWithOneUndo() async throws {
        let id = UUID()
        let list = UUID()
        try await log.perform(.addNote(id: id, title: "Trip", body: "Pack\nBook"))
        let lines = [
            NotePromotion(lineID: "aaa111", item: NewItem(text: "Pack")),
            NotePromotion(lineID: "bbb222", item: NewItem(text: "Book")),
        ]
        let body = "- [ ] Pack ^aaa111\n- [ ] Book ^bbb222"
        let entry = try await log.perform(
            .promoteLines(note: id, lines, to: Placement(list: list), body: body, newList: "Trip")
        )
        let texts = try await database.writer.read {
            try String.fetchAll(
                $0,
                sql: "SELECT text FROM item WHERE listId = ? AND deletedAt IS NULL ORDER BY sortKey",
                arguments: [list]
            )
        }
        #expect(texts == ["Pack", "Book"])
        try await log.undo(entry?.id)
        #expect(try await openTasks(in: id) == 0)
        let lists = try await database.writer.read {
            try Int.fetchOne($0, sql: "SELECT count(*) FROM list WHERE id = ? AND deletedAt IS NULL", arguments: [list])
        }
        #expect(lists == 0)
    }

    @Test func streamsOneNote() async throws {
        let id = UUID()
        var updates = database.note(id).makeAsyncIterator()
        #expect(try await updates.next() == .some(nil))
        try await log.perform(.addNote(id: id, title: "Reading", body: ""))
        #expect(try await updates.next()??.title == "Reading")
    }

    private func summary(_ id: UUID) async throws -> NoteSummary? {
        let index = try await database.writer.read { try MarginDatabase.fetchNotesIndex($0) }
        return (index.pinned + index.recent).first { $0.id == id }
    }

    private func openTasks(in note: UUID) async throws -> Int {
        try await database.writer.read {
            try Int.fetchOne(
                $0,
                sql: "SELECT count(*) FROM item WHERE noteId = ? AND deletedAt IS NULL",
                arguments: [note]
            ) ?? 0
        }
    }

    private func tagCount() async throws -> Int {
        try await database.writer.read { try Tag.fetchCount($0) }
    }
}
