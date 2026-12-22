import Foundation
import GRDB
import MarginKit

/// Folders for notes (spec N12).
extension CommandRunner {
    mutating func runFolder(_ command: Command) throws {
        switch command {
        case let .addFolder(id, title):
            // Deleted folders count too: they keep their place for undo.
            let last = try NoteFolder.order(Column("sortKey").desc).fetchOne(db)
            let folder = NoteFolder(
                id: id,
                title: title,
                sortKey: SortKey.between(last?.sortKey, nil),
                record: RecordInfo(createdAt: now)
            )
            try folder.insert(db)
            changes.append(RowChange(added: id, to: NoteFolder.databaseTableName, at: now))
        case let .editFolder(id, title, datesNotes):
            try update(folder(id)) {
                $0.title = title
                $0.datesNotes = datesNotes
            }
        case let .deleteFolder(id):
            let folder = try folder(id)
            let notes = try Note.filter(Column("folderId") == id && Column("deletedAt") == nil).fetchAll(db)
            for note in notes {
                try moveNote(note.id, to: nil)
            }
            let now = now
            try update(folder) { $0.record.deletedAt = now }
        case let .moveNote(id, folder):
            try moveNote(id, to: folder)
        default:
            break
        }
    }

    /// A folder that exists and isn't deleted.
    func folder(_ id: UUID) throws -> NoteFolder {
        guard let folder = try NoteFolder.fetchOne(db, id: id), folder.record.deletedAt == nil else {
            throw CommandError.notFound(id)
        }
        return folder
    }

    private mutating func moveNote(_ id: UUID, to folderID: UUID?) throws {
        guard let old = try Note.fetchOne(db, id: id), old.record.deletedAt == nil else {
            throw CommandError.notFound(id)
        }
        if let folderID {
            _ = try folder(folderID)
        }
        var new = old
        new.folderID = folderID
        guard new != old else { return }
        // Not an edit to what it says, so it keeps its place among recent notes.
        try save(new, over: old)
    }

    private mutating func update(_ folder: NoteFolder, _ change: (inout NoteFolder) -> Void) throws {
        var new = folder
        change(&new)
        guard new != folder else { return }
        new.record.updatedAt = now
        try save(new, over: folder)
    }
}
