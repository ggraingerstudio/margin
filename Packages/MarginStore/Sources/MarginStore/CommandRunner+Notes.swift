import Foundation
import GRDB
import MarginKit

/// Notes and their tags.
extension CommandRunner {
    mutating func addNote(_ id: UUID, title: String, body: String, folder: UUID? = nil) throws {
        // Pinned notes keep the user's order; a new one goes last if it's ever pinned.
        let last = try Note.order(Column("sortKey").desc).fetchOne(db)
        let note = try Note(
            id: id,
            title: title,
            body: body,
            sortKey: SortKey.between(last?.sortKey, nil),
            folderID: folder.map { try self.folder($0).id },
            record: RecordInfo(createdAt: now)
        )
        try note.insert(db)
        changes.append(RowChange(added: id, to: Note.databaseTableName, at: now))
        try syncTags(of: note)
    }

    /// Makes a to-do from a note's line, saving the line marked as one first.
    mutating func promote(
        _ line: Item.NoteLine,
        as item: NewItem,
        at placement: Placement,
        body: String?
    ) throws {
        guard let note = try Note.fetchOne(db, id: line.noteID), note.record.deletedAt == nil else {
            throw CommandError.notFound(line.noteID)
        }
        if let body {
            try editNote(note.id, title: note.title, body: body)
        }
        try insert([item], at: placement, noteLine: line)
    }

    /// Note lines made into to-dos: one, or several at once.
    mutating func runPromote(_ command: Command) throws {
        switch command {
        case let .promote(line, item, placement, body):
            try promote(line, as: item, at: placement, body: body)
        case let .promoteLines(note, lines, placement, body, newList):
            try promote(lines, of: note, at: placement, body: body, newList: newList)
        default:
            break
        }
    }

    mutating func promote(
        _ lines: [NotePromotion],
        of noteID: UUID,
        at placement: Placement,
        body: String,
        newList: String?
    ) throws {
        guard let note = try Note.fetchOne(db, id: noteID), note.record.deletedAt == nil else {
            throw CommandError.notFound(noteID)
        }
        if let newList {
            try addList(placement.listID, title: newList)
        }
        try editNote(note.id, title: note.title, body: body)
        for line in lines {
            try insert([line.item], at: placement, noteLine: Item.NoteLine(noteID: noteID, lineID: line.lineID))
        }
    }

    mutating func editNote(_ id: UUID, title: String, body: String) throws {
        guard let old = try Note.fetchOne(db, id: id), old.record.deletedAt == nil else {
            throw CommandError.notFound(id)
        }
        var new = old
        new.title = title
        new.body = body
        guard new != old else { return }
        new.record.updatedAt = now
        try save(new, over: old)
        try syncTags(of: new)
        try syncTodos(from: old.body, to: new.body, in: id)
    }

    /// A to-do line checked or unchecked in the note does the same to its to-do. One that
    /// can't be checked yet, with open subtasks, is left as it is. A line taken out of the
    /// note deletes its to-do, and putting the line back (undo in the text) restores it.
    private mutating func syncTodos(from oldBody: String, to newBody: String, in noteID: UUID) throws {
        let before = Dictionary(NoteText.todoLines(in: oldBody).map { ($0.id, $0.isChecked) }) { first, _ in first }
        let after = Set(NoteText.todoLines(in: newBody).map(\.id))
        for id in before.keys where !after.contains(id) {
            for item in try Item.fetchAll(db, sql: """
            SELECT * FROM item WHERE noteId = ? AND noteLineId = ? AND deletedAt IS NULL AND kind = 'task'
            """, arguments: [noteID, id]) {
                try delete(item)
            }
        }
        for id in after where before[id] == nil {
            try restoreTodo(lineID: id, in: noteID)
        }
        for line in NoteText.todoLines(in: newBody) where before[line.id].map({ $0 != line.isChecked }) ?? false {
            let tied = try Item.fetchAll(db, sql: """
            SELECT * FROM item WHERE noteId = ? AND noteLineId = ? AND deletedAt IS NULL AND kind = 'task'
            """, arguments: [noteID, line.id])
            for item in tied {
                do {
                    try setState(of: item, to: line.isChecked ? .done : .open, checkingNoteLine: false)
                } catch CommandError.openSubtasks {
                    continue
                }
            }
        }
    }

