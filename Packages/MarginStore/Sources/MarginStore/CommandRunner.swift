import Foundation
import GRDB
import MarginKit

/// Carries out one command inside a transaction and collects the rows it changed.
struct CommandRunner {
    let db: Database
    let source: Item.Source
    let now: Date
    var changes: [RowChange] = []

    init(_ db: Database, source: Item.Source, now: Date) {
        self.db = db
        self.source = source
        self.now = now
    }

    mutating func run(_ command: Command) throws {
        switch command {
        case let .add(item, placement):
            try insert([item], at: placement)
        case let .stamp(items, placement):
            try insert(items, at: placement)
        case .promote, .promoteLines:
            try runPromote(command)
        case let .editText(id, text):
            try update(item(id)) { $0.text = text }
        case let .setState(id, state):
            try setState(of: item(id), to: state)
        case let .delete(id):
            try delete(item(id))
        case let .move(id, placement):
            try move(item(id), to: placement)
        case let .indent(id):
            try indent(item(id))
        case let .outdent(id):
            try outdent(item(id))
        case .setDue, .setPriority, .setNotes, .setLink, .makeSection, .addSection, .addList, .renameList, .deleteList,
             .addNote, .editNote, .addFolder, .editFolder, .deleteFolder, .moveNote, .addTemplate, .deleteTemplate:
            try runOther(command)
        }
    }

    /// What's in a task's details.
    private mutating func setDetail(_ command: Command) throws {
        switch command {
        case let .setDue(id, due):
            try update(task(id)) { $0.due = due }
        case let .setPriority(id, priority):
            try update(task(id)) { $0.priority = priority }
        case let .setNotes(id, notes):
            try update(task(id)) { $0.notes = notes }
        case let .setLink(id, ticket):
            try setLink(of: task(id), to: ticket)
        default:
            break
        }
    }

    /// The rest of `run`, which would be too long in one piece.
    private mutating func runOther(_ command: Command) throws {
        switch command {
        case let .makeSection(id, title):
            try makeSection(item(id), title: title)
        case let .addSection(new, placement):
            try insert([new], at: placement)
            try takeInTasksBelow(new.id)
        case let .addList(id, title):
            try addList(id, title: title)
        case let .renameList(id, title):
            try update(ownList(id)) { $0.title = title }
        case let .deleteList(id):
            let now = now
            try update(ownList(id)) { $0.record.deletedAt = now }
        case let .addNote(id, title, body, folder):
            try addNote(id, title: title, body: body, folder: folder)
        case let .editNote(id, title, body):
            try editNote(id, title: title, body: body)
        case .addFolder, .editFolder, .deleteFolder, .moveNote:
            try runFolder(command)
        case .addTemplate, .deleteTemplate:
            try runTemplate(command)
        default:
            try setDetail(command)
        }
    }

    // MARK: - Commands

    private mutating func makeSection(_ item: Item, title: String) throws {
        try update(item) {
            $0.kind = .section
            $0.text = title
            $0.state = .open
            $0.completedAt = nil
            $0.due = nil
            $0.priority = .none
        }
        try takeInTasksBelow(item.id)
    }

    /// Moves the tasks between a section and the next one at its level under it. Stops at one
    /// that is nested too deep to fit.
    private mutating func takeInTasksBelow(_ id: UUID) throws {
        let section = try item(id)
        let siblings = try siblings(in: section.listID, under: section.parentID)
            .filter { $0.record.deletedAt == nil }
        guard let index = siblings.firstIndex(where: { $0.id == id }) else { return }
        for task in siblings[(index + 1)...].prefix(while: { $0.kind == .task }) {
            do {
                try move(task, to: Placement(list: section.listID, parent: id))
            } catch CommandError.tooDeep {
                return
            }
        }
    }

