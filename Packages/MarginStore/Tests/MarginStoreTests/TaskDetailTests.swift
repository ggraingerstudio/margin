import Foundation
import GRDB
import MarginKit
import Testing
@testable import MarginStore

struct TaskDetailTests {
    private let database: MarginDatabase
    private let log: CommandLog

    init() throws {
        database = try MarginDatabase.inMemory()
        log = CommandLog(database, now: { testNow })
    }

    @Test func aTaskPointsToOneTicket() async throws {
        let id = UUID()
        try await log.perform(.add(NewItem(id: id, text: "installer"), to: Placement()))
        let first = try #require(TicketLink("linear.app/margin/issue/MRG-51"))
        let second = try #require(TicketLink("github.com/margin/app/issues/7"))
        try await log.perform(.setLink(item: id, first))
        #expect(try await links() == [id: "MRG-51"])
        try await #expect(log.perform(.setLink(item: id, first)) == nil)
        try await log.perform(.setLink(item: id, second))
        #expect(try await links() == [id: "#7"])
        try await log.perform(.setLink(item: id, nil))
        #expect(try await links().isEmpty)
        try await log.undo()
        #expect(try await links() == [id: "#7"])
        try await log.undo()
        #expect(try await links() == [id: "MRG-51"])
        try await log.redo()
        #expect(try await links() == [id: "#7"])
    }

    @Test func sectionsHaveNoDetails() async throws {
        let section = UUID()
        try await log.perform(.add(NewItem(id: section, kind: .section, text: "Build"), to: Placement()))
        for command in [
            Command.setNotes(item: section, "x"),
            .setPriority(item: section, .low),
            .setLink(item: section, TicketLink("linear.app/margin/issue/MRG-51")),
        ] {
            await #expect(throws: CommandError.notATask) { try await log.perform(command) }
        }
    }

    private func links() async throws -> [UUID: String] {
        let contents = try await database.writer.read { try MarginDatabase.fetchContents($0, ofList: TaskList.todayID) }
        return (contents?.links ?? [:]).mapValues(\.ticketID)
    }
}
