import Foundation
import GRDB
import MarginKit

/// One-off reads, for callers that answer a question and are done (the MCP server) rather
/// than follow changes like the screens do.
public extension MarginDatabase {
    /// What Home would show right now.
    func homeNow(calendar: Calendar = .autoupdatingCurrent, now: Date = Date()) async throws -> HomeContents {
        try await writer.read { try Self.fetchHome($0, now: now, calendar: calendar) }
    }

    /// One list and its lines, or nil when there's no such list.
    func listNow(_ id: UUID) async throws -> ListContents? {
        try await writer.read { try Self.fetchContents($0, ofList: id) }
    }

    /// One note, whole, or nil when it's deleted or never was.
    func noteNow(_ id: UUID) async throws -> Note? {
        try await writer.read { db in
            try Note.fetchOne(db, id: id).flatMap { $0.record.deletedAt == nil ? $0 : nil }
        }
    }

    /// Pinned notes, folders and the rest, as the Notes page shows them.
    func notesIndexNow() async throws -> NotesIndex {
        try await writer.read { try Self.fetchNotesIndex($0) }
    }

    /// One item, or nil when it's deleted or never was.
    func itemNow(_ id: UUID) async throws -> Item? {
        try await writer.read { db in
            try Item.fetchOne(db, id: id).flatMap { $0.record.deletedAt == nil ? $0 : nil }
        }
    }
}
