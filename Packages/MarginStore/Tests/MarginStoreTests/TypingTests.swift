import Foundation
import GRDB
import MarginKit
import Testing
@testable import MarginStore

/// Lines are saved while they're typed; ⌘Z still sees one edit.
struct TypingTests {
    private let database: MarginDatabase
    private let log: CommandLog

    init() throws {
        database = try MarginDatabase.inMemory()
        log = CommandLog(database, now: { testNow })
    }

    @Test func typingSavedAsItGoesIsOneUndoStep() async throws {
        let milk = try await add("milk")
        let first = try #require(try await log.perform(.editText(item: milk, text: "Buy")))
        let second = try #require(try await log.perform(.editText(item: milk, text: "Buy oat"), extending: first.id))
        #expect(second.id == first.id)
        // Nothing new to save keeps the step.
        let same = try await log.perform(.editText(item: milk, text: "Buy oat"), extending: first.id)
        #expect(same?.id == first.id)
        try await log.undo()
        #expect(try await texts() == ["milk"])
        try await log.redo()
        #expect(try await texts() == ["Buy oat"])
    }

    @Test func typingBackToTheStartLeavesNothingToUndo() async throws {
        let milk = try await add("milk")
        let first = try #require(try await log.perform(.editText(item: milk, text: "mil")))
        let last = try await log.perform(.editText(item: milk, text: "milk"), extending: first.id)
        #expect(last == nil)
        // So this takes back adding it.
        try await log.undo()
        #expect(try await texts().isEmpty)
    }

    @Test func typingOnlyExtendsTheNewestStep() async throws {
        let milk = try await add("milk")
        let first = try #require(try await log.perform(.editText(item: milk, text: "Buy")))
        try await log.perform(.setState(item: milk, .done))
        let later = try #require(try await log.perform(.editText(item: milk, text: "Buy oat"), extending: first.id))
        #expect(later.id != first.id)
        try await log.undo()
        #expect(try await texts() == ["Buy"])
    }

    private func add(_ text: String) async throws -> UUID {
        let item = NewItem(text: text)
        try await log.perform(.add(item, to: Placement()))
        return item.id
    }

    private func texts() async throws -> [String] {
        try await database.writer.read { db in
            try Item.filter(Column("deletedAt") == nil).fetchAll(db).map(\.text)
        }
    }
}
