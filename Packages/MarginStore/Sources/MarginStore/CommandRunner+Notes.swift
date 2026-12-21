import Foundation
import GRDB
import MarginKit

/// Notes and their tags.
extension CommandRunner {
    mutating func addNote(_ id: UUID, title: String, body: String) throws {
        // Pinned notes keep the user's order; a new one goes last if it's ever pinned.
        let last = try Note.order(Column("sortKey").desc).fetchOne(db)
        let note = Note(
            id: id,
            title: title,
            body: body,
            sortKey: SortKey.between(last?.sortKey, nil),
            record: RecordInfo(createdAt: now)
        )
        try note.insert(db)
        changes.append(RowChange(added: id, to: Note.databaseTableName, at: now))
        try syncTags(of: note)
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