    mutating func insert(_ items: [NewItem], at placement: Placement, noteLine: Item.NoteLine? = nil) throws {
        let depth = try depth(ofRowsIn: placement)
        guard items.allSatisfy({ depth + Self.height($0) <= Outline.maxDepth }) else { throw CommandError.tooDeep }
        let bounds = try bounds(for: placement)
        let keys = SortKey.sequence(items.count, after: bounds.lower, before: bounds.upper)
        for (new, key) in zip(items, keys) {
            let item = Item(
                id: new.id,
                listID: placement.listID,
                parentID: placement.parentID,
                kind: new.kind,
                text: new.text,
                sortKey: key,
                state: new.state,
                due: new.due,
                priority: new.priority,
                completedAt: new.state == .done ? now : nil,
                source: source,
                noteLine: noteLine,
                record: RecordInfo(createdAt: now)
            )
            try item.insert(db)
            changes.append(RowChange(added: item.id, to: Item.databaseTableName, at: now))
            try insert(new.children, at: Placement(list: placement.listID, parent: item.id))
        }
    }

    mutating func delete(_ item: Item) throws {
        let now = now
        for row in try subtree(of: item) {
            try update(row) { $0.record.deletedAt = now }
        }
    }

    private mutating func setLink(of item: Item, to ticket: TicketLink?) throws {
        let old = try ItemLink
            .filter(Column("itemId") == item.id && Column("deletedAt") == nil)
            .fetchAll(db)
        guard old.map(\.url) != [ticket?.url.absoluteString].compactMap(\.self) else { return }
        for link in old {
            var gone = link
            gone.record.deletedAt = now
            gone.record.updatedAt = now
            try save(gone, over: link)
        }
        if let ticket {
            let link = ItemLink(itemID: item.id, ticket: ticket, record: RecordInfo(createdAt: now))
            try link.insert(db)
            changes.append(RowChange(added: link.id, to: ItemLink.databaseTableName, at: now))
        }
    }

    /// Checking a to-do made from a note checks its line there too, and the other way round.
    mutating func setState(of item: Item, to state: Item.State, checkingNoteLine: Bool = true) throws {
        guard item.kind == .task else { throw CommandError.notATask }
        guard item.state != state else { return }
        if state == .done {
            let open = try subtree(of: item).dropFirst().filter { $0.kind == .task && $0.state == .open }
            guard open.isEmpty else { throw CommandError.openSubtasks(of: item.id, open.map(\.id)) }
        }
        let now = now
        try update(item) {
            $0.state = state
            $0.completedAt = state == .done ? now : nil
        }
        // Not kept for undo: undoing the to-do checks the line to match it again.
        if checkingNoteLine, let line = item.noteLine {
            try CommandLog.recheck(note: line.noteID, db)
        }
    }

    private mutating func move(_ item: Item, to placement: Placement) throws {
        guard placement.position != .after(item.id) else { return }
        let rows = try subtree(of: item)
        if let parentID = placement.parentID, rows.contains(where: { $0.id == parentID }) {
            throw CommandError.insideItself
        }
        guard try depth(ofRowsIn: placement) + Self.height(rows) <= Outline.maxDepth else {
            throw CommandError.tooDeep
        }
        let bounds = try bounds(for: placement, moving: item.id)
        try update(item) {
            $0.listID = placement.listID
            $0.parentID = placement.parentID
            $0.sortKey = SortKey.between(bounds.lower, bounds.upper)
        }
        for child in rows.dropFirst() where child.listID != placement.listID {
            try update(child) { $0.listID = placement.listID }
        }
    }

    private mutating func indent(_ item: Item) throws {
        let siblings = try siblings(in: item.listID, under: item.parentID).filter { $0.record.deletedAt == nil }
        guard let index = siblings.firstIndex(where: { $0.id == item.id }), index > 0 else { return }
        try move(item, to: Placement(list: item.listID, parent: siblings[index - 1].id))
    }

    private mutating func outdent(_ item: Item) throws {
        guard let parentID = item.parentID else { return }
        let parent = try self.item(parentID)
        try move(item, to: Placement(list: item.listID, parent: parent.parentID, .after(parentID)))
    }

    mutating func update(_ item: Item, _ change: (inout Item) -> Void) throws {
        var new = item
        change(&new)
        guard new != item else { return }
        new.record.updatedAt = now
        try save(new, over: item)
    }

