import Foundation
import MarginKit
import MarginStore

/// To-dos and sections: adding, changing, moving, checking off, deleting, and undo.
extension MarginTools {
    static let todoTools: [Tool] = [
        Tool(spec: MCPTool(
            name: "add_todo",
            description: """
            Add a to-do. Write it as the user would: "Call Dana fri 3pm !high" sets a due date and makes it \
            urgent; "#Groceries" or `list` puts it in that list. Without a list it goes to Today. `parent` \
            nests it; `after` places it.
            """,
            inputSchema: schema(
                placementProperties.merging(["text": string("The to-do, in plain words.")]) { $1 },
                required: ["text"]
            ),
            needs: .addTodos
        )) { tools, call in try await tools.addTodo(call) },
        Tool(spec: MCPTool(
            name: "update_todo",
            description: """
            Change a to-do: its text, due date (plain words like "fri 3pm", or "none"), priority or urgent, \
            details (the notes under it), or ticket link (a Linear, GitHub or Jira URL; "" removes it). \
            Only what's given changes.
            """,
            inputSchema: schema([
                "id": string("The to-do's id."), "text": string("New text."),
                "due": string("When it's due, or “none”."),
                "urgent": boolean("Urgent or not."), "priority": string("none, low, medium or high."),
                "details": string("The notes under it; \"\" clears them."),
                "link": string("A ticket URL; \"\" removes it."),
            ], required: ["id"]),
            needs: .addTodos
        )) { tools, call in try await tools.updateTodo(call) },
        Tool(spec: MCPTool(
            name: "move_todo",
            description: """
            Move a to-do or section, with everything nested under it: to another list, under another line \
            (`parent`), after a line, or first or last. `parent: ""` moves it out to the top level.
            """,
            inputSchema: schema(
                placementProperties.merging(["id": string("The line to move.")]) { $1 },
                required: ["id"]
            ),
            needs: .addTodos
        )) { tools, call in try await tools.moveTodo(call) },
        Tool(spec: MCPTool(
            name: "add_section",
            description: "Add a section heading to a list. The to-dos below it, up to the next heading, go under it.",
            inputSchema: schema(
                placementProperties.merging(["title": string("The heading.")]) { $1 },
                required: ["title", "list"]
            ),
            needs: .addTodos
        )) { tools, call in try await tools.addSection(call) },
    ]

    static let moreTodoTools: [Tool] = [
        Tool(spec: MCPTool(
            name: "make_section",
            description: "Turn a to-do into a section heading; the to-dos below it go under it.",
            inputSchema: schema(
                ["id": string("The to-do's id."), "title": string("The heading. Default: its text.")],
                required: ["id"]
            ),
            needs: .addTodos
        )) { tools, call in try await tools.makeSection(call) },
        Tool(spec: MCPTool(
            name: "complete_todo",
            description: "Check off a to-do by id. The user can undo it in Margin.",
            inputSchema: schema(
                ["id": string("The to-do's id, from get_list, get_up_next or search.")],
                required: ["id"]
            ),
            needs: .completeOrDelete
        )) { tools, call in try await tools.setState(call, .done) },
        Tool(spec: MCPTool(
            name: "set_todo_state",
            description: "Check off, skip, or reopen a to-do: state is done, skipped or open.",
            inputSchema: schema(
                ["id": string("The to-do's id."), "state": string("done, skipped or open.")],
                required: ["id", "state"]
            ),
            needs: .completeOrDelete
        )) { tools, call in
            guard let state = call.string("state").flatMap({ Item.State(rawValue: $0.lowercased()) }) else {
                throw MCPToolError("State is done, skipped or open.")
            }
            return try await tools.setState(call, state)
        },
        Tool(spec: MCPTool(
            name: "delete_todo",
            description: "Delete a to-do or section, with everything nested under it. The user can undo it.",
            inputSchema: schema(["id": string("The line's id.")], required: ["id"]),
            needs: .completeOrDelete
        )) { tools, call in try await tools.deleteTodo(call) },
        Tool(spec: MCPTool(
            name: "undo",
            description: "Take back the last change this app made in Margin. The user's own changes are left alone.",
            inputSchema: schema([:]),
            needs: .addTodos
        )) { tools, call in try await tools.undo(call) },
    ]

