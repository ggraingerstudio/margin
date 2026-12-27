import Foundation
import MarginKit
import MarginStore

/// Margin's tools (spec: MCP server): add a to-do or note, read lists, search, see Up next, and
/// complete or delete a to-do. Every change goes through the command log, so the user can undo
/// it, and carries `mcp:<app>` so its row says who added it.
public struct MarginTools: MCPToolbox {
    let database: MarginDatabase
    let commands: CommandLog
    let now: @Sendable () -> Date

    public init(database: MarginDatabase, commands: CommandLog, now: @escaping @Sendable () -> Date = { Date() }) {
        self.database = database
        self.commands = commands
        self.now = now
    }

    public var tools: [MCPTool] {
        [
            MCPTool(
                name: "add_todo",
                description: """
                Add a to-do. Write it as the user would: "Call Dana fri 3pm !high" sets a due date and makes it \
                urgent; "#Groceries" or `list` puts it in that list. Without a list it goes to Today.
                """,
                inputSchema: Self.schema(
                    [
                        "text": Self.string("The to-do, in plain words."),
                        "list": Self.string("A list's title or id. Optional."),
                    ],
                    required: ["text"]
                ),
                needs: .addTodos
            ),
            MCPTool(
                name: "add_note",
                description: "Add a note. The body is Markdown: \"- [ ] \" lines are checkboxes.",
                inputSchema: Self.schema(
                    ["title": Self.string("The note's title."), "body": Self.string("The note's text. Optional.")],
                    required: ["title"]
                ),
                needs: .addTodos
            ),
            MCPTool(
                name: "list_lists",
                description: "Every list, Today first, with its id and how many to-dos are done.",
                inputSchema: Self.schema([:]),
                needs: .read
            ),
            MCPTool(
                name: "get_list",
                description: "One list's to-dos and sections, in order, with ids, states and due dates.",
                inputSchema: Self.schema(["list": Self.string("The list's title or id.")], required: ["list"]),
                needs: .read
            ),
            MCPTool(
                name: "search",
                description: "Find notes and to-dos containing every word; each word may be the start of one.",
                inputSchema: Self.schema(["query": Self.string("Words to find.")], required: ["query"]),
                needs: .read
            ),
            MCPTool(
                name: "get_up_next",
                description: "What's planned for today, most pressing first: overdue, then due soonest, then urgent.",
                inputSchema: Self.schema(["limit": [
                    "type": "integer",
                    "description": "At most this many. Default 10.",
                ]]),
                needs: .read
            ),
            MCPTool(
                name: "complete_todo",
                description: "Check off a to-do by id. The user can undo it in Margin.",
                inputSchema: Self.schema(
                    ["id": Self.string("The to-do's id, from get_list, get_up_next or search.")],
                    required: ["id"]
                ),
                needs: .completeOrDelete
            ),
            MCPTool(
                name: "delete_todo",
                description: "Delete a to-do by id. The user can undo it in Margin.",
                inputSchema: Self.schema(["id": Self.string("The to-do's id.")], required: ["id"]),
                needs: .completeOrDelete
            ),
        ]
    }

    public func call(_ name: String, arguments: JSONValue, by client: MCPClient) async throws -> String {
        let source = Item.Source.mcp(app: client.kind.sourceName)
        switch name {
        case "add_todo": return try await addTodo(arguments, source: source)
        case "add_note": return try await addNote(arguments, source: source)
        case "list_lists": return try await listLists()
        case "get_list": return try await getList(arguments)
        case "search": return try await search(arguments)
        case "get_up_next": return try await upNext(arguments)
        case "complete_todo": return try await finish(arguments, source: source, delete: false)
        case "delete_todo": return try await finish(arguments, source: source, delete: true)
        default: throw MCPToolError("Unknown tool: \(name)")
        }
    }

    // MARK: Writes

    private func addTodo(_ arguments: JSONValue, source: Item.Source) async throws -> String {
        let text = try Self.required("text", in: arguments)
        let home = try await database.homeNow(now: now())
        let lists = home.lists.map(\.list)
        let capture = CaptureParser.parse(
            text, now: now(), calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent, lists: lists.map(\.title)
        )
        let named = try arguments["list"]?.stringValue.map { try Self.find($0, in: lists) }
            ?? capture.listToken.flatMap { ListMatcher.bestMatch(for: $0, in: lists.map(\.title)) }.map { lists[$0] }
        let list = named ?? lists.first { $0.id == TaskList.todayID }
        guard let list else { throw MCPToolError("Margin has no Today list right now.") }
        let title = capture.title.isEmpty ? text : capture.title
        let item = NewItem(text: title, due: capture.due, priority: capture.priority)
        try await commands.perform(.add(item, to: Placement(list: list.id)), by: source)
        return try Self.json([
            "added": [
                "id": .string(item.id.uuidString),
                "text": .string(title),
                "list": .string(list.title),
                "due": Self.due(capture.due),
                "urgent": .bool(capture.priority == .high),
            ],
        ])
    }

    private func addNote(_ arguments: JSONValue, source: Item.Source) async throws -> String {
        let title = try Self.required("title", in: arguments)
        let id = UUID()
        try await commands.perform(
            .addNote(id: id, title: title, body: arguments["body"]?.stringValue ?? ""),
            by: source
        )
        return try Self.json(["added": ["id": .string(id.uuidString), "title": .string(title)]])
    }

