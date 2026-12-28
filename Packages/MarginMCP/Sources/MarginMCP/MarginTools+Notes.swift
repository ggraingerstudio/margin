import Foundation
import MarginKit
import MarginStore

/// Notes and their folders.
extension MarginTools {
    static let noteTools: [Tool] = [
        Tool(spec: MCPTool(
            name: "list_notes",
            description: "Every note: pinned ones, each folder's, and the rest, with ids, tags and open to-dos.",
            inputSchema: schema([:]),
            needs: .read
        )) { tools, _ in try await tools.listNotes() },
        Tool(spec: MCPTool(
            name: "get_note",
            description: "One note, whole: its title and Markdown text.",
            inputSchema: schema(["note": string("The note's id or title.")], required: ["note"]),
            needs: .read
        )) { tools, call in try await tools.getNote(call) },
        Tool(spec: MCPTool(
            name: "add_note",
            description: """
            Add a note. The body is Markdown: "- [ ] " lines are checkboxes, "## " headings, "#tag" tags. \
            `folder` puts it in a folder.
            """,
            inputSchema: schema([
                "title": string("The note's title."), "body": string("The note's text. Optional."),
                "folder": string("A folder's title or id. Optional."),
            ], required: ["title"]),
            needs: .addTodos
        )) { tools, call in try await tools.addNote(call) },
        Tool(spec: MCPTool(
            name: "edit_note",
            description: """
            Change a note: a new title, a whole new body, or `append` to add text at the end. \
            Read it first with get_note so nothing the user wrote is lost.
            """,
            inputSchema: schema([
                "note": string("The note's id or title."), "title": string("New title."),
                "body": string("The whole new text."), "append": string("Text to add at the end."),
            ], required: ["note"]),
            needs: .addTodos
        )) { tools, call in try await tools.editNote(call) },
    ]

    static let folderTools: [Tool] = [
        Tool(spec: MCPTool(
            name: "move_note",
            description: "Put a note in a folder, or out of any folder with folder \"\".",
            inputSchema: schema(
                ["note": string("The note's id or title."), "folder": string("A folder's title or id, or \"\".")],
                required: ["note", "folder"]
            ),
            needs: .addTodos
        )) { tools, call in try await tools.moveNote(call) },
        Tool(spec: MCPTool(
            name: "create_folder",
            description: "Make a folder for notes. With `dated`, its new notes are titled with the day.",
            inputSchema: schema(
                ["title": string("The folder's name."), "dated": boolean("Title new notes with the day.")],
                required: ["title"]
            ),
            needs: .addTodos
        )) { tools, call in try await tools.createFolder(call) },
        Tool(spec: MCPTool(
            name: "update_folder",
            description: "Rename a folder, or turn dated titles for its new notes on or off.",
            inputSchema: schema([
                "folder": string("The folder's title or id."), "title": string("New name."),
                "dated": boolean("Dated titles."),
            ], required: ["folder"]),
            needs: .addTodos
        )) { tools, call in try await tools.updateFolder(call) },
        Tool(spec: MCPTool(
            name: "delete_folder",
            description: "Delete a folder. Its notes stay, out of any folder. The user can undo it.",
            inputSchema: schema(["folder": string("The folder's title or id.")], required: ["folder"]),
            needs: .completeOrDelete
        )) { tools, call in try await tools.deleteFolder(call) },
    ]

    func listNotes() async throws -> JSONValue {
        let index = try await database.notesIndexNow()
        return [
            "pinned": .array(index.pinned.map(Self.describe)),
            "folders": .array(index.folders.map { folder in
                [
                    "id": .string(folder.folder.id.uuidString), "title": .string(folder.folder.title),
                    "dated": .bool(folder.folder.datesNotes), "notes": .array(folder.notes.map(Self.describe)),
                ]
            }),
            "notes": .array(index.recent.map(Self.describe)),
        ]
    }

    func getNote(_ call: Call) async throws -> JSONValue {
        let note = try await note(call.required("note"))
        return [
            "id": .string(note.id.uuidString), "title": .string(note.title), "body": .string(note.body),
            "folder": note.folderID.map { .string($0.uuidString) } ?? .null,
        ]
    }

