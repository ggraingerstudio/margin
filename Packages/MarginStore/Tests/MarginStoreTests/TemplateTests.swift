import Foundation
import MarginKit
import Testing
@testable import MarginStore

struct TemplateTests {
    private let database: MarginDatabase
    private let log: CommandLog

    init() throws {
        database = try MarginDatabase.inMemory()
        log = CommandLog(database, now: { testNow })
    }

    @Test func startersComeOnceAndCommandsStayUnique() async throws {
        try await database.addStarterTemplates()
        try await database.addStarterTemplates()
        #expect(try await database.templatesNow().map(\.command) == ["/trip-packing", "/weekly-review"])
        let id = UUID()
        try await log.perform(.addTemplate(id: id, name: "Trip", command: "/trip-packing", body: []))
        #expect(try await database.templatesNow().contains { $0.command == "/trip-packing-2" })
        try await log.undo()
        #expect(try await database.templatesNow().count == 2)
        try await log.perform(.deleteTemplate(#require(database.templatesNow().first?.id)))
        #expect(try await database.templatesNow().count == 1)
    }

    @Test func stampsNestedLinesWithDates() async throws {
        let lines = TemplateText.lines(from: "## Before\nBook ride +2d\n  Confirm\nPack")
        let items = NewItem.stamped(lines, now: testNow, calendar: .autoupdatingCurrent)
        try await log.perform(.stamp(items, to: Placement()))
        let rows = try #require(await database.listNow(TaskList.todayID)).rows
        #expect(rows.map(\.item.text).suffix(4) == ["Before", "Book ride", "Confirm", "Pack"])
        #expect(rows.first { $0.item.text == "Book ride" }?.item.due != nil)
        try await log.undo()
        #expect(try #require(await database.listNow(TaskList.todayID)).rows.allSatisfy { $0.item.text != "Pack" })
    }
}
