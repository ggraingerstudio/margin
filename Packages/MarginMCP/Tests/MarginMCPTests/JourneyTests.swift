import Foundation
import MarginKit
import MarginStore
import Testing
@testable import MarginMCP

/// Whole user journeys through the store, the command log, search and the MCP tools together,
/// the way the app strings them. Each starts from an empty database in memory.
struct JourneyTests {
    private let database: MarginDatabase
    private let log: CommandLog
    private let now = Date()

    init() throws {
        database = try MarginDatabase.inMemory()
        log = CommandLog(database)
    }

    private func capture(_ text: String, lists: [TaskList]) -> CaptureResult {
        CaptureParser.parse(
            text,
            now: now,
            calendar: .current,
            locale: Locale(identifier: "en_US"),
            lists: lists.map(\.title)
        )
    }

    private func progress(_ id: UUID) async throws -> ListProgress? {
        try await database.homeNow(now: now).lists.first { $0.list.id == id }
    }

    /// Capture with a date, urgency and list; it lands in that list and Up next, is found by
    /// search, checks off, and comes back with undo.
    @Test func captureFindCompleteUndo() async throws {
        let work = UUID()
        try await log.perform(.addList(id: work, title: "Work"))
        let lists = try await database.homeNow(now: now).lists.map(\.list)
        let parsed = capture("Call Dana tmrw 4pm #work !high", lists: lists)
        #expect(parsed.title == "Call Dana")
        #expect(parsed.priority == .high)
        #expect(parsed.due?.hasTime == true)
        let index = try #require(parsed.listToken.flatMap { ListMatcher.bestMatch(for: $0, in: lists.map(\.title)) })
        #expect(lists[index].id == work)

        let item = NewItem(text: parsed.title, due: parsed.due, priority: parsed.priority)
        try await log.perform(.add(item, to: Placement(list: work)))
        #expect(try await progress(work)?.total == 1)
        #expect(try await database.search("dana").items.map(\.item.id) == [item.id])

        try await log.perform(.setState(item: item.id, .done))
        #expect(try await progress(work)?.done == 1)
        _ = try await log.undo()
        #expect(try await progress(work)?.done == 0)
        #expect(try await database.itemNow(item.id)?.state == .open)
    }

    /// A note and a to-do about the same thing both show in search; renaming the note
    /// moves it out of the results.
    @Test func notesAndTodosSearchTogether() async throws {
        let note = UUID()
        try await log.perform(.addNote(id: note, title: "Trip to Lisbon", body: "Book flights\n\n#travel"))
        try await log.perform(.add(NewItem(text: "Renew passport for Lisbon"), to: Placement(list: TaskList.todayID)))
        var found = try await database.search("lisb")
        #expect(found.notes.map(\.id) == [note])
        #expect(found.items.count == 1)
        #expect(found.items.first?.listTitle == "Today")

        try await log.perform(.editNote(note, title: "Trip to Porto", body: "Book flights"))
        found = try await database.search("lisb")
        #expect(found.notes.isEmpty)
        #expect(found.items.count == 1)
    }

    /// An AI app adds a to-do; the user sees it in Up next marked as the app's, and can undo it
    /// like their own.
    @Test func aiAddsTheUserUndoes() async throws {
        let tools = MarginTools(database: database, commands: log, now: { now })
        let claude = MCPClient(kind: .claude)
        _ = try await tools.call("add_todo", arguments: ["text": "Draft the launch post"], by: claude)
        let upNext = try await database.homeNow(now: now).upNext
        #expect(upNext.map(\.text) == ["Draft the launch post"])
        #expect(upNext.first?.source == .mcp(app: "Claude"))

        _ = try await log.undo()
        #expect(try await database.homeNow(now: now).upNext.isEmpty)
    }

    /// With the switch off an AI app can't check anything off; turned on, it can, and the user
    /// can still undo it.
    @Test func permissionsGateCompletion() async throws {
        let tools = MarginTools(database: database, commands: log, now: { now })
        let core = MCPCore(toolbox: tools, serverVersion: "test")
        var chatgpt = MCPClient(kind: .chatgpt)
        let added = try await tools.call("add_todo", arguments: ["text": "Pay rent"], by: chatgpt)
        let id = try #require(try JSONDecoder().decode(JSONValue.self, from: Data(added.utf8))["added"]?["id"])
        let call: JSONValue = [
            "jsonrpc": "2.0", "id": 1, "method": "tools/call",
            "params": ["name": "complete_todo", "arguments": ["id": id]],
        ]

        var reply = try await send(call, to: core, from: chatgpt)
        #expect(reply["result"]?["isError"] == true)
        // The refusal says where the switch is.
        #expect("\(reply)".contains("Settings → Permissions"))
        #expect(try await database.itemNow(UUID(uuidString: id.stringValue ?? "") ?? UUID())?.state == .open)

        chatgpt.permissions.completeOrDelete = true
        reply = try await send(call, to: core, from: chatgpt)
        #expect(reply["result"]?["isError"] == false)
        let uuid = try #require(UUID(uuidString: id.stringValue ?? ""))
        #expect(try await database.itemNow(uuid)?.state == .done)
        _ = try await log.undo()
        #expect(try await database.itemNow(uuid)?.state == .open)
    }

    /// Deleting a list takes its to-dos with it; undo brings both back. Today can't go.
    @Test func deleteListAndUndo() async throws {
        let errands = UUID()
        try await log.perform(.addList(id: errands, title: "Errands"))
        let milk = NewItem(text: "Milk")
        try await log.perform(.add(milk, to: Placement(list: errands)))
        try await log.perform(.deleteList(errands))
        #expect(try await progress(errands) == nil)
        #expect(try await database.search("milk").items.isEmpty)

        _ = try await log.undo()
        #expect(try await progress(errands)?.total == 1)
        #expect(try await database.search("milk").items.count == 1)
        await #expect(throws: CommandError.builtInList) { try await log.perform(.deleteList(TaskList.todayID)) }
    }

    private func send(_ message: JSONValue, to core: MCPCore, from client: MCPClient) async throws -> JSONValue {
        let data = try #require(try await core.handle(JSONEncoder().encode(message), from: client))
        return try JSONDecoder().decode(JSONValue.self, from: data)
    }
}
