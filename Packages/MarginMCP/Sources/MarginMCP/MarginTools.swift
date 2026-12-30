import Foundation
import MarginKit
import MarginStore

/// Margin's tools (spec: MCP server). An AI app can do anything the user can in the panel:
/// lists, to-dos, sections, notes and folders, plus search and undo. Every change goes through
/// the command log, so ⌘Z takes it back, and carries `mcp:<app>` so its row says who did it.
public struct MarginTools: MCPToolbox {
    /// One tool and what runs it.
    struct Tool: Sendable {
        let spec: MCPTool
        let run: @Sendable (MarginTools, Call) async throws -> JSONValue
    }

    /// One `tools/call`: its arguments, and who's asking.
    struct Call: Sendable {
        let arguments: JSONValue
        let source: Item.Source

        subscript(key: String) -> JSONValue? {
            arguments[key]
        }

        func string(_ key: String) -> String? {
            arguments[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        /// A string that must be there and not blank.
        func required(_ key: String) throws -> String {
            guard let value = string(key), !value.isEmpty else { throw MCPToolError("Missing “\(key)”.") }
            return value
        }
    }

    let database: MarginDatabase
    let commands: CommandLog
    let now: @Sendable () -> Date

    public init(database: MarginDatabase, commands: CommandLog, now: @escaping @Sendable () -> Date = { Date() }) {
        self.database = database
        self.commands = commands
        self.now = now
    }

    static let all: [Tool] = readTools + listTools + todoTools + moreTodoTools + noteTools + folderTools
        + noteTodoTools + templateTools

    public var tools: [MCPTool] {
        Self.all.map(\.spec)
    }

    public func call(_ name: String, arguments: JSONValue, by client: MCPClient) async throws -> String {
        guard let tool = Self.all.first(where: { $0.spec.name == name }) else {
            throw MCPToolError("Unknown tool: \(name)")
        }
        let call = Call(arguments: arguments, source: .mcp(app: client.kind.sourceName))
        return try await tool.run(self, call).jsonText
    }

    /// Runs a change as the app. Turns the store's refusals into words the AI can act on.
    func perform(_ command: Command, _ call: Call) async throws {
        do {
            try await commands.perform(command, by: call.source)
        } catch let error as CommandError {
            throw MCPToolError(Self.explain(error))
        }
    }

    static func explain(_ error: CommandError) -> String {
        switch error {
        case let .notFound(id): "Nothing has the id \(id.uuidString) any more."
        case .tooDeep: "Lists nest at most \(Outline.maxDepth) levels deep."
        case .insideItself: "A to-do can't go inside itself or one of its own."
        case .notATask: "That's a section heading, not a to-do."
        case let .openSubtasks(_, open): "It has \(open.count) open to-dos under it; finish or skip those first."
        case .builtInList: "Today is built in: it can't be renamed or deleted."
        }
    }
}

// MARK: - Finding things

extension MarginTools {
    func lists() async throws -> [TaskList] {
        try await database.homeNow(now: now()).lists.map(\.list)
    }

    /// A list by id, exact title, or best guess at the title.
    func list(_ name: String) async throws -> TaskList {
        let all = try await lists()
        if let id = UUID(uuidString: name), let found = all.first(where: { $0.id == id }) {
            return found
        }
        if let found = all.first(where: { $0.title.caseInsensitiveCompare(name) == .orderedSame }) {
            return found
        }
        if let index = ListMatcher.bestMatch(for: name, in: all.map(\.title)) {
            return all[index]
        }
        throw MCPToolError("No list is called “\(name)”. Lists: \(all.map(\.title).joined(separator: ", ")).")
    }

    /// A to-do or section by id.
    func item(_ call: Call, key: String = "id") async throws -> Item {
        let text = try call.required(key)
        guard let id = UUID(uuidString: text), let found = try await database.itemNow(id) else {
            throw MCPToolError("Nothing has the id \(text). Use get_list or search to find it.")
        }
        return found
    }

