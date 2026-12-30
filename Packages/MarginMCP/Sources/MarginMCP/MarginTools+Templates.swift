import Foundation
import MarginKit
import MarginStore

/// Templates (GGS-124): outlines stamped into a list, as `/command` does in the panel.
extension MarginTools {
    static let templateTools: [Tool] = [
        Tool(spec: MCPTool(
            name: "list_templates",
            description: "Every template, with its /command, name, id and outline as text.",
            inputSchema: schema([:]),
            needs: .read
        )) { tools, _ in try await tools.listTemplates() },
        Tool(spec: MCPTool(
            name: "stamp_template",
            description: """
            Add a template's lines to the end of a list, with relative dates (+2d, +1w, tomorrow) \
            worked out from today.
            """,
            inputSchema: schema(
                ["template": string("Its /command, name or id."), "list": string("The list's title or id.")],
                required: ["template", "list"]
            ),
            needs: .addTodos
        )) { tools, call in try await tools.stampTemplate(call) },
        Tool(spec: MCPTool(
            name: "save_template",
            description: """
            Save an outline as a template. `outline` is one line per row, two spaces per level, \
            "## " for a section, and may end a line in +2d, +1w, today or tomorrow. Or give `list` \
            to save that list's lines.
            """,
            inputSchema: schema([
                "name": string("What it's called; its /command comes from this."),
                "outline": string("The lines, as text."),
                "list": string("A list's title or id to copy instead."),
            ], required: ["name"]),
            needs: .addTodos
        )) { tools, call in try await tools.saveTemplate(call) },
        Tool(spec: MCPTool(
            name: "delete_template",
            description: "Delete a template. Lists stamped from it keep their lines. The user can undo it.",
            inputSchema: schema(["template": string("Its /command, name or id.")], required: ["template"]),
            needs: .completeOrDelete
        )) { tools, call in try await tools.deleteTemplate(call) },
    ]

    func listTemplates() async throws -> JSONValue {
        try await ["templates": .array(database.templatesNow().map(describe))]
    }

    func stampTemplate(_ call: Call) async throws -> JSONValue {
        let template = try await template(call.required("template"))
        let list = try await list(call.required("list"))
        let items = NewItem.stamped(template.body, now: now())
        try await perform(.stamp(items, to: Placement(list: list.id)), call)
        return ["added": .number(Double(TemplateText.count(template.body))), "list": .string(list.title)]
    }

    func saveTemplate(_ call: Call) async throws -> JSONValue {
        let name = try call.required("name")
        let body: [Template.Line]
        if let listName = call.string("list"), !listName.isEmpty {
            let list = try await list(listName)
            let rows = try await database.listNow(list.id)?.rows ?? []
            body = TemplateText.lines(from: rows, now: now(), calendar: .autoupdatingCurrent)
        } else {
            body = TemplateText.lines(from: call.string("outline") ?? "")
        }
        guard !body.isEmpty else { throw MCPToolError("Give an `outline` or a `list` with lines in it.") }
        let id = UUID()
        try await perform(.addTemplate(id: id, name: name, command: TemplateText.command(for: name), body: body), call)
        guard let saved = try await database.templatesNow().first(where: { $0.id == id }) else {
            throw MCPToolError("The template didn't save.")
        }
        return describe(saved)
    }

    func deleteTemplate(_ call: Call) async throws -> JSONValue {
        let template = try await template(call.required("template"))
        try await perform(.deleteTemplate(template.id), call)
        return ["deleted": .string(template.name)]
    }

    private func template(_ name: String) async throws -> Template {
        let all = try await database.templatesNow()
        let wanted = name.lowercased()
        if let found = all.first(where: {
            $0.id.uuidString.lowercased() == wanted || $0.command.lowercased() == wanted
                || $0.command.dropFirst().lowercased() == wanted || $0.name.lowercased() == wanted
        }) {
            return found
        }
        throw MCPToolError("No template is called “\(name)”. Templates: \(all.map(\.command).joined(separator: ", ")).")
    }

    private func describe(_ template: Template) -> JSONValue {
        [
            "id": .string(template.id.uuidString), "name": .string(template.name),
            "command": .string(template.command), "outline": .string(TemplateText.text(of: template.body)),
        ]
    }
}