    func addTodo(_ call: Call) async throws -> JSONValue {
        let text = try call.required("text")
        let capture = try await CaptureParser.parse(
            text, now: now(), calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent, lists: lists().map(\.title)
        )
        var placement = try await placement(call, defaultList: TaskList.todayID)
        if call.string("list") == nil, call.string("parent") == nil, call.string("after") == nil,
           let token = capture.listToken
        {
            placement.listID = try await list(token).id
        }
        let title = capture.title.isEmpty ? text : capture.title
        let item = NewItem(text: title, due: capture.due, priority: capture.priority)
        try await perform(.add(item, to: placement), call)
        let listTitle = try await lists().first { $0.id == placement.listID }?.title ?? ""
        return ["added": [
            "id": .string(item.id.uuidString), "text": .string(title), "list": .string(listTitle),
            "due": Self.due(capture.due), "urgent": .bool(capture.priority == .high),
        ]]
    }

    func updateTodo(_ call: Call) async throws -> JSONValue {
        let item = try await task(call)
        var changed: [JSONValue] = []
        if let text = call.string("text"), !text.isEmpty, text != item.text {
            try await perform(.editText(item: item.id, text: text), call)
            changed.append("text")
        }
        if let text = call.string("due"), let due = try due(from: text) {
            try await perform(.setDue(item: item.id, due), call)
            changed.append("due")
        }
        if let priority = try Self.priority(call) {
            try await perform(.setPriority(item: item.id, priority), call)
            changed.append("priority")
        }
        if let details = call["details"]?.stringValue {
            try await perform(.setNotes(item: item.id, details), call)
            changed.append("details")
        }
        if let text = call.string("link") {
            let link = text.isEmpty ? nil : TicketLink(text)
            guard text.isEmpty || link != nil else {
                throw MCPToolError("“\(text)” isn't a Linear, GitHub or Jira ticket address.")
            }
            try await perform(.setLink(item: item.id, link), call)
            changed.append("link")
        }
        let now = try await database.itemNow(item.id) ?? item
        return ["updated": Self.describe(now, depth: 0), "changed": .array(changed)]
    }

    func moveTodo(_ call: Call) async throws -> JSONValue {
        let item = try await item(call)
        var placement = try await placement(call, defaultList: item.listID)
        if call.string("parent") == nil, call.string("after") == nil, call.string("list") == nil {
            // Only `position`: stays among its siblings.
            placement.parentID = item.parentID
        }
        try await perform(.move(item: item.id, to: placement), call)
        let listTitle = try await lists().first { $0.id == placement.listID }?.title ?? ""
        return ["moved": ["id": .string(item.id.uuidString), "text": .string(item.text), "list": .string(listTitle)]]
    }

    func addSection(_ call: Call) async throws -> JSONValue {
        let title = try call.required("title")
        let item = NewItem(kind: .section, text: title)
        try await perform(.addSection(item, to: placement(call, defaultList: nil)), call)
        return ["added": ["id": .string(item.id.uuidString), "section": .string(title)]]
    }

    func makeSection(_ call: Call) async throws -> JSONValue {
        let item = try await task(call)
        let title = call.string("title").flatMap { $0.isEmpty ? nil : $0 } ?? item.text
        try await perform(.makeSection(item: item.id, title: title), call)
        return ["section": ["id": .string(item.id.uuidString), "title": .string(title)]]
    }

    func setState(_ call: Call, _ state: Item.State) async throws -> JSONValue {
        let item = try await task(call)
        guard item.state != state else {
            return ["unchanged": [
                "id": .string(item.id.uuidString),
                "text": .string(item.text),
                "state": .string(state.rawValue),
            ]]
        }
        try await perform(.setState(item: item.id, state), call)
        let verb = switch state {
        case .done: "completed"
        case .skipped: "skipped"
        case .open: "reopened"
        }
        return [verb: ["id": .string(item.id.uuidString), "text": .string(item.text)]]
    }

    func deleteTodo(_ call: Call) async throws -> JSONValue {
        let item = try await item(call)
        try await perform(.delete(item: item.id), call)
        return ["deleted": ["id": .string(item.id.uuidString), "text": .string(item.text)]]
    }

    func undo(_ call: Call) async throws -> JSONValue {
        guard let id = await commands.latest(by: call.source), let entry = try await commands.undo(id) else {
            throw MCPToolError("There's nothing of yours left to undo.")
        }
        return ["undid": .string(Self.summary(of: entry.command))]
    }

    /// "add “Milk”", for telling the AI what undo took back.
    static func summary(of command: Command) -> String {
        switch command {
        case let .add(item, _), let .addSection(item, _): "add “\(item.text)”"
        case let .addList(_, title): "make the list “\(title)”"
        case let .addNote(_, title, _, _): "add the note “\(title)”"
        case let .addFolder(_, title): "make the folder “\(title)”"
        default: String(describing: command).split(separator: "(").first.map(String.init) ?? "the last change"
        }
    }
}
