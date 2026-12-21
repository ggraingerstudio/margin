import Foundation
import GRDB
import MarginKit
import Testing
@testable import MarginStore

struct CommandTests {
    private let database: MarginDatabase
    private let log: CommandLog

    init() throws {
        database = try MarginDatabase.inMemory()
        log = CommandLog(database, now: { testNow })
    }

    @Test func addsInOrder() async throws {
        let first = try await add("a")
        try await add("c")
        try await add("b", at: Placement(.after(first)))
        try await add("z", at: Placement(.first))
        #expect(try await outline() == ["z", "a", "b", "c"])
    }

    @Test func everyCommandUndoesAndRedoesExactly() async throws {
        let note = makeNote("Standup")
        let other = makeList("Other")
        try await database.writer.write { db in
            try note.insert(db)
            try other.insert(db)
        }
        let one = try await add("one")
        let two = try await add("two")
        let child = try await add("child", at: Placement(parent: two))
        let three = try await add("three")

        let commands: [Command] = [
            .add(NewItem(text: "new", due: DueDate(date: testNow, hasTime: true), priority: .high), to: Placement()),
            .editText(item: one, text: "uno"),
            .setState(item: one, .done),
            .setPriority(item: one, .high),
            .setNotes(item: one, "ask Sam"),
            .setState(item: two, .skipped),
            .delete(item: two),
            .move(item: three, to: Placement(.first)),
            .move(item: two, to: Placement(list: other.id)),
            .indent(item: three),
            .outdent(item: child),
            .makeSection(item: one, title: "One"),
            .addSection(NewItem(kind: .section, text: "New"), to: Placement(.after(one))),
            .stamp([NewItem(kind: .section, text: "Build", children: [NewItem(text: "Tag")])], to: Placement()),
            .promote(line: .init(noteID: note.id, lineID: "l1"), NewItem(text: "from note"), to: Placement()),
        ]
        for command in commands {
            let before = try await liveItems()
            try #require(try await log.perform(command) != nil, "\(command)")
            let after = try await liveItems()
            #expect(before != after, "\(command)")
            try await log.undo()
            #expect(try await liveItems() == before, "undo \(command)")
            try await log.redo()
            #expect(try await liveItems() == after, "redo \(command)")
            try await log.undo()
        }
    }

    @Test func deletingTakesChildrenAndUndoBringsBackOnlyThose() async throws {
        let parent = try await add("parent")
        let early = try await add("deleted earlier", at: Placement(parent: parent))
        try await add("child", at: Placement(parent: parent))
        try await add("after")
        try await log.perform(.delete(item: early))
        try await log.perform(.delete(item: parent))
        #expect(try await outline() == ["after"])
        try await log.undo()
        #expect(try await outline() == ["parent", "  child", "after"])
    }

    @Test func aDeletedRowKeepsItsPlace() async throws {
        let one = try await add("one")
        let two = try await add("two")
        try await add("three")
        let deletion = try #require(try await log.perform(.delete(item: two)))
        try await add("new", at: Placement(.after(one)))
        try await log.undo(deletion.id)
        #expect(try await outline() == ["one", "new", "two", "three"])
    }

    @Test func undoLeavesLaterEditsAlone() async throws {
        let item = try await add("milk")
        let check = try #require(try await log.perform(.setState(item: item, .done)))
        try await log.perform(.editText(item: item, text: "oat milk"))
        try await log.undo(check.id)
        let row = try #require(try await liveItems().first)
        #expect(row.text == "oat milk")
        #expect(row.state == .open)
        #expect(row.completedAt == nil)
    }

    @Test func indentAndOutdent() async throws {
        try await add("a")
        let second = try await add("b")
        let third = try await add("c")
        try await log.perform(.indent(item: second))
        try await log.perform(.indent(item: third))
        #expect(try await outline() == ["a", "  b", "  c"])
        try await log.perform(.outdent(item: second))
        #expect(try await outline() == ["a", "  c", "b"])
        // Nothing above to go under, and nothing to come out of.
        try await #expect(log.perform(.indent(item: third)) == nil)
        try await #expect(log.perform(.outdent(item: second)) == nil)
    }

