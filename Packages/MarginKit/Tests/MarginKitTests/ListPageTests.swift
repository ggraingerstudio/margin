import Foundation
import Testing
@testable import MarginKit

struct ListPageTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// Noon UTC.
    private let now = Date(timeIntervalSince1970: 1_796_817_600)

    @Test func todayMovesFinishedTasksDownAndForgetsYesterday() {
        let open = task("open")
        let early = task("early", .done, hoursAgo: 3)
        let late = task("late", .done, hoursAgo: 1)
        let yesterday = task("yesterday", .done, hoursAgo: 20)
        let skipped = task("skipped", .skipped, hoursAgo: 1)
        let oldSkip = task("old skip", .skipped, hoursAgo: 20)
        let page = page([open, early, late, yesterday, skipped, oldSkip], in: TaskList.todayID)
        #expect(Set(page.rows.map(\.item.text)) == ["open", "skipped"])
        #expect(page.doneToday.map(\.text) == ["late", "early"])
    }

    @Test func aFinishingTaskStaysInPlaceUntilItsDotPops() {
        let done = task("done", .done, hoursAgo: 0)
        let page = page([done], in: TaskList.todayID, finishing: [done.id])
        #expect(page.rows.map(\.item.text) == ["done"])
        #expect(page.doneToday.isEmpty)
    }

    @Test func otherListsKeepEverythingInPlace() {
        let page = page([task("done", .done, hoursAgo: 50), task("open")], in: UUID())
        #expect(page.rows.count == 2)
        #expect(page.doneToday.isEmpty)
    }

    @Test func rowsCountWhatIsUnderThem() {
        var section = task("Build")
        section.kind = .section
        var other = task("Announce")
        other.kind = .section
        let parent = task("a", .done)
        let rows = [
            OutlineRow(item: section, depth: 0),
            OutlineRow(item: parent, depth: 1),
            OutlineRow(item: task("a child"), depth: 2),
            OutlineRow(item: task("b", .skipped), depth: 1),
            OutlineRow(item: other, depth: 0),
            OutlineRow(item: task("c"), depth: 1),
            OutlineRow(item: task("outside"), depth: 0),
        ]
        let counts = ListPage.counts(rows)
        #expect(counts[section.id]?.done == 1)
        #expect(counts[section.id]?.total == 2)
        #expect(counts[parent.id]?.total == 1)
        #expect(counts.count == 3)
        #expect(counts[other.id]?.done == 0)
        #expect(counts[other.id]?.total == 1)
    }

    private func page(_ items: [Item], in list: UUID, finishing: Set<UUID> = []) -> ListPage {
        ListPage(
            items.map { OutlineRow(item: $0, depth: 0) },
            of: list,
            finishing: finishing,
            now: now,
            calendar: calendar
        )
    }

    private func task(_ text: String, _ state: Item.State = .open, hoursAgo: Double = 0) -> Item {
        let date = now.addingTimeInterval(-hoursAgo * 3600)
        return Item(
            listID: TaskList.todayID,
            text: text,
            sortKey: "a0",
            state: state,
            completedAt: state == .done ? date : nil,
            record: RecordInfo(createdAt: date)
        )
    }
}
