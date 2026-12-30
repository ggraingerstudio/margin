import Foundation
import GRDB
import MarginKit

/// What a search found, best match first in each group.
public struct SearchResults: Hashable, Sendable {
    public struct NoteMatch: Identifiable, Hashable, Sendable {
        public var id: UUID
        public var title: String
        /// The part of the note around the match.
        public var snippet: String
        public var updatedAt: Date
    }

    public struct ItemMatch: Identifiable, Hashable, Sendable {
        public var item: Item
        public var listTitle: String

        public var id: UUID {
            item.id
        }
    }

    public var notes: [NoteMatch] = []
    public var items: [ItemMatch] = []
}

public extension MarginDatabase {
    /// Notes and to-dos containing every word in `text`; each may be just the start of a word.
    /// Ignores case and accents. `limit` applies to each group.
    func search(_ text: String, limit: Int = 50) async throws -> SearchResults {
        try await writer.read { try Self.fetchSearch($0, text: text, limit: limit) }
    }
}

extension MarginDatabase {
    static func fetchSearch(_ db: Database, text: String, limit: Int) throws -> SearchResults {
        guard let pattern = FTS5Pattern(matchingAllPrefixesIn: text) else { return SearchResults() }
        // A match in the title counts four times one in the body.
        let notes = try Row.fetchAll(db, sql: """
        SELECT note.id, note.title, note.updatedAt, snippet(search, 1, '', '', '…', 16) AS snippet
        FROM search
            JOIN searchDocument ON searchDocument.number = search.rowid
            JOIN note ON note.id = searchDocument.recordId
        WHERE search MATCH ?
        ORDER BY bm25(search, 4.0, 1.0), note.updatedAt DESC LIMIT ?
        """, arguments: [pattern, limit])
        let items = try Row.fetchAll(db, sql: """
        SELECT item.*, list.title AS listTitle
        FROM search
            JOIN searchDocument ON searchDocument.number = search.rowid
            JOIN item ON item.id = searchDocument.recordId
            JOIN list ON list.id = item.listId AND list.deletedAt IS NULL
        WHERE search MATCH ?
        ORDER BY bm25(search, 4.0, 1.0), item.updatedAt DESC LIMIT ?
        """, arguments: [pattern, limit])
        return try SearchResults(
            notes: notes.map { row in
                try .init(
                    id: row.decode(forColumn: "id"),
                    title: row.decode(forColumn: "title"),
                    snippet: row.decode(forColumn: "snippet"),
                    updatedAt: row.decode(forColumn: "updatedAt")
                )
            },
            items: items.map { try .init(item: Item(row: $0), listTitle: $0.decode(forColumn: "listTitle")) }
        )
    }
}
