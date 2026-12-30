import Foundation
import GRDB
import MarginKit
import Testing
@testable import MarginStore

struct FolderTests {
    private let database: MarginDatabase
    private let log: CommandLog

    init() throws {
        database = try MarginDatabase.inMemory()
        log = CommandLog(database, now: { testNow })
    }

    @Test func groupsNotesByFolder() async throws {
        let standups = UUID()
        let inside = UUID()
        let outside = UUID()
        try await log.perform(.addFolder(id: standups, title: "Standups"))
        try await log.perform(.addNote(id: inside, title: "Mon, Dec 21", body: "", folder: standups))
        try await log.perform(.addNote(id: outside, title: "Reading", body: ""))
        let index = try await index()
        #expect(index.folders.map(\.folder.title) == ["Standups"])
        #expect(index.folders.first?.notes.map(\.id) == [inside])
        #expect(index.recent.map(\.id) == [outside])
    }

    @Test func movesANoteInAndOut() async throws {
        let folder = UUID()
        let note = UUID()
        try await log.perform(.addFolder(id: folder, title: "Work"))
        try await log.perform(.addNote(id: note, title: "Plan", body: ""))
        try await log.perform(.moveNote(note, toFolder: folder))
        #expect(try await index().folders.first?.notes.map(\.id) == [note])
        try await log.undo()
        #expect(try await index().recent.map(\.id) == [note])
        try await log.perform(.moveNote(note, toFolder: folder))
        try await log.perform(.moveNote(note, toFolder: nil))
        #expect(try await index().folders.first?.notes.isEmpty == true)
    }

    @Test func deletingAFolderKeepsItsNotes() async throws {
        let folder = UUID()
        let note = UUID()
        try await log.perform(.addFolder(id: folder, title: "Standups"))
        try await log.perform(.addNote(id: note, title: "Mon, Dec 21", body: "", folder: folder))
        try await log.perform(.deleteFolder(folder))
        var index = try await index()
        #expect(index.folders.isEmpty)
        #expect(index.recent.map(\.id) == [note])
        // Undo brings the folder back with its notes in it.
        try await log.undo()
        index = try await self.index()
        #expect(index.folders.first?.notes.map(\.id) == [note])
        #expect(index.recent.isEmpty)
    }

    @Test func renamesAndDatesAFolder() async throws {
        let folder = UUID()
        try await log.perform(.addFolder(id: folder, title: "Untitled"))
        try await log.perform(.editFolder(folder, title: "Standups", datesNotes: true))
        let saved = try #require(try await index().folders.first?.folder)
        #expect(saved.title == "Standups")
        #expect(saved.datesNotes)
    }

    @Test func pinnedNotesShowOnlyUnderPinned() async throws {
        let folder = UUID()
        let note = UUID()
        try await log.perform(.addFolder(id: folder, title: "Work"))
        try await log.perform(.addNote(id: note, title: "Plan", body: "", folder: folder))
        try await database.writer.write { try $0.execute(sql: "UPDATE note SET pinned = 1") }
        let index = try await index()
        #expect(index.pinned.map(\.id) == [note])
        #expect(index.folders.first?.notes.isEmpty == true)
        try await database.writer.write { try $0.execute(sql: "UPDATE note SET pinned = 0") }
        #expect(try await self.index().folders.first?.notes.map(\.id) == [note])
    }

    @Test func cantFileIntoAMissingFolder() async {
        let missing = UUID()
        await #expect(throws: CommandError.notFound(missing)) {
            try await log.perform(.addNote(id: UUID(), title: "x", body: "", folder: missing))
        }
    }

    @Test func datedTitles() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12)))
        let title = NoteFolder.datedTitle(for: date, calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect(title == "Mon, Dec 21")
    }

    private func index() async throws -> NotesIndex {
        try await database.writer.read { try MarginDatabase.fetchNotesIndex($0) }
    }
}
