import Foundation
import MarginKit
import MarginStore

/// Reading, and lists themselves.
extension MarginTools {
    static let readTools: [Tool] = [
        Tool(spec: MCPTool(
            name: "list_lists",
            description: "Every list, Today first, with its id and how many to-dos are done and overdue.",
            inputSchema: schema([:]),
            needs: .read
        )) { tools, _ in try await tools.listLists() },
        Tool(spec: MCPTool(
            name: "get_list",
            description: "One list's to-dos and sections, in order, with ids, nesting, states, dates and details.",
            inputSchema: schema(["list": string("The list's title or id.")], required: ["list"]),
            needs: .read
        )) { tools, call in try await tools.getList(call) },
        Tool(spec: MCPTool(
            name: "get_up_next",
            description: "What's planned, most pressing first: overdue, then due soonest, then urgent.",
            inputSchema: schema(["limit": ["type": "integer", "description": "At most this many. Default 10."]]),
            needs: .read
        )) { tools, call in try await tools.upNext(call) },
        Tool(spec: MCPTool(
            name: "search",
            description: "Find notes and to-dos containing every word; each word may be the start of one.",
            inputSchema: schema(["query": string("Words to find.")], required: ["query"]),
            needs: .read
        )) { tools, call in try await tools.search(call) },
    ]

    static let listTools: [Tool] = [
        Tool(spec: MCPTool(
            name: "create_list",
            description: """
            Make a list, after the others. `todos` adds lines to it at once, each written as the user \
            would ("Milk", "Book flights fri !high"); start one with "## " for a section heading.
            """,
            inputSchema: schema(
                ["title": string("The list's name."), "todos": ["type": "array", "items": ["type": "string"]]],
                required: ["title"]
            ),
            needs: .addTodos
        )) { tools, call in try await tools.createList(call) },
        Tool(spec: MCPTool(
            name: "rename_list",
            description: "Rename a list. Today can't be renamed.",
            inputSchema: schema(
                ["list": string("The list's title or id."), "title": string("Its new name.")],
                required: ["list", "title"]
            ),
            needs: .addTodos
        )) { tools, call in try await tools.renameList(call) },
        Tool(spec: MCPTool(
            name: "delete_list",
            description: "Delete a list and everything in it. Today can't be deleted. The user can undo it.",
            inputSchema: schema(["list": string("The list's title or id.")], required: ["list"]),
            needs: .completeOrDelete
        )) { tools, call in try await tools.deleteList(call) },
    ]

    func listLists() async throws -> JSONValue {
        let home = try await database.homeNow(now: now())
        return ["lists": .array(home.lists.map { progress in
            [
                "id": .string(progress.list.id.uuidString), "title": .string(progress.list.title),
                "done": .number(Double(progress.done)), "total": .number(Double(progress.total)),
                "overdue": .number(Double(progress.overdue)),
            ]
        })]
    }

    func getList(_ call: Call) async throws -> JSONValue {
        let list = try await list(call.required("list"))
        guard let contents = try await database.listNow(list.id) else {
            throw MCPToolError("The list “\(list.title)” is gone.")
        }
        return [
            "id": .string(list.id.uuidString), "title": .string(list.title),
            "lines": .array(contents.rows.map { Self.describe($0.item, depth: $0.depth, link: contents.links[$0.id]) }),
        ]
    }

    func upNext(_ call: Call) async throws -> JSONValue {
        let limit = max(1, min(call["limit"]?.intValue ?? 10, 50))
        let home = try await database.homeNow(now: now())
        return ["upNext": .array(home.upNext.prefix(limit).map { Self.describe($0, depth: 0) })]
    }

    func search(_ call: Call) async throws -> JSONValue {
        let found = try await database.search(call.required("query"), limit: 20)
        return [
            "notes": .array(found.notes.map {
                ["id": .string($0.id.uuidString), "title": .string($0.title), "snippet": .string($0.snippet)]
            }),
            "todos": .array(found.items.map { match in
                var line = Self.describe(match.item, depth: 0)
                if case var .object(object) = line {
                    object["list"] = .string(match.listTitle)
                    line = .object(object)
                }
                return line
            }),
        ]
    }

    func createList(_ call: Call) async throws -> JSONValue {
        let title = try call.required("title")
        let id = UUID()
        try await perform(.addList(id: id, title: title), call)
        var lines: [NewItem] = []
        if case let .array(texts) = call["todos"] {
            lines = outline(texts.compactMap(\.stringValue))
        }
        if !lines.isEmpty {
            // One undo takes back every line, as stamping a template does.
            try await perform(.stamp(lines, to: Placement(list: id)), call)
        }
        let added = lines.flatMap { [$0] + $0.children }.map { JSONValue.string($0.id.uuidString) }
        return ["created": ["id": .string(id.uuidString), "title": .string(title), "todos": .array(added)]]
    }

    func renameList(_ call: Call) async throws -> JSONValue {
        let list = try await list(call.required("list"))
        let title = try call.required("title")
        try await perform(.renameList(list.id, title: title), call)
        return ["renamed": ["id": .string(list.id.uuidString), "from": .string(list.title), "to": .string(title)]]
    }

    func deleteList(_ call: Call) async throws -> JSONValue {
        let list = try await list(call.required("list"))
        try await perform(.deleteList(list.id), call)
        return ["deleted": ["id": .string(list.id.uuidString), "title": .string(list.title)]]
    }

    /// Lines as the user would type them; those after a `## ` heading go under it.
    func outline(_ texts: [String]) -> [NewItem] {
        var lines: [NewItem] = []
        for text in texts where !text.trimmingCharacters(in: .whitespaces).isEmpty {
            let item = newItem(text)
            if item.kind == .task, let last = lines.indices.last, lines[last].kind == .section {
                lines[last].children.append(item)
            } else {
                lines.append(item)
            }
        }
        return lines
    }

    /// A line as the user would type it: dates, `!high`, and `## ` for a section.
    func newItem(_ text: String) -> NewItem {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("## ") {
            return NewItem(kind: .section, text: String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces))
        }
        let capture = CaptureParser.parse(
            trimmed,
            now: now(),
            calendar: .autoupdatingCurrent,
            locale: .autoupdatingCurrent
        )
        return NewItem(
            text: capture.title.isEmpty ? trimmed : capture.title,
            due: capture.due,
            priority: capture.priority
        )
    }
}
