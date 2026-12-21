import Foundation
import Testing
@testable import MarginKit

struct RankingTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// Noon UTC on Wednesday, December 9, 2026.
    private let now = Date(timeIntervalSince1970: 1_796_817_600)
    private let locale = Locale(identifier: "en_US")

    @Test func overdueComesFirstAndOnlyOneIsNext() {
        let tasks = [task("a"), task("b", hours: 2), task("late", hours: -1), task("c"), task("later", hours: -3)]
        let ranked = UpNext.ranked(tasks, now: now, calendar: calendar)
        #expect(ranked.map(\.item.text) == ["late", "later", "a", "b", "c"])
        #expect(ranked.map(\.dot) == [.overdue, .overdue, .next, .later, .later])
    }

    @Test func openTasksUnderTheNextOneAreMarked() {
        let party = task("party"), other = task("other")
        var cake = task("cake"), eggs = task("eggs"), candles = task("candles", hours: -1), wrap = task("wrap")
        cake.parentID = party.id
        eggs.parentID = cake.id
        candles.parentID = party.id
        wrap.parentID = other.id
        let ranked = UpNext.ranked([party, cake, eggs, candles, other, wrap], now: now, calendar: calendar)
        #expect(ranked.map(\.item.text) == ["candles", "party", "cake", "eggs", "other"])
        #expect(ranked.map(\.dot) == [.overdue, .next, .nextSubtask, .nextSubtask, .later])

        // Once the first is done, the mark moves on to the next one's.
        let after = UpNext.ranked([other, wrap], now: now, calendar: calendar)
        #expect(after.map(\.dot) == [.next, .nextSubtask])
    }

    @Test func stopsAtFive() {
        let tasks = (0 ..< 8).map { task("\($0)") }
        #expect(UpNext.ranked(tasks, now: now, calendar: calendar).count == 5)
        let late = (0 ..< 8).map { task("\($0)", hours: -1) }
        #expect(UpNext.ranked(late, now: now, calendar: calendar).allSatisfy { $0.dot == .overdue })
        #expect(UpNext.ranked([], now: now, calendar: calendar).isEmpty)
    }

    @Test func aWholeDayIsOverdueOnlyAfterItEnds() {
        let today = DueDate(date: calendar.startOfDay(for: now), hasTime: false)
        #expect(!today.isOverdue(now: now, calendar: calendar))
        #expect(today.isOverdue(now: now.addingTimeInterval(43200), calendar: calendar))
    }

    @Test func nextChangeIsTheNextDueTimeOrMidnight() {
        let midnight = now.addingTimeInterval(43200)
        #expect(UpNext.nextChange(in: [], now: now, calendar: calendar) == midnight)
        let tasks = [task("late", hours: -1), task("soon", hours: 2), task("tonight", hours: 5)]
        #expect(UpNext.nextChange(in: tasks, now: now, calendar: calendar) == now.addingTimeInterval(7200))
    }

    @Test func dueLabels() {
        #expect(due(hours: 4) == "Today 4:00 PM")
        #expect(due(hours: 21) == "Tomorrow 9:00 AM")
        #expect(due(hours: 48, hasTime: false) == "Fri")
        #expect(due(hours: 24 * 7, hasTime: false) == "Dec 16")
        #expect(due(hours: -24, hasTime: false) == "Dec 8")
    }

    @Test func ages() {
        #expect(age(seconds: -5) == "now")
        #expect(age(seconds: 59) == "now")
        #expect(age(seconds: 120) == "2m")
        #expect(age(seconds: 3700) == "1h")
        #expect(age(seconds: 86400 * 3) == "Sun")
        #expect(age(seconds: 86400 * 8) == "Dec 1")
    }

    private func due(hours: Double, hasTime: Bool = true) -> String {
        let due = DueDate(date: now.addingTimeInterval(hours * 3600), hasTime: hasTime)
        return DateLabels.due(due, now: now, calendar: calendar, locale: locale)
    }

    private func age(seconds: Double) -> String {
        DateLabels.age(now.addingTimeInterval(-seconds), now: now, calendar: calendar, locale: locale)
    }

    private func task(_ text: String, hours: Double? = nil) -> Item {
        Item(
            listID: TaskList.todayID,
            text: text,
            sortKey: "a0",
            due: hours.map { DueDate(date: now.addingTimeInterval($0 * 3600), hasTime: true) },
            record: RecordInfo(createdAt: now)
        )
    }
}
