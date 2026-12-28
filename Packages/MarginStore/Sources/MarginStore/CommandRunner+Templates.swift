import Foundation
import GRDB
import MarginKit

extension CommandRunner {
    mutating func runTemplate(_ command: Command) throws {
        switch command {
        case let .addTemplate(id, name, command, body):
            let template = try Template(
                id: id,
                name: name,
                command: freeCommand(command),
                body: body,
                record: RecordInfo(createdAt: now)
            )
            try template.insert(db)
            changes.append(RowChange(added: id, to: Template.databaseTableName, at: now))
        case let .deleteTemplate(id):
            guard let old = try Template.fetchOne(db, id: id), old.record.deletedAt == nil else {
                throw CommandError.notFound(id)
            }
            var new = old
            new.record.deletedAt = now
            try save(new, over: old)
        default:
            break
        }
    }

    /// `/trip`, or `/trip-2` when a template already has `/trip`.
    private func freeCommand(_ command: String) throws -> String {
        let base = command.hasPrefix("/") ? command : "/" + command
        var candidate = base
        var number = 2
        while try Template.filter(Column("command") == candidate && Column("deletedAt") == nil).fetchCount(db) > 0 {
            candidate = "\(base)-\(number)"
            number += 1
        }
        return candidate
    }
}

public extension NewItem {
    /// A template's lines as new rows, with their dates worked out from `now`.
    static func stamped(
        _ lines: [Template.Line],
        now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent
    ) -> [NewItem] {
        lines.map { line in
            NewItem(
                kind: line.kind,
                text: line.text,
                due: line.relativeDue.flatMap { TemplateText.due($0, from: now, calendar: calendar) },
                children: stamped(line.children, now: now, calendar: calendar)
            )
        }
    }
}

public extension MarginDatabase {
    /// The templates, by name.
    func templates() -> AsyncThrowingStream<[Template], any Error> {
        stream { try Self.fetchTemplates($0) }
    }

    func templatesNow() async throws -> [Template] {
        try await writer.read { try Self.fetchTemplates($0) }
    }

    /// Adds the starter templates once, on a Mac that has never had any. Not undoable: it's
    /// setup, not an edit.
    func addStarterTemplates(now: Date = Date()) async throws {
        try await writer.write { db in
            guard try Template.fetchCount(db) == 0 else { return }
            for starter in TemplateText.starters {
                try Template(
                    name: starter.name,
                    command: TemplateText.command(for: starter.name),
                    body: TemplateText.lines(from: starter.body),
                    record: RecordInfo(createdAt: now)
                ).insert(db)
            }
        }
    }

    internal static func fetchTemplates(_ db: Database) throws -> [Template] {
        try Template.filter(Column("deletedAt") == nil)
            .order(Column("name").collating(.localizedCaseInsensitiveCompare)).fetchAll(db)
    }
}