    @Test func nestingStopsAtFourLevels() async throws {
        var parent: UUID?
        for level in 1 ... 4 {
            parent = try await add("level \(level)", at: Placement(parent: parent))
        }
        let deepest = parent
        await #expect(throws: CommandError.tooDeep) { try await add("level 5", at: Placement(parent: deepest)) }

        let pair = try await add("pair")
        try await add("inner", at: Placement(parent: pair))
        let third = try #require(try await liveItems().first { $0.text == "level 3" }).id
        await #expect(throws: CommandError.tooDeep) {
            try await log.perform(.move(item: pair, to: Placement(parent: third)))
        }
    }

    @Test func impossibleMovesChangeNothing() async throws {
        let parent = try await add("parent")
        let child = try await add("child", at: Placement(parent: parent))
        let before = try await liveItems()
        await #expect(throws: CommandError.insideItself) {
            try await log.perform(.move(item: parent, to: Placement(parent: child)))
        }
        await #expect(throws: CommandError.insideItself) {
            try await log.perform(.move(item: parent, to: Placement(parent: parent)))
        }
        let missing = UUID()
        await #expect(throws: CommandError.notFound(missing)) {
            try await log.perform(.move(item: parent, to: Placement(list: missing)))
        }
        await #expect(throws: CommandError.notFound(missing)) { try await log.perform(.delete(item: missing)) }
        #expect(try await liveItems() == before)
    }

    @Test func movingToAnotherListBringsChildren() async throws {
        let other = makeList("Other")
        try await database.writer.write { try other.insert($0) }
        let parent = try await add("parent")
        try await add("child", at: Placement(parent: parent))
        try await log.perform(.move(item: parent, to: Placement(list: other.id)))
        #expect(try await outline().isEmpty)
        #expect(try await outline(of: other.id) == ["parent", "  child"])
    }

    @Test func aNewCommandClearsRedoAndNothingHappensAtTheEnds() async throws {
        try await #expect(log.undo() == nil)
        try await #expect(log.redo() == nil)
        try await add("a")
        try await log.undo()
        try await add("b")
        try await #expect(log.redo() == nil)
        #expect(try await outline() == ["b"])
    }

    @Test func toastUndoWorksOnceAndOnlyOnItsOwnCommand() async throws {
        let entry = try #require(try await log.perform(.add(NewItem(text: "toast"), to: Placement())))
        try await add("later")
        try await #expect(log.undo(entry.id) != nil)
        try await #expect(log.undo(entry.id) == nil)
        #expect(try await outline() == ["later"])
    }

    @Test func changesFromAppsAreLabeled() async throws {
        let entry = try await log.perform(.add(NewItem(text: "from claude"), to: Placement()), by: .mcp(app: "Claude"))
        #expect(entry?.source == .mcp(app: "Claude"))
        #expect(try await liveItems().map(\.source) == [.mcp(app: "Claude")])
        try await log.undo()
        #expect(try await liveItems().isEmpty)
    }

    @Test func dueDatesCanBeSetRemovedAndUndone() async throws {
        let id = UUID()
        let due = DueDate(date: testNow, hasTime: true)
        try await log.perform(.add(NewItem(id: id, text: "call"), to: Placement()))
        try await log.perform(.setDue(item: id, due))
        #expect(try await liveItems().map(\.due) == [due])
        try await log.perform(.setDue(item: id, nil))
        #expect(try await liveItems().map(\.due) == [nil])
        try await log.undo()
        #expect(try await liveItems().map(\.due) == [due])

        let section = UUID()
        try await log.perform(.add(NewItem(id: section, kind: .section, text: "Build"), to: Placement()))
        await #expect(throws: CommandError.notATask) { try await log.perform(.setDue(item: section, due)) }
    }

    @Test func subtasksComeBeforeTheirParent() async throws {
        let ids = (0 ..< 4).map { _ in UUID() }
        let grandchild = NewItem(id: ids[3], text: "grandchild")
        let parent = NewItem(id: ids[0], text: "parent", children: [
            NewItem(id: ids[1], text: "skipped"),
            NewItem(id: ids[2], text: "child", children: [grandchild]),
        ])
        try await log.perform(.add(parent, to: Placement()))
        try await log.perform(.setState(item: ids[1], .skipped))
        await #expect(throws: CommandError.openSubtasks(of: ids[0], [ids[2], ids[3]])) {
            try await log.perform(.setState(item: ids[0], .done))
        }
        // Skipping it is still fine.
        try await log.perform(.setState(item: ids[0], .skipped))
        try await log.perform(.setState(item: ids[0], .open))

        for id in [ids[3], ids[2], ids[0]] {
            try await log.perform(.setState(item: id, .done))
        }
        #expect(try await liveItems().filter { $0.state == .open }.isEmpty)
    }

    @Test func sectionsCannotBeChecked() async throws {
        let section = UUID()
        try await log.perform(.add(NewItem(id: section, kind: .section, text: "Build"), to: Placement()))
        await #expect(throws: CommandError.notATask) { try await log.perform(.setState(item: section, .done)) }
    }

    // MARK: - Helpers

    @discardableResult
    @Test func sectionsTakeInTheTasksBelowThem() async throws {
        let first = try await add("first")
        let milk = try await add("milk")
        try await add("eggs")
        try await add("free range", at: Placement(parent: milk))
        try await log.perform(.addSection(NewItem(kind: .section, text: "Pantry"), to: Placement()))
        try await add("rice")

        try await log.perform(.addSection(NewItem(kind: .section, text: "Dairy"), to: Placement(.after(first))))
        #expect(try await outline() == ["first", "Dairy", "  milk", "    free range", "  eggs", "Pantry", "rice"])
        try await log.perform(.makeSection(item: first, title: "First"))
        #expect(try await outline() == ["First", "Dairy", "  milk", "    free range", "  eggs", "Pantry", "rice"])
        try await log.undo()
        try await log.undo()
        #expect(try await outline() == ["first", "milk", "  free range", "eggs", "Pantry", "rice"])
    }

    @Test func pastedLinesKeepTheirNestingAndState() async throws {
        let lines = OutlineText.lines(in: "a\n b\n  [x] c\n   d\n    e\nf")
        try await log.perform(.stamp(NewItem.outline(lines, levels: 3), to: Placement()))
        #expect(try await outline() == ["a", "  b", "    c", "    d", "    e", "f"])
        let done = try await liveItems().filter { $0.state == .done }
        #expect(done.map(\.text) == ["c"])
        #expect(done.first?.completedAt == testNow)
    }

    @Test func foldingIsSavedButNotUndone() async throws {
        let section = NewItem(kind: .section, text: "Build")
        try await log.perform(.add(section, to: Placement()))
        try await database.setFolded(true, section: section.id)
        #expect(try await liveItems().map(\.isFolded) == [true])
        try await log.perform(.editText(item: section.id, text: "Ship"))
        try await log.undo()
        #expect(try await liveItems().map(\.isFolded) == [true])
    }

    @Test func listsCanBeAddedRenamedAndDeleted() async throws {
        let id = UUID()
        try await log.perform(.addList(id: id, title: "Groceries"))
        #expect(try await listTitles() == ["Today", "Groceries"])
        let milk = try await add("milk", at: Placement(list: id))
        try await log.perform(.renameList(id, title: "Food"))
        try await log.perform(.deleteList(id))
        #expect(try await listTitles() == ["Today"])
        await #expect(throws: CommandError.notFound(id)) {
            try await log.perform(.add(NewItem(text: "eggs"), to: Placement(list: id)))
        }

        try await log.undo()
        #expect(try await listTitles() == ["Today", "Food"])
        #expect(try await liveItems().map(\.id) == [milk])
        try await log.undo()
        #expect(try await listTitles() == ["Today", "Groceries"])
        try await log.undo()
        try await log.undo()
        #expect(try await listTitles() == ["Today"])
        try await log.redo()
        #expect(try await listTitles() == ["Today", "Groceries"])
    }

    @Test func todayCannotBeRenamedOrDeleted() async throws {
        for command in [Command.renameList(TaskList.todayID, title: "Now"), .deleteList(TaskList.todayID)] {
            await #expect(throws: CommandError.builtInList) { try await log.perform(command) }
        }
        #expect(try await listTitles() == ["Today"])
    }

    private func listTitles() async throws -> [String] {
        var stream = database.home(calendar: utcCalendar, now: { testNow }).makeAsyncIterator()
        return try #require(try await stream.next()).lists.map(\.list.title)
    }

    private func add(_ text: String, at placement: Placement = Placement()) async throws -> UUID {
        let item = NewItem(text: text)
        try await log.perform(.add(item, to: placement))
        return item.id
    }

    private func liveItems() async throws -> [Item] {
        try await database.writer.read { db in
            try Item.filter(Column("deletedAt") == nil).order(Column("id")).fetchAll(db)
        }
    }

    /// The list as indented text.
    private func outline(of list: UUID = TaskList.todayID) async throws -> [String] {
        let contents = try await database.writer.read { try MarginDatabase.fetchContents($0, ofList: list) }
        return (contents?.rows ?? []).map { String(repeating: "  ", count: $0.depth) + $0.item.text }
    }
}
