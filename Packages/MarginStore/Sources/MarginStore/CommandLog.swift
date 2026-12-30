import Foundation
import GRDB
import MarginKit

/// Runs commands and remembers how to undo them, for as long as the app is running.
///
/// One log serves the whole app, connected AI apps included. An actor, so commands run one at a
/// time and the undo order always matches the order things happened.
public actor CommandLog {
    /// A command that ran. Keep `id` to undo this one from a toast.
    public struct Entry: Identifiable, Sendable {
        public let id: UUID
        public let command: Command
        /// Who did it: the user, or a connected app.
        public let source: Item.Source
        let changes: [RowChange]
    }

    /// Older entries are forgotten.
    static let limit = 500

    private let database: MarginDatabase
    private let now: @Sendable () -> Date
    private var done: [Entry] = []
    private var undone: [Entry] = []

    public init(_ database: MarginDatabase, now: @escaping @Sendable () -> Date = { Date() }) {
        self.database = database
        self.now = now
    }

    /// Runs `command`. Nil means there was nothing to change, such as checking a done task.
    /// If it throws, nothing was changed.
    ///
    /// With `remembers` false, ⌘Z can't undo it: for typing in a note, which the text undoes
    /// itself.
    @discardableResult
    public func perform(_ command: Command, by source: Item.Source = .user, remembers: Bool = true) throws -> Entry? {
        let date = now()
        let changes = try database.writer.write { db in
            var runner = CommandRunner(db, source: source, now: date)
            try runner.run(command)
            return runner.changes
        }
        guard !changes.isEmpty else { return nil }
        let entry = Entry(id: UUID(), command: command, source: source, changes: changes)
        guard remembers else { return entry }
        done.append(entry)
        done.removeFirst(max(0, done.count - Self.limit))
        undone = []
        return entry
    }

    /// The newest change `source` made that can still be undone, so a connected app can take
    /// back its own work without touching the user's.
    public func latest(by source: Item.Source) -> Entry.ID? {
        done.last { $0.source == source }?.id
    }

    /// Undoes the latest command, or the one with `id`. Nil if there is nothing to undo.
    @discardableResult
    public func undo(_ id: Entry.ID? = nil) throws -> Entry? {
        guard let index = id.map({ id in done.firstIndex { $0.id == id } }) ?? done.indices.last else { return nil }
        let entry = done[index]
        try database.writer.write { db in
            for change in entry.changes.reversed() {
                try change.undo(db)
            }
            try Self.recheckTodoLines(in: entry.changes, db)
        }
        done.remove(at: index)
        undone.append(entry)
        return entry
    }

    /// Does the last undone command again. Nil if there is nothing to redo.
    @discardableResult
    public func redo() throws -> Entry? {
        guard let entry = undone.last else { return nil }
        try database.writer.write { db in
            for change in entry.changes {
                try change.redo(db)
            }
            try Self.recheckTodoLines(in: entry.changes, db)
        }
        undone.removeLast()
        done.append(entry)
        return entry
    }
}
