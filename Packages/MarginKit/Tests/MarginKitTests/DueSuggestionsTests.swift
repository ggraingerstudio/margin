import Foundation
import Testing
@testable import MarginKit

struct DueSuggestionsTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// Tuesday, December 1, 2026, 10:00.
    private static let now = Date(timeIntervalSince1970: 1_796_119_200)

    private func labels(_ typed: String, current: DueDate? = nil, now: Date = Self.now) -> [String] {
        DueSuggestions.list(
            typed: typed,
            current: current,
            now: now,
            calendar: Self.calendar,
            locale: Locale(identifier: "en_US")
        ).map(\.label)
    }

    @Test func startsWithCommonDates() {
        #expect(labels("") == ["Tue, Dec 1", "Wed, Dec 2", "Fri, Dec 4", "Mon, Dec 7"])
    }

    @Test func putsTheTypedDateFirst() {
        #expect(labels("next fri") == ["Fri, Dec 11", "Tue, Dec 1", "Wed, Dec 2"])
        #expect(labels("mon 9am").first == "Mon, Dec 7, 9:00 AM")
        #expect(labels("sun").first == "Sun, Dec 6")
    }

    @Test func leavesOutRepeats() {
        // On Sunday, "tomorrow" and "next week" are both Monday.
        let sunday = Self.now.addingTimeInterval(5 * 86400)
        #expect(labels("", now: sunday) == ["Sun, Dec 6", "Mon, Dec 7", "Fri, Dec 11"])
        #expect(labels("tmrw") == ["Wed, Dec 2", "Tue, Dec 1", "Fri, Dec 4"])
    }

    @Test func offersNothingForOtherWords() {
        #expect(labels("whenever").isEmpty)
        #expect(labels("fri or so").isEmpty)
        #expect(labels("whenever", current: DueDate(date: Self.now, hasTime: true)).isEmpty)
    }

    @Test func removesOnlyADateThatIsThere() {
        #expect(labels("", current: DueDate(date: Self.now, hasTime: true)).last == "No date")
        #expect(!labels("").contains("No date"))
    }
}
