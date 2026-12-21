import Foundation
import GRDB
import MarginKit

public extension MarginDatabase {
    /// Makes `id` the tracked list, whose tasks are the notch dots. There's always exactly one;
    /// it's Today until the user picks another.
    ///
    /// Like folding, it's how things are shown and not a change to a list, so ⌘Z leaves it alone.
    func track(_ id: UUID, now: Date = Date()) async throws {
        try await writer.write { db in
            guard try Self.fetchLiveList(db, id) != nil else { throw CommandError.notFound(id) }
            let value = try String(bytes: JSONEncoder().encode(id), encoding: .utf8)
            try db.execute(
                sql: "UPDATE setting SET value = ?, updatedAt = ? WHERE key = ? AND deletedAt IS NULL",
                arguments: [value, now, Self.trackedListKey]
            )
            guard db.changesCount == 0 else { return }
            try db.execute(
                sql: "INSERT INTO setting (id, createdAt, updatedAt, key, value) VALUES (?, ?, ?, ?, ?)",
                arguments: [UUID(), now, now, Self.trackedListKey, value]
            )
        }
    }
}

extension MarginDatabase {
    private static let trackedListKey = "trackedList"

    /// The tracked list. Today while the chosen one is deleted, so undoing the delete tracks it
    /// again.
    static func fetchTrackedList(_ db: Database) throws -> UUID {
        let value = try String.fetchOne(
            db,
            sql: "SELECT value FROM setting WHERE key = ? AND deletedAt IS NULL",
            arguments: [trackedListKey]
        )
        guard let value, let id = try? JSONDecoder().decode(UUID.self, from: Data(value.utf8)),
              try fetchLiveList(db, id) != nil
        else { return TaskList.todayID }
        return id
    }

    private static func fetchLiveList(_ db: Database, _ id: UUID) throws -> TaskList? {
        guard let list = try TaskList.fetchOne(db, id: id),
              list.record.deletedAt == nil, list.archivedAt == nil
        else { return nil }
        return list
    }
}
