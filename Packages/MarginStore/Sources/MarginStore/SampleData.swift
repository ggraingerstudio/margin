#if DEBUG
    import Foundation
    import GRDB
    import MarginKit

    public extension MarginDatabase {
        /// A throwaway database that looks like Figma's Home frame (24:1696), for working on screens.
        static func sample(now: Date = Date()) throws -> MarginDatabase {
            let database = try inMemory()
            try database.writer.write { db in
                try insertTasks(db, now: now)
                try insertLists(db, now: now)
                try insertNotes(db, now: now)
            }
            return database
        }

        private static func insertTasks(_ db: Database, now: Date) throws {
            let late = DueDate(date: now.addingTimeInterval(-1800), hasTime: true)
            var tasks = [
                task("Windows installer", now: now),
                task("Update ticket after standup", due: late, now: now),
                task("Book dentist", source: .mcp(app: "Claude"), now: now),
                task("Reply to Dana re: onboarding", now: now),
                task("Groceries", now: now),
            ]
            for text in ["Water the plants", "Standup", "Pay rent"] {
                var done = task(text, now: now)
                done.state = .done
                done.completedAt = now
                tasks.append(done)
            }
            for (var task, key) in zip(tasks, SortKey.sequence(tasks.count)) {
                task.sortKey = key
                try task.insert(db)
            }
        }

        private static func task(
            _ text: String,
            source: Item.Source = .user,
            due: DueDate? = nil,
            now: Date
        ) -> Item {
            Item(
                listID: TaskList.todayID,
                text: text,
                sortKey: SortKey.first,
                due: due,
                source: source,
                record: RecordInfo(createdAt: now)
            )
        }

        private static func insertLists(_ db: Database, now: Date) throws {
            let lists = [("Release v0.3", 5, 9), ("Groceries", 2, 7), ("Weekly review", 0, 6), ("Personal", 0, 0)]
            for (entry, key) in zip(lists, SortKey.sequence(lists.count, after: SortKey.first)) {
                let list = TaskList(title: entry.0, sortKey: key, record: RecordInfo(createdAt: now))
                try list.insert(db)
                for (index, key) in SortKey.sequence(entry.2).enumerated() {
                    try Item(
                        listID: list.id,
                        text: "Task \(index + 1)",
                        sortKey: key,
                        state: index < entry.1 ? .done : .open,
                        // Yesterday, so they don't count as done today.
                        completedAt: index < entry.1 ? now.addingTimeInterval(-86400) : nil,
                        record: RecordInfo(createdAt: now)
                    ).insert(db)
                }
            }
        }

        private static func insertNotes(_ db: Database, now: Date) throws {
            try note("Standup — Dec 1", "Blocked on signing cert, ask Sam", age: 120, now: now).insert(db)
            try note("Onboarding ideas", "Empty state should teach / and #tags", age: 3700, now: now).insert(db)
            try note("Gift list", "Mom: the blue scarf from the market", age: 86400 * 2, now: now).insert(db)
        }

        private static func note(_ title: String, _ body: String, age: TimeInterval, now: Date) -> Note {
            Note(
                title: title,
                body: body,
                sortKey: SortKey.first,
                record: RecordInfo(createdAt: now.addingTimeInterval(-age))
            )
        }
    }
#endif
