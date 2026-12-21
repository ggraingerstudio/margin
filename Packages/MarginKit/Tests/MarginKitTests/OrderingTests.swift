import Foundation
import Testing
@testable import MarginKit

struct SortKeyTests {
    @Test func addingAtEitherEndKeepsOrderAndStaysShort() {
        var keys = [SortKey.first]
        for _ in 0 ..< 5000 {
            keys.append(SortKey.between(keys.last, nil))
        }
        for _ in 0 ..< 5000 {
            keys.insert(SortKey.between(nil, keys.first), at: 0)
        }
        #expect(zip(keys, keys.dropFirst()).allSatisfy { $0 < $1 })
        #expect(keys.allSatisfy { $0.count <= 4 })
    }

    @Test func thereIsAlwaysRoomBetweenTwoRows() {
        // Always drop into the same gap, from each side: the worst case for a fractional key.
        for movesLower in [true, false] {
            var lower = SortKey.first
            var upper = SortKey.between(lower, nil)
            for _ in 0 ..< 500 {
                let middle = SortKey.between(lower, upper)
                #expect(lower < middle && middle < upper)
                if movesLower {
                    lower = middle
                } else {
                    upper = middle
                }
            }
        }
    }

    @Test func randomInsertsStaySortedAndUnique() {
        var generator = SeededGenerator(state: 42)
        var keys: [String] = []
        for _ in 0 ..< 3000 {
            let index = Int.random(in: 0 ... keys.count, using: &generator)
            let before = index > 0 ? keys[index - 1] : nil
            let after = index < keys.count ? keys[index] : nil
            keys.insert(SortKey.between(before, after), at: index)
        }
        #expect(zip(keys, keys.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func sequenceFitsBetweenItsBounds() {
        let keys = SortKey.sequence(20, after: "a0", before: "a1")
        #expect(keys.count == 20)
        #expect((["a0"] + keys + ["a1"]).sorted() == ["a0"] + keys + ["a1"])
        #expect(Set(keys).count == 20)
    }

    @Test func badBoundsNeverCrash() {
        #expect(SortKey.between("a5", "a5") > "a5")
        #expect(SortKey.between("a5", "a1") > "a5")
        #expect(SortKey.between("", "not a key") == SortKey.first)
        #expect(SortKey.between("z", nil) == SortKey.first)
    }
}

struct OutlineTests {
    @Test func parentsComeBeforeTheirChildren() {
        let build = makeItem("Build", "a1", kind: .section)
        let tests = makeItem("Tests", "a0", parent: build.id)
        let unit = makeItem("Unit", "a0", parent: tests.id)
        let ship = makeItem("Ship", "a1", parent: build.id)
        let plan = makeItem("Plan", "a0")
        let rows = Outline.rows([unit, ship, build, tests, plan])
        #expect(rows.map(\.item.text) == ["Plan", "Build", "Tests", "Unit", "Ship"])
        #expect(rows.map(\.depth) == [0, 0, 1, 2, 1])
    }

    @Test func childOfAMissingParentShowsAtTheTop() {
        let rows = Outline.rows([makeItem("Lost", "a0", parent: UUID())])
        #expect(rows.map(\.depth) == [0])
    }
}

struct UpNextTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// Noon on a Wednesday.
    private let now = Date(timeIntervalSince1970: 1_796_817_600)

    @Test func todayThenDueElsewhere() {
        let today = [
            item("second", "a1"),
            item("first", "a0"),
            item("done", "a2", state: .done),
            item("skipped", "a3", state: .skipped),
            item("heading", "a4", kind: .section),
            item("friday", "a5", due: 48),
            item("late", "a6", due: -30),
        ]
        let others = [
            item("tonight", "a0", due: 8),
            item("tomorrow", "a0", due: 13),
            item("yesterday", "a0", due: -24),
            item("no date", "a0"),
            item("done elsewhere", "a0", due: 1, state: .done),
        ]
        let tasks = UpNext.tasks(today: today, others: others, now: now, calendar: calendar)
        #expect(tasks.map(\.text) == ["first", "second", "late", "yesterday", "tonight"])
    }

    /// `due` is in hours from now.
    private func item(
        _ text: String,
        _ key: String,
        due: Double? = nil,
        kind: Item.Kind = .task,
        state: Item.State = .open
    ) -> Item {
        var item = makeItem(text, key, kind: kind)
        item.state = state
        item.due = due.map { DueDate(date: now.addingTimeInterval($0 * 3600), hasTime: true) }
        return item
    }
}

private func makeItem(_ text: String, _ key: String, parent: UUID? = nil, kind: Item.Kind = .task) -> Item {
    Item(
        listID: TaskList.todayID,
        parentID: parent,
        kind: kind,
        text: text,
        sortKey: key,
        record: RecordInfo(createdAt: Date(timeIntervalSince1970: 0))
    )
}

/// The same "random" numbers on every run.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state ^ (state >> 32)
    }
}
