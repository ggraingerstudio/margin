import Foundation
import MarginKit

/// One change to the user's data. Everything that edits lists goes through `CommandLog`, so ⌘Z
/// and a toast's Undo take the same path.
public enum Command: Hashable, Sendable {
    case add(NewItem, to: Placement)
    case editText(item: UUID, text: String)
    /// Check, skip or reopen a task. Its children are left alone, and it can't be checked while
    /// any of them are open.
    case setState(item: UUID, Item.State)
    /// Sets a task's due date, or removes it with nil.
    case setDue(item: UUID, DueDate?)
    case setPriority(item: UUID, Priority)
    /// The plain text in a task's details.
    case setNotes(item: UUID, String)
    /// Points a task to a ticket, in place of the one it had. Nil takes it away.
    case setLink(item: UUID, TicketLink?)
    /// Deletes the item and everything nested under it.
    case delete(item: UUID)
    /// Moves the item and everything nested under it.
    case move(item: UUID, to: Placement)
    /// Tab: becomes the last child of the row above it at the same level.
    case indent(item: UUID)
    /// Shift-Tab: moves out to just below its parent.
    case outdent(item: UUID)
    /// Turns a task into a section heading. The tasks below it, up to the next section, go
    /// under it.
    case makeSection(item: UUID, title: String)
    /// Adds a section heading, which takes in the tasks below it the same way.
    case addSection(NewItem, to: Placement)
    /// Adds a template's lines, with their dates already worked out.
    case stamp([NewItem], to: Placement)
    /// Makes a to-do from a line in a note, linked to that line. `body` is the note's text
    /// with the line marked as a to-do, saved with it so one undo takes back both.
    case promote(line: Item.NoteLine, NewItem, to: Placement, body: String? = nil)
    /// Makes to-dos from several lines of a note at once, in order, with one undo for all.
    /// With `newList`, first adds a list of that title with `placement`'s list id.
    case promoteLines(note: UUID, [NotePromotion], to: Placement, body: String, newList: String? = nil)
    /// Adds an empty list after the others. The caller picks the id, to open it right away.
    case addList(id: UUID, title: String)
    case renameList(UUID, title: String)
    /// Deletes a list. Its lines go with it, and come back with it on undo.
    case deleteList(UUID)
    /// Adds a note. The caller picks the id, so the editor can keep going while it saves.
    case addNote(id: UUID, title: String, body: String, folder: UUID? = nil)
    /// Saves a note's title and text. Its tags follow the `#tags` in the text.
    case editNote(UUID, title: String, body: String)
    /// Adds a folder for notes after the others (N12). The caller picks the id.
    case addFolder(id: UUID, title: String)
    /// Renames a folder, and turns dated titles for its new notes on or off.
    case editFolder(UUID, title: String, datesNotes: Bool)
    /// Deletes a folder. Its notes stay, out of any folder, and go back in on undo.
    case deleteFolder(UUID)
    /// Puts a note in a folder, or takes it out of its folder with nil.
    case moveNote(UUID, toFolder: UUID?)
    /// Saves an outline as a template (GGS-124). The caller picks the id. If another template
    /// has `command`, a number goes on the end.
    case addTemplate(id: UUID, name: String, command: String, body: [Template.Line])
    /// Deletes a template. Lists stamped from it keep their lines.
    case deleteTemplate(UUID)
}

public extension NewItem {
    /// Lines read from text, nested. Any deeper than `levels` move out to the last level.
    static func outline(_ lines: [OutlineText.Line], levels: Int = Outline.maxDepth) -> [NewItem] {
        var rest = lines[...]
        return items(from: &rest, depth: 0, levels: max(1, levels))
    }

    private static func items(from lines: inout ArraySlice<OutlineText.Line>, depth: Int, levels: Int) -> [NewItem] {
        var items: [NewItem] = []
        while let line = lines.first, min(line.depth, levels - 1) >= depth {
            lines.removeFirst()
            var item = NewItem(kind: line.kind, text: line.text, state: line.state)
            item.children = self.items(from: &lines, depth: depth + 1, levels: levels)
            items.append(item)
        }
        return items
    }
}

/// A line to add. The caller can pick the id, to focus or animate the row it becomes.
public struct NewItem: Hashable, Sendable {
    public var id: UUID
    public var kind: Item.Kind
    public var text: String
    public var state: Item.State
    public var due: DueDate?
    public var priority: Priority
    public var children: [NewItem]

    public init(
        id: UUID = UUID(),
        kind: Item.Kind = .task,
        text: String,
        state: Item.State = .open,
        due: DueDate? = nil,
        priority: Priority = .none,
        children: [NewItem] = []
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.state = state
        self.due = due
        self.priority = priority
        self.children = children
    }
}

/// A line of a note made into a to-do by `Command.promoteLines`.
public struct NotePromotion: Hashable, Sendable {
    public var lineID: String
    public var item: NewItem

    public init(lineID: String, item: NewItem) {
        self.lineID = lineID
        self.item = item
    }
}

/// A spot in a list's outline.
public struct Placement: Hashable, Sendable {
    public enum Position: Hashable, Sendable {
        case first
        case last
        case after(UUID)
    }

    public var listID: UUID
    public var parentID: UUID?
    public var position: Position

    public init(list listID: UUID = TaskList.todayID, parent parentID: UUID? = nil, _ position: Position = .last) {
        self.listID = listID
        self.parentID = parentID
        self.position = position
    }

    /// A gap found in the rows on screen.
    public init(list listID: UUID, _ spot: OutlineSpot) {
        self.init(list: listID, parent: spot.parentID, spot.previousID.map(Position.after) ?? .first)
    }
}

public enum CommandError: Error, Equatable {
    /// The list, item or note doesn't exist, or was deleted.
    case notFound(UUID)
    /// Lists nest at most `Outline.maxDepth` levels.
    case tooDeep
    /// An item can't be moved inside itself.
    case insideItself
    /// Only tasks can be checked or skipped, or have details, not section headings.
    case notATask
    /// A task can't be finished before the ones under it. Has the ones still open.
    case openSubtasks(of: UUID, [UUID])
    /// Today is built in: it can't be renamed or deleted.
    case builtInList
}