    /// Brings back the to-do last deleted with its line, and the subtasks deleted with it.
    private mutating func restoreTodo(lineID: String, in noteID: UUID) throws {
        guard let item = try Item.fetchOne(db, sql: """
        SELECT * FROM item WHERE noteId = ? AND noteLineId = ? AND deletedAt IS NOT NULL AND kind = 'task'
        ORDER BY deletedAt DESC LIMIT 1
        """, arguments: [noteID, lineID]), let deletedAt = item.record.deletedAt,
        try TaskList.fetchOne(db, id: item.listID)?.record.deletedAt == nil
        else { return }
        var rows = [item]
        var index = 0
        while index < rows.count {
            rows += try Item.filter(Column("parentId") == rows[index].id && Column("deletedAt") == deletedAt)
                .fetchAll(db)
            index += 1
        }
        for row in rows {
            try update(row) { $0.record.deletedAt = nil }
        }
    }

    /// Links the note to the tags in its text, and unlinks the ones taken out. Tags are made
    /// the first time they're used and kept after, so a tag keeps its spelling.
    private mutating func syncTags(of note: Note) throws {
        let wanted = NoteText.tags(in: note.body)
        let linked = try NoteTagRecord.fetchAll(db, sql: """
        SELECT noteTag.*, tag.name FROM noteTag JOIN tag ON tag.id = noteTag.tagId
        WHERE noteTag.noteId = ? AND noteTag.deletedAt IS NULL
        """, arguments: [note.id])
        let wantedKeys = Set(wanted.map { $0.lowercased() })
        for link in linked where !wantedKeys.contains(link.name.lowercased()) {
            var gone = link
            gone.record.deletedAt = now
            gone.record.updatedAt = now
            try save(gone, over: link)
        }
        let linkedKeys = Set(linked.map { $0.name.lowercased() })
        for name in wanted where !linkedKeys.contains(name.lowercased()) {
            let tag = try tag(named: name)
            let link = NoteTagRecord(noteID: note.id, tagID: tag.id, name: tag.name, record: RecordInfo(createdAt: now))
            try link.insert(db)
            changes.append(RowChange(added: link.id, to: NoteTagRecord.databaseTableName, at: now))
        }
    }

    private mutating func tag(named name: String) throws -> Tag {
        if let tag = try Tag.filter(sql: "name = ? AND deletedAt IS NULL", arguments: [name]).fetchOne(db) {
            return tag
        }
        let tag = Tag(name: name, record: RecordInfo(createdAt: now))
        try tag.insert(db)
        changes.append(RowChange(added: tag.id, to: Tag.databaseTableName, at: now))
        return tag
    }
}

/// A note's link to one of its tags.
struct NoteTagRecord: Identifiable, Hashable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "noteTag"

    var id = UUID()
    var noteID: UUID
    var tagID: UUID
    /// The tag's name, when read joined to it. Not stored here.
    var name: String
    var record: RecordInfo

    init(noteID: UUID, tagID: UUID, name: String, record: RecordInfo) {
        self.noteID = noteID
        self.tagID = tagID
        self.name = name
        self.record = record
    }

    init(row: Row) throws {
        id = try row.decode(forColumn: "id")
        noteID = try row.decode(forColumn: "noteId")
        tagID = try row.decode(forColumn: "tagId")
        name = row["name"] ?? ""
        record = try RecordInfo(row: row)
    }

    func encode(to container: inout PersistenceContainer) throws {
        container["id"] = id
        container["noteId"] = noteID
        container["tagId"] = tagID
        record.encode(to: &container)
    }
}

extension CommandLog {
    /// Undo writes back a note's whole text, which can undo a check made on one of its
    /// to-do lines since. A to-do's own state wins: each line is checked to match it again.
    static func recheckTodoLines(in changes: [RowChange], _ db: Database) throws {
        var noteIDs = Set(changes.filter { $0.table == Note.databaseTableName }.map(\.id))
        for change in changes where change.table == Item.databaseTableName {
            if let noteID = try UUID.fetchOne(db, sql: "SELECT noteId FROM item WHERE id = ?", arguments: [change.id]) {
                noteIDs.insert(noteID)
            }
        }
        for id in noteIDs {
            try recheck(note: id, db)
        }
    }

    /// Checks each of the note's to-do lines to match its to-do.
    static func recheck(note id: UUID, _ db: Database) throws {
        guard let note = try Note.fetchOne(db, id: id) else { return }
        var body = note.body
        let items = try Item.fetchAll(db, sql: """
        SELECT * FROM item WHERE noteId = ? AND deletedAt IS NULL AND kind = 'task'
        """, arguments: [id])
        for item in items {
            guard let line = item.noteLine else { continue }
            body = NoteText.setChecked(item.state != .open, lineID: line.lineID, in: body) ?? body
        }
        if body != note.body {
            try db.execute(sql: "UPDATE note SET body = ? WHERE id = ?", arguments: [body, id])
        }
    }
}
