import Foundation
import MarginKit

/// One change to the user's data. Everything that edits lists goes through `CommandLog`, so ⌘Z
/// and a toast's Undo take the same path.
public enum Command: Hashable, Sendable {
    case add(NewItem, to: Placement)
    case editText(item: UUID, text: String)
    /// Check, skip or reopen a task. Its children are left alone.
    case setState(item: UUID, Item.State)
    /// Deletes the item and everything nested under it.
    case delete(item: UUID)
    /// Moves the item and everything nested under it.
    case move(item: UUID, to: Placement)
    /// Tab: becomes the last child of the row above it at the same level.
    case indent(item: UUID)
    /// Shift-Tab: moves out to just below its parent.
    case outdent(item: UUID)
    /// Adds a template's lines, with their dates already worked out.
    case stamp([NewItem], to: Placement)
    /// Makes a to-do from a line in a note, linked to that line.
    case promote(line: Item.NoteLine, NewItem, to: Placement)
    /// Adds an empty list after the others. The caller picks the id, to open it right away.
    case addList(id: UUID, title: String)
    case renameList(UUID, title: String)
    /// Deletes a list. Its lines go with it, and come back with it on undo.
    case deleteList(UUID)
}

/// A line to add. The caller can pick the id, to focus or animate the row it becomes.
public struct NewItem: Hashable, Sendable {
    public var id: UUID
    public var kind: Item.Kind
    public var text: String
    public var due: DueDate?
    public var priority: Priority
    public var children: [NewItem]

    public init(
        id: UUID = UUID(),
        kind: Item.Kind = .task,
        text: String,
        due: DueDate? = nil,
        priority: Priority = .none,
        children: [NewItem] = []
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.due = due
        self.priority = priority
        self.children = children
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
}

public enum CommandError: Error, Equatable {
    /// The list, item or note doesn't exist, or was deleted.
    case notFound(UUID)
    /// Lists nest at most `Outline.maxDepth` levels.
    case tooDeep
    /// An item can't be moved inside itself.
    case insideItself
    /// Only tasks can be checked or skipped, not section headings.
    case notATask
    /// Today is built in: it can't be renamed or deleted.
    case builtInList
}
