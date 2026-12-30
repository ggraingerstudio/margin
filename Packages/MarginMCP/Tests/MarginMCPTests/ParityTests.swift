import Foundation
import MarginKit
import MarginStore
import Testing
@testable import MarginMCP

/// An AI app can do what the user can: every kind of change, through the tools, with undo.
struct ParityTests {
    private let database: MarginDatabase
    private let log: CommandLog
    private let tools: MarginTools
    private let claude = MCPClient(kind: .claude, permissions: MCPPermissions(completeOrDelete: true))

    init() throws {
        database = try MarginDatabase.inMemory()
        log = CommandLog(database)
        tools = MarginTools(database: database, commands: log)
    }

    private func call(_ name: String, _ arguments: JSONValue = [:]) async throws -> JSONValue {
        let text = try await tools.call(name, arguments: arguments, by: claude)
        return try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    private func lines(_ list: String) async throws -> [JSONValue] {
        guard case let .array(lines) = try await call("get_list", ["list": .string(list)])["lines"] else { return [] }
        return lines
    }

    @Test func everyChangeHasATool() {
        let names = Set(tools.tools.map(\.name))
        let expected: Set = [
            "list_lists", "get_list", "get_up_next", "search", "create_list", "rename_list", "delete_list",
            "add_todo", "update_todo", "move_todo", "add_section", "make_section", "complete_todo",
            "set_todo_state", "delete_todo", "undo", "list_notes", "get_note", "add_note", "edit_note",
            "move_note", "create_folder", "update_folder", "delete_folder", "make_todo_from_note", "fold_section",
            "list_templates", "stamp_template", "save_template", "delete_template",
        ]
        #expect(names == expected)
    }

    @Test func templatesSaveStampDelete() async throws {
        let saved = try await call(
            "save_template",
            ["name": "Launch", "outline": "## Prep\nWrite notes +2d\n  Proofread"]
        )
        #expect(saved["command"] == "/launch")
        let stamped = try await call("stamp_template", ["template": "/launch", "list": "Today"])
        #expect(stamped["added"] == 3)
        #expect(try await lines("Today").map { $0["text"] }.suffix(3) == ["Prep", "Write notes", "Proofread"])
        _ = try await call("delete_template", ["template": "launch"])
        #expect(try await call("list_templates")["templates"] == .array([]))
    }

    @Test func listsCreateRenameDelete() async throws {
        let made = try await call("create_list", ["title": "Party", "todos": ["## Food", "Chips", "Cake sat !high"]])
        #expect(made["created"]?["title"] == "Party")
        let party = try await lines("Party")
        #expect(party.map { $0["text"] } == ["Food", "Chips", "Cake"])
        #expect(party.first?["kind"] == "section")
        #expect(party.last?["priority"] == "high")
        #expect(party.last?["parent"] == party.first?["id"])
        _ = try await log.undo()
        #expect(try await lines("Party").isEmpty)
        _ = try await log.redo()
        _ = try await call("rename_list", ["list": "party", "title": "Birthday"])
        #expect(try await lines("Birthday").count == 3)
        _ = try await call("delete_list", ["list": "Birthday"])
        await #expect(throws: MCPToolError.self) { try await call("get_list", ["list": "Birthday"]) }
        await #expect(throws: MCPToolError.self) { try await call("rename_list", ["list": "Today", "title": "X"]) }
    }

    @Test func todosChangeEverything() async throws {
        let id = try #require(try await call("add_todo", ["text": "Fix login"])["added"]?["id"])
        let updated = try await call("update_todo", [
            "id": id, "text": "Fix login bug", "due": "fri 3pm", "priority": "medium",
            "details": "Safari only", "link": "https://linear.app/acme/issue/MRG-51/login",
        ])
        #expect(updated["changed"] == ["text", "due", "priority", "details", "link"])
        let line = try #require(try await lines("Today").first)
        #expect(line["text"] == "Fix login bug")
        #expect(line["details"] == "Safari only")
        #expect(line["link"] != nil)
        #expect(line["due"] != JSONValue.null)
        _ = try await call("update_todo", ["id": id, "due": "none", "urgent": true])
        #expect(try await lines("Today").first?["due"] == JSONValue.null)
        #expect(try await lines("Today").first?["priority"] == "high")
        await #expect(throws: MCPToolError.self) { try await call("update_todo", ["id": id, "link": "not a ticket"]) }
    }

    @Test func movingNestingAndSections() async throws {
        _ = try await call("create_list", ["title": "Work"])
        let parent = try #require(try await call("add_todo", ["text": "Launch", "list": "Work"])["added"]?["id"])
        let child = try #require(try await call("add_todo", ["text": "Write post", "parent": parent])["added"]?["id"])
        var work = try await lines("Work")
        #expect(work.last?["parent"] == parent)
        #expect(work.last?["depth"] == 1)

        _ = try await call("move_todo", ["id": child, "list": "Today"])
        #expect(try await lines("Today").map { $0["text"] } == ["Write post"])
        _ = try await call("move_todo", ["id": child, "parent": parent])
        work = try await lines("Work")
        #expect(work.count == 2)

        _ = try await call("add_section", ["title": "Later", "list": "Work", "position": "first"])
        #expect(try await lines("Work").first?["kind"] == "section")
        let loose = try #require(try await call("add_todo", ["text": "Ideas", "list": "Work"])["added"]?["id"])
        _ = try await call("make_section", ["id": loose])
        #expect(try await lines("Work").contains { $0["text"] == "Ideas" && $0["kind"] == "section" })
    }

    @Test func statesSkipReopenAndBlockedParents() async throws {
        let parent = try #require(try await call("add_todo", ["text": "Trip"])["added"]?["id"])
        let child = try #require(try await call("add_todo", ["text": "Pack", "parent": parent])["added"]?["id"])
        await #expect(throws: MCPToolError.self) { try await call("complete_todo", ["id": parent]) }
        #expect(try await call("set_todo_state", ["id": child, "state": "skipped"])["skipped"] != nil)
        #expect(try await call("complete_todo", ["id": parent])["completed"] != nil)
        #expect(try await call("set_todo_state", ["id": parent, "state": "open"])["reopened"] != nil)
    }

    @Test func notesAndFolders() async throws {
        _ = try await call("create_folder", ["title": "Standups", "dated": true])
        let notes = try await call("list_notes")
        #expect(notes["folders"]?[0]?["dated"] == true)
        _ = try await call("add_note", ["title": "Mon", "body": "- [ ] Ship", "folder": "standups"])
        _ = try await call("edit_note", ["note": "Mon", "append": "- [ ] Review"])
        #expect(try await call("get_note", ["note": "mon"])["body"] == "- [ ] Ship\n- [ ] Review")
        _ = try await call("update_folder", ["folder": "Standups", "title": "Daily"])
        _ = try await call("move_note", ["note": "Mon", "folder": ""])
        #expect(try await call("get_note", ["note": "Mon"])["folder"] == JSONValue.null)
        _ = try await call("delete_folder", ["folder": "Daily"])
        #expect(try await call("list_notes")["folders"] == [])
    }

    @Test func noteLinesBecomeLinkedTodos() async throws {
        _ = try await call("add_note", ["title": "Trip", "body": "Ideas\n- Book flights\n- [ ] Pack bag\n## Later"])
        let added = try await call("make_todo_from_note", ["note": "Trip", "line": "book flights"])
        #expect(added["added"]?["text"] == "Book flights")
        let body = try #require(try await call("get_note", ["note": "Trip"])["body"]?.stringValue)
        #expect(body.contains("- [ ] Book flights ^"))
        #expect(try await lines("Today").map { $0["text"] } == ["Book flights"])
        _ = try await call("make_todo_from_note", ["note": "Trip", "line": "Pack", "list": "Today"])
        #expect(try await lines("Today").count == 2)
        await #expect(throws: MCPToolError.self) { try await call(
            "make_todo_from_note",
            ["note": "Trip", "line": "Book flights"]
        ) }
        await #expect(throws: MCPToolError.self) { try await call(
            "make_todo_from_note",
            ["note": "Trip", "line": "Later"]
        ) }
        await #expect(throws: MCPToolError.self) { try await call(
            "make_todo_from_note",
            ["note": "Trip", "line": "nope"]
        ) }
        _ = try await log.undo()
        #expect(try await lines("Today").count == 1)
    }

    @Test func sectionsFold() async throws {
        let section = try #require(try await call("add_section", ["title": "Later", "list": "Today"])["added"]?["id"])
        _ = try await call("fold_section", ["id": section, "folded": true])
        #expect(try await lines("Today").first?["folded"] == true)
        _ = try await call("fold_section", ["id": section, "folded": false])
        #expect(try await lines("Today").first?["folded"] == nil)
        let task = try #require(try await call("add_todo", ["text": "x"])["added"]?["id"])
        await #expect(throws: MCPToolError.self) { try await call("fold_section", ["id": task, "folded": true]) }
    }

    @Test func undoTakesBackOnlyTheAppsOwnWork() async throws {
        _ = try await call("add_todo", ["text": "From Claude"])
        try await log.perform(.add(NewItem(text: "From the user"), to: Placement()))
        #expect(try await call("undo")["undid"] == "add “From Claude”")
        #expect(try await lines("Today").map { $0["text"] } == ["From the user"])
        await #expect(throws: MCPToolError.self) { try await call("undo") }
    }
}

private extension JSONValue {
    subscript(index: Int) -> JSONValue? {
        if case let .array(array) = self, array.indices.contains(index) {
            return array[index]
        }
        return nil
    }
}