    private func finish(_ arguments: JSONValue, source: Item.Source, delete: Bool) async throws -> String {
        let text = try Self.required("id", in: arguments)
        guard let id = UUID(uuidString: text), let item = try await database.itemNow(id), item.kind == .task else {
            throw MCPToolError("No to-do has the id \(text). Use get_list or search to find it.")
        }
        if delete {
            try await commands.perform(.delete(item: id), by: source)
            return try Self.json(["deleted": ["id": .string(text), "text": .string(item.text)]])
        }
        guard item.state != .done else {
            return try Self.json(["alreadyDone": ["id": .string(text), "text": .string(item.text)]])
        }
        do {
            try await commands.perform(.setState(item: id, .done), by: source)
        } catch let CommandError.openSubtasks(_, open) {
            throw MCPToolError("“\(item.text)” has \(open.count) open to-dos under it; finish those first.")
        }
        return try Self.json(["completed": ["id": .string(text), "text": .string(item.text)]])
    }

    // MARK: Reads

    private func listLists() async throws -> String {
        let home = try await database.homeNow(now: now())
        return try Self.json(["lists": .array(home.lists.map { progress in
            [
                "id": .string(progress.list.id.uuidString), "title": .string(progress.list.title),
                "done": .number(Double(progress.done)), "total": .number(Double(progress.total)),
                "overdue": .number(Double(progress.overdue)),
            ]
        })])
    }

    private func getList(_ arguments: JSONValue) async throws -> String {
        let name = try Self.required("list", in: arguments)
        let lists = try await database.homeNow(now: now()).lists.map(\.list)
        let list = try Self.find(name, in: lists)
        guard let contents = try await database.listNow(list.id) else {
            throw MCPToolError("The list “\(name)” is gone.")
        }
        return try Self.json([
            "id": .string(list.id.uuidString), "title": .string(list.title),
            "lines": .array(contents.rows.map { row in Self.describe(row.item, depth: row.depth) }),
        ])
    }

    private func search(_ arguments: JSONValue) async throws -> String {
        let query = try Self.required("query", in: arguments)
        let found = try await database.search(query, limit: 20)
        return try Self.json([
            "notes": .array(found.notes.map { [
                "id": .string($0.id.uuidString),
                "title": .string($0.title),
                "snippet": .string($0.snippet),
            ] }),
            "todos": .array(found.items.map { match in
                var line = Self.describe(match.item, depth: 0)
                if case var .object(object) = line {
                    object["list"] = .string(match.listTitle)
                    line = .object(object)
                }
                return line
            }),
        ])
    }

    private func upNext(_ arguments: JSONValue) async throws -> String {
        let limit = max(1, min(arguments["limit"]?.intValue ?? 10, 50))
        let home = try await database.homeNow(now: now())
        return try Self.json(["upNext": .array(home.upNext.prefix(limit).map { Self.describe($0, depth: 0) })])
    }

    // MARK: Helpers

    static func describe(_ item: Item, depth: Int) -> JSONValue {
        var line: [String: JSONValue] = [
            "id": .string(item.id.uuidString),
            "kind": .string(item.kind == .section ? "section" : "todo"),
            "text": .string(item.text),
        ]
        if item.kind == .task {
            line["state"] = .string(item.state.rawValue)
            line["due"] = due(item.due)
            if item.priority == .high {
                line["urgent"] = true
            }
        }
        if depth > 0 {
            line["depth"] = .number(Double(depth))
        }
        if case let .mcp(app) = item.source {
            line["addedBy"] = .string(app)
        }
        return .object(line)
    }

    static func due(_ due: DueDate?) -> JSONValue {
        guard let due else { return .null }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = due.hasTime ? [.withInternetDateTime] : [.withFullDate]
        formatter.timeZone = .autoupdatingCurrent
        return .string(formatter.string(from: due.date))
    }

    /// A list by id, exact title, or best guess at the title.
    static func find(_ name: String, in lists: [TaskList]) throws -> TaskList {
        if let id = UUID(uuidString: name), let list = lists.first(where: { $0.id == id }) {
            return list
        }
        if let list = lists.first(where: { $0.title.caseInsensitiveCompare(name) == .orderedSame }) {
            return list
        }
        if let index = ListMatcher.bestMatch(for: name, in: lists.map(\.title)) {
            return lists[index]
        }
        throw MCPToolError("No list is called “\(name)”. Lists: \(lists.map(\.title).joined(separator: ", ")).")
    }

    static func required(_ key: String, in arguments: JSONValue) throws -> String {
        guard let value = arguments[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty
        else { throw MCPToolError("Missing “\(key)”.") }
        return value
    }

    static func json(_ value: JSONValue) throws -> String {
        value.jsonText
    }

    static func string(_ description: String) -> JSONValue {
        ["type": "string", "description": .string(description)]
    }

    static func schema(_ properties: [String: JSONValue], required: [String] = []) -> JSONValue {
        ["type": "object", "properties": .object(properties), "required": .array(required.map(JSONValue.string))]
    }
}
