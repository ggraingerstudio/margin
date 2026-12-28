import Foundation
import MarginKit
import MarginStore

/// A note's line made into a linked to-do (the user's ⌘↵), and folding sections.
extension MarginTools {
    static let noteTodoTools: [Tool] = [
        Tool(spec: MCPTool(
            name: "make_todo_from_note",
            description: """
            Make a to-do from a line of a note, linked to it as ⌘↵ does: the line becomes a checkbox, and \
            checking either one checks both. `line` is the line's text, or enough of it to find it. \
            Lines ending in " ^abc123" are already linked to-dos.
            """,
            inputSchema: schema([
                "note": string("The note's id or title."),
                "line": string("The line's text, or a part of it."),
                "list": string("The list to put it in. Default: Today."),
            ], required: ["note", "line"]),
            needs: .addTodos
        )) { tools, call in try await tools.makeTodoFromNote(call) },
        Tool(spec: MCPTool(
            name: "fold_section",
            description: "Fold a section, hiding its lines, or unfold it. It's only how the list looks.",
            inputSchema: schema(
                ["id": string("The section's id."), "folded": boolean("True to fold, false to unfold.")],
                required: ["id", "folded"]
            ),
            needs: .addTodos
        )) { tools, call in try await tools.foldSection(call) },
    ]

    func makeTodoFromNote(_ call: Call) async throws -> JSONValue {
        let note = try await note(call.required("note"))
        let wanted = try call.required("line")
        guard let location = Self.line(matching: wanted, in: note.body) else {
            throw MCPToolError("“\(note.title)” has no line with “\(wanted)”. Read it with get_note.")
        }
        let lineID = NoteText.newTodoID()
        guard let promoted = NoteText.promote(lineAt: location, in: note.body, id: lineID) else {
            throw MCPToolError("That line is a heading, empty, or already a to-do.")
        }
        var list = TaskList.todayID
        if let name = call.string("list"), !name.isEmpty {
            list = try await self.list(name).id
        }
        let item = NewItem(text: promoted.todo)
        try await perform(.promote(
            line: Item.NoteLine(noteID: note.id, lineID: lineID),
            item,
            to: Placement(list: list),
            body: promoted.text
        ), call)
        let listTitle = try await lists().first { $0.id == list }?.title ?? ""
        return ["added": [
            "id": .string(item.id.uuidString), "text": .string(promoted.todo),
            "list": .string(listTitle), "note": .string(note.title),
        ]]
    }

    func foldSection(_ call: Call) async throws -> JSONValue {
        let section = try await item(call)
        guard section.kind == .section else { throw MCPToolError("Only section headings fold.") }
        let folded = call["folded"]?.boolValue ?? true
        try await database.setFolded(folded, section: section.id)
        return [folded ? "folded" : "unfolded": ["id": .string(section.id.uuidString), "title": .string(section.text)]]
    }

    /// Where the line that reads `wanted` starts: the same text first, then one containing it.
    /// Ignores list markers, case and accents.
    static func line(matching wanted: String, in body: String) -> Int? {
        let string = body as NSString
        var exact: Int?
        var partial: Int?
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        string
            .enumerateSubstrings(
                in: NSRange(location: 0, length: string.length),
                options: .byLines
            ) { line, range, _, stop in
                guard let line else { return }
                let words = line.replacingOccurrences(
                    of: #"^ *(?:[-*] (?:\[[ xX]\] )?)?"#,
                    with: "",
                    options: .regularExpression
                )
                .trimmingCharacters(in: .whitespaces)
                if words.compare(wanted, options: options) == .orderedSame {
                    exact = range.location
                    stop.pointee = true
                } else if partial == nil, words.range(of: wanted, options: options) != nil {
                    partial = range.location
                }
            }
        return exact ?? partial
    }
}
