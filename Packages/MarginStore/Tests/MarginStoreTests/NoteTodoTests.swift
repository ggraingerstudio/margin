import Foundation
import GRDB
import MarginKit
import Testing
@testable import MarginStore

/// To-dos made from a note's lines (spec N2).
struct NoteTodoTests {
    private let database: MarginDatabase
    private let log: CommandLog
    private let noteID = UUID()
    private let itemID = UUID()

    init() throws {
        database = try MarginDatabase.inMemory()
        log = CommandLog(database, now: { testNow })
    }

    @Test func promotingSavesTheLineAndUndoTakesBackBoth() async throws {
        try await promote()
        #expect(try await body() == "Intro\n- [ ] Ask IT ^abc123")
        #expect(try await item()?.noteLine == Item.NoteLine(noteID: noteID, lineID: "abc123"))
        try await log.undo()
        #expect(try await body() == "Intro\nAsk IT")
        #expect(try await item() == nil)
    }

    @Test func checkingTheTaskChecksTheLine() async throws {
        try await promote()
        try await log.perform(.setState(item: itemID, .done))
        #expect(try await body() == "Intro\n- [x] Ask IT ^abc123")
        try await log.perform(.setState(item: itemID, .open))
        #expect(try await body() == "Intro\n- [ ] Ask IT ^abc123")
    }

    @Test func checkingTheLineChecksTheTask() async throws {
        try await promote()
        try await log.perform(
            .editNote(noteID, title: "Standup", body: "Intro\n- [x] Ask IT ^abc123"),
            remembers: false
        )
        #expect(try await item()?.state == .done)
        try await log.perform(
            .editNote(noteID, title: "Standup", body: "Intro\n- [ ] Ask IT ^abc123"),
            remembers: false
        )
        #expect(try await item()?.state == .open)
    }

    @Test func editingTheTaskLeavesTheNote() async throws {
        try await promote()
        try await log.perform(.editText(item: itemID, text: "Ask IT for the cert"))
        #expect(try await body() == "Intro\n- [ ] Ask IT ^abc123")
        try await log.perform(.setState(item: itemID, .done))
        #expect(try await body() == "Intro\n- [x] Ask IT ^abc123")
    }

    @Test func undoKeepsLaterChecks() async throws {
        try await promote()
        let book = try await log.perform(.promote(
            line: Item.NoteLine(noteID: noteID, lineID: "def456"),
            NewItem(text: "Book"),
            to: Placement(),
            body: "Intro\n- [ ] Ask IT ^abc123\n- [ ] Book ^def456"
        ))
        try await log.perform(.setState(item: itemID, .done))
        try await log.undo(book?.id)
        #expect(try await body() == "Intro\n- [x] Ask IT ^abc123")
        try await log.undo()
        #expect(try await body() == "Intro\n- [ ] Ask IT ^abc123")
    }

    @Test func streamsTheNotesTodos() async throws {
        try await promote()
        var updates = database.noteTodos(noteID).makeAsyncIterator()
        let todos = try #require(try await updates.next())
        #expect(todos["abc123"]?.itemID == itemID)
        #expect(todos["abc123"]?.listID == TaskList.todayID)
        #expect(todos["abc123"]?.state == .open)
    }

    private func promote() async throws {
        try await log.perform(.addNote(id: noteID, title: "Standup", body: "Intro\nAsk IT"), remembers: false)
        try await log.perform(.promote(
            line: Item.NoteLine(noteID: noteID, lineID: "abc123"),
            NewItem(id: itemID, text: "Ask IT"),
            to: Placement(),
            body: "Intro\n- [ ] Ask IT ^abc123"
        ))
    }

    private func body() async throws -> String? {
        try await database.writer.read { try Note.fetchOne($0, id: noteID)?.body }
    }

    private func item() async throws -> Item? {
        try await database.writer.read { db in
            try Item.fetchOne(db, id: itemID).flatMap { $0.record.deletedAt == nil ? $0 : nil }
        }
    }
}