    mutating func save<Record: PersistableRecord & Identifiable>(
        _ new: Record,
        over old: Record
    ) throws where Record.ID == UUID {
        guard let change = try RowChange(from: old, to: new) else { return }
        try new.update(db)
        changes.append(change)
    }

    // MARK: - Lists

    mutating func addList(_ id: UUID, title: String) throws {
        // Deleted lists count too: they keep their place for undo.
        let last = try TaskList.order(Column("sortKey").desc).fetchOne(db)
        let list = TaskList(
            id: id,
            title: title,
            sortKey: SortKey.between(last?.sortKey, nil),
            record: RecordInfo(createdAt: now)
        )
        try list.insert(db)
        changes.append(RowChange(added: id, to: TaskList.databaseTableName, at: now))
    }

    private mutating func update(_ list: TaskList, _ change: (inout TaskList) -> Void) throws {
        var new = list
        change(&new)
        guard new != list else { return }
        new.record.updatedAt = now
        try save(new, over: list)
    }

    /// A list the user made, so not Today.
    private func ownList(_ id: UUID) throws -> TaskList {
        guard id != TaskList.todayID else { throw CommandError.builtInList }
        guard let list = try TaskList.fetchOne(db, id: id), list.record.deletedAt == nil else {
            throw CommandError.notFound(id)
        }
        return list
    }

    // MARK: - Reading the outline

    private func item(_ id: UUID) throws -> Item {
        guard let item = try Item.fetchOne(db, id: id), item.record.deletedAt == nil else {
            throw CommandError.notFound(id)
        }
        return item
    }

    private func task(_ id: UUID) throws -> Item {
        let item = try item(id)
        guard item.kind == .task else { throw CommandError.notATask }
        return item
    }

    /// The item, then everything nested under it that isn't deleted.
    private func subtree(of item: Item) throws -> [Item] {
        var rows = [item]
        var next = 0
        while next < rows.count {
            rows += try Item
                .filter(Column("parentId") == rows[next].id && Column("deletedAt") == nil)
                .fetchAll(db)
            next += 1
        }
        return rows
    }

    /// Rows under one parent, in order. Includes deleted ones, whose place is kept for undo.
    private func siblings(in listID: UUID, under parentID: UUID?) throws -> [Item] {
        try Item
            .filter(Column("listId") == listID && Column("parentId") == parentID)
            .order(Column("sortKey"), Column("id"))
            .fetchAll(db)
    }

    /// The sort keys on either side of `placement`.
    private func bounds(
        for placement: Placement,
        moving moved: UUID? = nil
    ) throws -> (lower: String?, upper: String?) {
        let siblings = try siblings(in: placement.listID, under: placement.parentID).filter { $0.id != moved }
        switch placement.position {
        case .first:
            return (nil, siblings.first?.sortKey)
        case .last:
            return (siblings.last?.sortKey, nil)
        case let .after(id):
            guard let row = siblings.first(where: { $0.id == id && $0.record.deletedAt == nil }) else {
                throw CommandError.notFound(id)
            }
            // The next different key: two rows can share one after an undo.
            return (row.sortKey, siblings.first { $0.sortKey > row.sortKey }?.sortKey)
        }
    }

    /// How deep rows at `placement` sit; 0 is the top level. Checks that the spot exists.
    private func depth(ofRowsIn placement: Placement) throws -> Int {
        guard let list = try TaskList.fetchOne(db, id: placement.listID), list.record.deletedAt == nil else {
            throw CommandError.notFound(placement.listID)
        }
        var depth = 0
        var parentID = placement.parentID
        while let id = parentID {
            let parent = try item(id)
            guard parent.listID == placement.listID else { throw CommandError.notFound(id) }
            depth += 1
            parentID = parent.parentID
        }
        return depth
    }

    /// Levels in a new line and its children: 1 for a line alone.
    private static func height(_ item: NewItem) -> Int {
        1 + (item.children.map(height).max() ?? 0)
    }

    private static func height(_ rows: [Item]) -> Int {
        1 + (Outline.rows(rows).map(\.depth).max() ?? 0)
    }
}