    func task(_ call: Call) async throws -> Item {
        let found = try await item(call)
        guard found.kind == .task else { throw MCPToolError("That's a section heading, not a to-do.") }
        return found
    }

    /// Where a new or moved line goes: `list`, under `parent`, `after` a line, or `position`
    /// first or last. A parent or neighbour alone is enough to name the list.
    func placement(_ call: Call, defaultList: UUID?) async throws -> Placement {
        var parent: Item?
        var after: Item?
        if call.string("parent")?.isEmpty == false {
            parent = try await item(call, key: "parent")
        }
        if call.string("after")?.isEmpty == false {
            after = try await item(call, key: "after")
        }
        var named: UUID?
        if let name = call.string("list"), !name.isEmpty {
            named = try await list(name).id
        }
        guard let listID = named ?? parent?.listID ?? after?.listID ?? defaultList else {
            throw MCPToolError("Say which list.")
        }
        let position: Placement.Position = if let after {
            .after(after.id)
        } else {
            call.string("position") == "first" ? .first : .last
        }
        return Placement(list: listID, parent: parent?.id ?? after?.parentID, position)
    }

    /// A date in plain words ("fri", "tomorrow 3pm", "dec 24"). "none" takes it away: the outer
    /// optional is whether to change it, the inner one the date.
    func due(from text: String) throws -> DueDate?? {
        if ["", "none", "no date", "clear", "remove"].contains(text.lowercased()) {
            return .some(nil)
        }
        // The parser leaves a line that's only a date as text ("Tomorrow" is a fine to-do), so it
        // gets a stand-in title, and the date has to be everything after it.
        let parsed = CaptureParser.parse(
            "x " + text, now: now(), calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent
        )
        guard let due = parsed.due, parsed.title == "x" else {
            throw MCPToolError("Couldn't read a date from “\(text)”. Try “fri” or “dec 24 3pm”.")
        }
        return .some(due)
    }

    static func priority(_ call: Call) throws -> Priority? {
        if let urgent = call["urgent"]?.boolValue {
            return urgent ? .high : Priority.none
        }
        guard let text = call.string("priority") else { return nil }
        switch text.lowercased() {
        case "none", "": return Priority.none
        case "low": return .low
        case "medium", "med": return .medium
        case "high", "urgent": return .high
        default: throw MCPToolError("Priority is none, low, medium or high.")
        }
    }
}

// MARK: - Describing things

extension MarginTools {
    static func describe(_ item: Item, depth: Int, link: ItemLink? = nil) -> JSONValue {
        var line: [String: JSONValue] = [
            "id": .string(item.id.uuidString),
            "kind": .string(item.kind == .section ? "section" : "todo"),
            "text": .string(item.text),
        ]
        if let parent = item.parentID {
            line["parent"] = .string(parent.uuidString)
        }
        if depth > 0 {
            line["depth"] = .number(Double(depth))
        }
        if item.kind == .task {
            line["state"] = .string(item.state.rawValue)
            line["due"] = due(item.due)
            if item.priority != .none {
                line["priority"] = .string(String(describing: item.priority))
            }
            if !item.notes.isEmpty {
                line["details"] = .string(item.notes)
            }
            if let link {
                line["link"] = .string(link.url)
            }
        } else if item.isFolded {
            line["folded"] = true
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

    static func string(_ description: String) -> JSONValue {
        ["type": "string", "description": .string(description)]
    }

    static func boolean(_ description: String) -> JSONValue {
        ["type": "boolean", "description": .string(description)]
    }

    static func schema(_ properties: [String: JSONValue], required: [String] = []) -> JSONValue {
        ["type": "object", "properties": .object(properties), "required": .array(required.map(JSONValue.string))]
    }

    /// The arguments that place a line, shared by adding and moving.
    static let placementProperties: [String: JSONValue] = [
        "list": string("A list's title or id."),
        "parent": string("Nest it under this to-do or section (id)."),
        "after": string("Put it just after this line (id)."),
        "position": string("“first” or “last” (default) among its siblings."),
    ]
}
