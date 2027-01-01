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
                if task.text == "Windows installer" {
                    task.notes = "Signed build needs testing on a clean Windows 11 VM before Friday."
                }
                try task.insert(db)
                let number = ["Windows installer": 51, "Update ticket after standup": 48][task.text]
                if let ticket = number.flatMap({ TicketLink("https://linear.app/margin/issue/MRG-\($0)") }) {
                    try ItemLink(itemID: task.id, ticket: ticket, record: RecordInfo(createdAt: now)).insert(db)
                }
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
            try insertRelease(db, now: now)
            let lists = [("Groceries", 2, 7), ("Weekly review", 0, 6), ("Personal", 0, 0)]
            for (entry, key) in zip(lists, SortKey.sequence(lists.count, after: "a1")) {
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

        /// Figma's list page (25:2059): sections, nesting, and something done, skipped and late.
        private static func insertRelease(_ db: Database, now: Date) throws {
            let list = TaskList(
                title: "Release v0.3",
                dueAt: now.addingTimeInterval(86400 * 4),
                sortKey: "a1",
                record: RecordInfo(createdAt: now)
            )
            try list.insert(db)
            let sections: [(String, [(String, Item.State)])] = [
                ("Prep", [("Freeze main", .done), ("Bump version", .done), ("Changelog", .done)]),
                ("Build & sign", [
                    ("macOS universal", .done), ("> Notarize", .done),
                    ("Windows installer", .open), ("Linux AppImage", .skipped),
                ]),
                ("Announce", [("Draft post", .open), ("Post in Discord", .open)]),
            ]
            func add(_ text: String, _ state: Item.State?, under parent: UUID?, key: String) throws -> UUID {
                let item = Item(
                    listID: list.id,
                    parentID: parent,
                    kind: state == nil ? .section : .task,
                    text: text,
                    sortKey: key,
                    state: state ?? .open,
                    due: text == "Draft post" ? DueDate(date: now.addingTimeInterval(-3600), hasTime: true) : nil,
                    completedAt: state == .done ? now.addingTimeInterval(-86400) : nil,
                    record: RecordInfo(createdAt: now)
                )
                try item.insert(db)
                return item.id
            }
            let keys = SortKey.sequence(sections.count + 1)
            for ((title, tasks), key) in zip(sections, keys) {
                let section = try add(title, nil, under: nil, key: key)
                var last = section
                for ((text, state), key) in zip(tasks, SortKey.sequence(tasks.count)) {
                    // "> " goes under the task before it.
                    if text.hasPrefix("> ") {
                        _ = try add(String(text.dropFirst(2)), state, under: last, key: key)
                    } else {
                        last = try add(text, state, under: section, key: key)
                    }
                }
            }
            _ = try add("Close milestone", .open, under: nil, key: keys[sections.count])
        }

        /// A folder that dates its notes, for the standups (N12).
        private static func insertStandupsFolder(_ db: Database, now: Date) throws -> UUID {
            let id = UUID()
            var runner = CommandRunner(db, source: .user, now: now.addingTimeInterval(-86400 * 30))
            try runner.run(.addFolder(id: id, title: "Standups"))
            try runner.run(.editFolder(id, title: "Standups", datesNotes: true))
            return id
        }

        /// The notes in Figma's Notes frames (26:2184, 26:2394), saved the way the editor saves them.
        private static func insertNotes(_ db: Database, now: Date) throws {
            let notes: [SampleNote] = [
                SampleNote(
                    "Margin — product notes",
                    "Notch-first. No main window. Dots = top 5 tasks, always.\n\n#margin",
                    86400 * 5,
                    true
                ),
                SampleNote(
                    "Packing list",
                    "- Chargers, passport, the good headphones\n- Adapter for the UK\n\n#travel",
                    86400 * 9,
                    true
                ),
                SampleNote(
                    "Standup — \(now.formatted(.dateTime.month(.abbreviated).day()))",
                    """
                    ## Yesterday
                    Notarized the macOS build. Changelog is up. Tag pushed.
                    ## Today
                    Windows installer is the last blocker for v0.3. Test the signed build on a clean VM by Friday.
                    ## Blockers
                    None besides the cert. Dana is out Friday. #team
                    """,
                    120,
                    false
                ),
                SampleNote(
                    "Onboarding ideas",
                    "Empty state should teach / templates in one line.\n\n#margin",
                    3700,
                    false
                ),
                SampleNote(
                    "Gift list",
                    "Mom: the blue scarf from the market. Dad: [[Reading]] list\n\n#personal",
                    86400 * 2,
                    false
                ),
                SampleNote("Reading", "Shape Up ch. 4 — appetite vs estimates.\n\n#books", 86400 * 24, false),
            ]
            let standups = try insertStandupsFolder(db, now: now)
            for note in notes {
                let id = UUID()
                var runner = CommandRunner(db, source: .user, now: now.addingTimeInterval(-note.age))
                let folder = note.title.hasPrefix("Standup") ? standups : nil
                try runner.run(.addNote(id: id, title: note.title, body: note.body, folder: folder))
                try db.execute(sql: "UPDATE note SET pinned = ? WHERE id = ?", arguments: [note.isPinned, id])
            }
        }
    }

    private struct SampleNote {
        var title: String
        var body: String
        var age: TimeInterval
        var isPinned: Bool

        init(_ title: String, _ body: String, _ age: TimeInterval, _ isPinned: Bool) {
            self.title = title
            self.body = body
            self.age = age
            self.isPinned = isPinned
        }
    }
#endif