    func addNote(_ call: Call) async throws -> JSONValue {
        let title = try call.required("title")
        var folder: NoteFolder?
        if let name = call.string("folder"), !name.isEmpty {
            folder = try await self.folder(name)
        }
        let id = UUID()
        try await perform(
            .addNote(id: id, title: title, body: call["body"]?.stringValue ?? "", folder: folder?.id),
            call
        )
        return ["added": [
            "id": .string(id.uuidString),
            "title": .string(title),
            "folder": .string(folder?.title ?? ""),
        ]]
    }

    func editNote(_ call: Call) async throws -> JSONValue {
        let note = try await note(call.required("note"))
        let title = call.string("title").flatMap { $0.isEmpty ? nil : $0 } ?? note.title
        var body = call["body"]?.stringValue ?? note.body
        if let extra = call["append"]?.stringValue, !extra.isEmpty {
            body = body.isEmpty ? extra : body.trimmingCharacters(in: .newlines) + "\n" + extra
        }
        try await perform(.editNote(note.id, title: title, body: body), call)
        return ["edited": ["id": .string(note.id.uuidString), "title": .string(title)]]
    }

    func moveNote(_ call: Call) async throws -> JSONValue {
        let note = try await note(call.required("note"))
        let name = call.string("folder") ?? ""
        let folder = name.isEmpty ? nil : try await folder(name)
        try await perform(.moveNote(note.id, toFolder: folder?.id), call)
        return ["moved": ["id": .string(note.id.uuidString), "folder": .string(folder?.title ?? "")]]
    }

    func createFolder(_ call: Call) async throws -> JSONValue {
        let title = try call.required("title")
        let id = UUID()
        try await perform(.addFolder(id: id, title: title), call)
        if call["dated"]?.boolValue == true {
            try await perform(.editFolder(id, title: title, datesNotes: true), call)
        }
        return ["created": ["id": .string(id.uuidString), "title": .string(title)]]
    }

    func updateFolder(_ call: Call) async throws -> JSONValue {
        let folder = try await folder(call.required("folder"))
        let title = call.string("title").flatMap { $0.isEmpty ? nil : $0 } ?? folder.title
        let dated = call["dated"]?.boolValue ?? folder.datesNotes
        try await perform(.editFolder(folder.id, title: title, datesNotes: dated), call)
        return ["updated": ["id": .string(folder.id.uuidString), "title": .string(title), "dated": .bool(dated)]]
    }

    func deleteFolder(_ call: Call) async throws -> JSONValue {
        let folder = try await folder(call.required("folder"))
        try await perform(.deleteFolder(folder.id), call)
        return ["deleted": ["id": .string(folder.id.uuidString), "title": .string(folder.title)]]
    }

    // MARK: Finding

    /// A note by id, exact title, or a title that starts with `name`.
    func note(_ name: String) async throws -> Note {
        if let id = UUID(uuidString: name), let note = try await database.noteNow(id) {
            return note
        }
        let index = try await database.notesIndexNow()
        let all = index.pinned + index.folders.flatMap(\.notes) + index.recent
        let match = all.first { $0.title.caseInsensitiveCompare(name) == .orderedSame }
            ?? all.first { $0.title.lowercased().hasPrefix(name.lowercased()) }
        guard let match, let note = try await database.noteNow(match.id) else {
            throw MCPToolError("No note is called “\(name)”. Use list_notes or search to find it.")
        }
        return note
    }

    func folder(_ name: String) async throws -> NoteFolder {
        let folders = try await database.notesIndexNow().folders.map(\.folder)
        if let folder = folders.first(where: { $0.id.uuidString == name.uppercased() })
            ?? folders.first(where: { $0.title.caseInsensitiveCompare(name) == .orderedSame })
        {
            return folder
        }
        throw MCPToolError("No folder is called “\(name)”. Folders: \(folders.map(\.title).joined(separator: ", ")).")
    }

    static func describe(_ note: NoteSummary) -> JSONValue {
        var line: [String: JSONValue] = [
            "id": .string(note.id.uuidString), "title": .string(note.title),
            "updated": .string(ISO8601DateFormatter().string(from: note.updatedAt)),
        ]
        if !note.tags.isEmpty {
            line["tags"] = .array(note.tags.map(JSONValue.string))
        }
        if note.openTodos > 0 {
            line["openTodos"] = .number(Double(note.openTodos))
        }
        return .object(line)
    }
}
