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

    @Test func cantEditANoteThatIsntThere() async throws {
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

    private func tagCount() async throws -> Int {
        try await database.writer.read { try Tag.fetchCount($0) }
    }
}
