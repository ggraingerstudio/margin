import Foundation
import Testing
@testable import MarginKit

/// One typed line and what it should mean. `due` is "yyyy-MM-dd" or "yyyy-MM-dd HH:mm".
struct Phrase: CustomTestStringConvertible, Sendable {
    var text: String
    var title: String
    var due: String?
    var list: String?
    var priority: Priority

    init(_ text: String, _ title: String, _ due: String? = nil, list: String? = nil, priority: Priority = .none) {
        self.text = text
        self.title = title
        self.due = due
        self.list = list
        self.priority = priority
    }

    /// Stays exactly as typed.
    init(plain text: String) {
        self.init(text, text)
    }

    var testDescription: String {
        text
    }
}

struct CaptureParserTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        return calendar
    }()

    /// Tuesday, December 1, 2026, 10:00 in New York.
    private static let now = date("2026-12-01 10:00")

    private static func date(_ text: String) -> Date {
        let numbers = text.split { !$0.isNumber }.compactMap { Int($0) }
        let components = DateComponents(
            year: numbers[0],
            month: numbers[1],
            day: numbers[2],
            hour: numbers.count > 3 ? numbers[3] : 0,
            minute: numbers.count > 4 ? numbers[4] : 0
        )
        return calendar.date(from: components) ?? .distantPast
    }

    private func parse(
        _ text: String,
        now: Date = Self.now,
        locale: String = "en_US",
        lists: [String]? = nil
    ) -> CaptureResult {
        CaptureParser.parse(text, now: now, calendar: Self.calendar, locale: Locale(identifier: locale), lists: lists)
    }

    private func expect(_ phrase: Phrase, _ result: CaptureResult) {
        #expect(result.title == phrase.title)
        #expect(result.due == phrase.due.map { DueDate(date: Self.date($0), hasTime: $0.contains(":")) })
        #expect(result.listToken == phrase.list)
        #expect(result.priority == phrase.priority)
    }

    @Test(arguments: [
        Phrase("Call dentist today", "Call dentist", "2026-12-01"),
        Phrase("Call dentist tomorrow", "Call dentist", "2026-12-02"),
        Phrase("Call dentist tmrw", "Call dentist", "2026-12-02"),
        Phrase("Call dentist TMR", "Call dentist", "2026-12-02"),
        Phrase("Tomorrow call dentist", "call dentist", "2026-12-02"),
        Phrase("Call dentist tonight", "Call dentist", "2026-12-01 20:00"),
        Phrase("Call dentist tonight 9pm", "Call dentist", "2026-12-01 21:00"),
        Phrase("Call dentist day after tomorrow", "Call dentist", "2026-12-03"),
        Phrase("Call dentist tomorrow morning", "Call dentist", "2026-12-02 09:00"),
        Phrase("Call dentist tomorrow night", "Call dentist", "2026-12-02 20:00"),
        Phrase("Call dentist this afternoon", "Call dentist", "2026-12-01 15:00"),
        Phrase("Call dentist, tomorrow", "Call dentist", "2026-12-02"),
        Phrase("Call dentist tomorrow, bring forms", "Call dentist, bring forms", "2026-12-02"),
        Phrase("Call dentist tomorrow!", "Call dentist!", "2026-12-02"),
        Phrase("tomorrow: call dentist", "call dentist", "2026-12-02"),
        Phrase("  Call   dentist   tomorrow  ", "Call   dentist", "2026-12-02"),
        Phrase("Café réservation demain tomorrow", "Café réservation demain", "2026-12-02"),
        Phrase("🎉 tomorrow", "🎉", "2026-12-02"),
    ])
    func relativeDays(phrase: Phrase) {
        expect(phrase, parse(phrase.text))
    }

    @Test(arguments: [
        Phrase("Ship it fri", "Ship it", "2026-12-04"),
        Phrase("Ship it Friday", "Ship it", "2026-12-04"),
        Phrase("Ship it on friday", "Ship it", "2026-12-04"),
        Phrase("Ship it by fri", "Ship it", "2026-12-04"),
        Phrase("Ship it due by fri", "Ship it", "2026-12-04"),
        Phrase("Slides for monday", "Slides", "2026-12-07"),
        Phrase("Ship it wed", "Ship it", "2026-12-02"),
        Phrase("Ship it thurs", "Ship it", "2026-12-03"),
        Phrase("Ship it sat", "Ship it", "2026-12-05"),
        Phrase("Ship it sun #work", "Ship it", "2026-12-06", list: "work"),
        Phrase("Ship it sat 4pm", "Ship it", "2026-12-05 16:00"),
        Phrase("Ship it sat at 4pm !1", "Ship it", "2026-12-05 16:00", priority: .high),
        Phrase("On sat fix the bike", "fix the bike", "2026-12-05"),
        // Tuesday, typed on a Tuesday.
        Phrase("Ship it tue", "Ship it", "2026-12-08"),
        Phrase("Ship it this tue", "Ship it", "2026-12-01"),
        Phrase("Ship it this mon", "Ship it", "2026-12-07"),
        Phrase("Ship it this fri", "Ship it", "2026-12-04"),
        Phrase("Ship it next fri", "Ship it", "2026-12-11"),
        Phrase("Ship it next tuesday", "Ship it", "2026-12-08"),
        Phrase("Ship it next sun", "Ship it", "2026-12-13"),
        Phrase("Ship it next week", "Ship it", "2026-12-07"),
        Phrase("Ship it next month", "Ship it", "2027-01-01"),
        Phrase("Ship it this weekend", "Ship it", "2026-12-05"),
        Phrase("Ship it next weekend", "Ship it", "2026-12-12"),
        Phrase("Ship it fri evening", "Ship it", "2026-12-04 18:00"),
        Phrase("Email Monday report tomorrow", "Email Monday report", "2026-12-02"),
    ])
    func weekdays(phrase: Phrase) {
        expect(phrase, parse(phrase.text))
    }

    @Test(arguments: [
        Phrase("Renew passport in 2 weeks", "Renew passport", "2026-12-15"),
        Phrase("Renew passport in 2w", "Renew passport", "2026-12-15"),
        Phrase("Renew passport in a week", "Renew passport", "2026-12-08"),
        Phrase("Renew passport in 3 days", "Renew passport", "2026-12-04"),
        Phrase("Renew passport in three days", "Renew passport", "2026-12-04"),
        Phrase("Renew passport in 3d", "Renew passport", "2026-12-04"),
        Phrase("Renew passport in 1 month", "Renew passport", "2027-01-01"),
        Phrase("Renew passport in a year", "Renew passport", "2027-12-01"),
        Phrase("Renew passport in 3 days 4pm", "Renew passport", "2026-12-04 16:00"),
        Phrase("Check oven in 20 min", "Check oven", "2026-12-01 10:20"),
        Phrase("Check oven in 2 hours", "Check oven", "2026-12-01 12:00"),
        Phrase("Check oven in an hour", "Check oven", "2026-12-01 11:00"),
        Phrase("Check oven in 1h", "Check oven", "2026-12-01 11:00"),
    ])
    func offsets(phrase: Phrase) {
        expect(phrase, parse(phrase.text))
    }

    @Test(arguments: [
        Phrase("Pay rent dec 4", "Pay rent", "2026-12-04"),
        Phrase("Pay rent Dec 4th", "Pay rent", "2026-12-04"),
        Phrase("Pay rent december 22nd", "Pay rent", "2026-12-22"),
        Phrase("Pay rent 4 dec", "Pay rent", "2026-12-04"),
        Phrase("Pay rent on the 4th of december", "Pay rent", "2026-12-04"),
        Phrase("Pay rent dec 1", "Pay rent", "2026-12-01"),
        Phrase("Pay rent nov 30", "Pay rent", "2027-11-30"),
        Phrase("Pay rent jan 2", "Pay rent", "2027-01-02"),
        Phrase("Pay rent may 1", "Pay rent", "2027-05-01"),
        Phrase("Pay rent feb 29", "Pay rent", "2028-02-29"),
        Phrase("Pay rent dec 4 2027", "Pay rent", "2027-12-04"),
        Phrase("Pay rent Dec 4, 2027", "Pay rent", "2027-12-04"),
        Phrase("Pay rent fri dec 4", "Pay rent", "2026-12-04"),
        Phrase("Pay rent 2026-12-15", "Pay rent", "2026-12-15"),
        Phrase("Pay rent dec 4 9am", "Pay rent", "2026-12-04 09:00"),
        Phrase("Pay rent 9am on dec 4", "Pay rent", "2026-12-04 09:00"),
        Phrase("Pay rent Dec 4, 9:30am", "Pay rent", "2026-12-04 09:30"),
    ])
    func calendarDates(phrase: Phrase) {
        expect(phrase, parse(phrase.text))
    }

    @Test(arguments: [
        Phrase("Standup 4pm", "Standup", "2026-12-01 16:00"),
        Phrase("Standup 4 pm", "Standup", "2026-12-01 16:00"),
        Phrase("Standup 4PM", "Standup", "2026-12-01 16:00"),
        Phrase("Standup at 4:30pm", "Standup", "2026-12-01 16:30"),
        Phrase("Standup 4 p.m.", "Standup", "2026-12-01 16:00"),
        Phrase("Standup 16:00", "Standup", "2026-12-01 16:00"),
        Phrase("Standup @ 16:45", "Standup", "2026-12-01 16:45"),
        Phrase("Standup noon", "Standup", "2026-12-01 12:00"),
        Phrase("Standup eod", "Standup", "2026-12-01 17:00"),
        Phrase("Standup by EOD", "Standup", "2026-12-01 17:00"),
        Phrase("Standup fri eod", "Standup", "2026-12-04 17:00"),
        // 9 am has passed, so it means tomorrow, unless the line says today.
        Phrase("Standup 9am", "Standup", "2026-12-02 09:00"),
        Phrase("Standup 10:00", "Standup", "2026-12-02 10:00"),
        Phrase("Standup today 9am", "Standup", "2026-12-01 09:00"),
        Phrase("Standup tomorrow 9am", "Standup", "2026-12-02 09:00"),
        Phrase("Standup tomorrow at 9am", "Standup", "2026-12-02 09:00"),
        Phrase("Standup 9am tomorrow", "Standup", "2026-12-02 09:00"),
        Phrase("Tomorrow standup 9am", "standup", "2026-12-02 09:00"),
        Phrase("Standup tomorrow 12am", "Standup", "2026-12-02 00:00"),
        Phrase("Standup tomorrow 12pm", "Standup", "2026-12-02 12:00"),
        Phrase("Standup tomorrow 0:15", "Standup", "2026-12-02 00:15"),
    ])
    func times(phrase: Phrase) {
        expect(phrase, parse(phrase.text))
    }

    @Test(arguments: [
        Phrase(
            "Call dentist tmrw 4pm #personal !high",
            "Call dentist",
            "2026-12-02 16:00",
            list: "personal",
            priority: .high
        ),
        Phrase(
            "!high call dentist #personal tmrw 4pm",
            "call dentist",
            "2026-12-02 16:00",
            list: "personal",
            priority: .high
        ),
        Phrase("Milk #groceries", "Milk", list: "groceries"),
        Phrase("Milk #Groceries, eggs", "Milk, eggs", list: "Groceries"),
        Phrase("Milk #big-shop", "Milk", list: "big-shop"),
        Phrase("Milk #a #b", "Milk #a", list: "b"),
        Phrase("Milk !1", "Milk", priority: .high),
        Phrase("Milk !2", "Milk", priority: .medium),
        Phrase("Milk !3", "Milk", priority: .low),
        Phrase("Milk !HIGH", "Milk", priority: .high),
        Phrase("Milk !med", "Milk", priority: .medium),
        Phrase("Milk !low", "Milk", priority: .low),
    ])
    func listsAndPriorities(phrase: Phrase) {
        expect(phrase, parse(phrase.text))
    }

    @Test(arguments: [
        "Buy milk", "Fix #42", "Milk !4", "Milk !", "Milk #", "Milk !!", "C# notes", "a@b.com",
        "Buy sun cream", "Cat sat down", "Wed Anna and Tom", "You may go", "March for climate",
        "Prepare Friday's demo", "Book from friday", "Closed until monday", "Gym every monday",
        "Recap last friday", "Finish before tomorrow", "Pay rent feb 30", "Pay rent dec 32", "Run 5 miles",
        "Meet at 4", "Watch 24:00", "Ratio 16:9", "Order 13pm", "Room 2026-13-40", "Stay in 2 hotels",
        "Wait in line", "Renew in 9999999999999999999 days", "next steps", "This is fine", "(tomorrow)",
        "tomorrow", "#personal", "!high", "tomorrow 4pm #personal !1", "in 2 weeks",
        "Next: plan", "10 of 12 done", "?!",
    ])
    func staysText(text: String) {
        let result = parse(text)
        #expect(result == CaptureResult(title: text))
    }

    @Test(arguments: ["", " ", "\n\t "])
    func emptyLines(text: String) {
        #expect(parse(text) == CaptureResult(title: ""))
    }

    @Test func chipsPointAtTheSourceText() {
        let text = "Call dentist by tmrw 4pm, #personal !high"
        let chips = parse(text).chips
        #expect(chips.map(\.kind) == [.date, .list, .priority])
        #expect(chips.map { String(text[$0.range]) } == ["by tmrw 4pm", "#personal", "!high"])
    }

    @Test func separateDayAndTimeAreTwoChips() {
        let text = "Tomorrow standup 9am"
        #expect(parse(text).chips.map { String(text[$0.range]) } == ["Tomorrow", "9am"])
    }

    @Test func tonightLateInTheEveningHasNoTime() {
        let result = parse("Call mom tonight", now: Self.date("2026-12-01 21:30"))
        #expect(result.due == DueDate(date: Self.date("2026-12-01"), hasTime: false))
    }

    @Test func daysSurviveClockChanges() {
        // Clocks go forward on March 14, 2027.
        let result = parse("Call mom tomorrow 9am", now: Self.date("2027-03-13 22:00"))
        #expect(result.due == DueDate(date: Self.date("2027-03-14 09:00"), hasTime: true))
    }

    @Test(arguments: [
        ("es_ES", "Llamar viernes", "2026-12-04"),
        ("de_DE", "Anrufen Freitag", "2026-12-04"),
        ("fr_FR", "Payer 4 décembre", "2026-12-04"),
        ("es_ES", "Llamar friday", "2026-12-04"),
    ])
    func readsNamesInTheLocalLanguage(locale: String, text: String, due: String) {
        #expect(parse(text, locale: locale).due == DueDate(date: Self.date(due), hasTime: false))
    }

    @Test func unknownListsStayText() {
        let lists = ["Today", "Release v0.3", "Personal"]
        #expect(parse("Sign build #rel", lists: lists).listToken == "rel")
        #expect(parse("Sign build #nope", lists: lists).title == "Sign build #nope")
    }

    @Test(arguments: [
        ("personal", 2), ("PERS", 2), ("rel", 1), ("releasev03", 1), ("list", 3), ("cafe", 4), ("nope", nil), (
            "-",
            nil
        ),
    ])
    func matchesLists(token: String, index: Int?) {
        let lists = ["Today", "Release v0.3", "Personal", "Shopping list", "Café"]
        #expect(ListMatcher.bestMatch(for: token, in: lists) == index)
    }

    @Test func exactListBeatsPrefix() {
        #expect(ListMatcher.bestMatch(for: "work", in: ["Workouts", "Work"]) == 1)
    }

    @Test(arguments: ["user", "mcp:ChatGPT"])
    func sourceRoundTrips(raw: String) {
        #expect(Item.Source(rawValue: raw)?.rawValue == raw)
    }

    @Test(arguments: ["", "mcp:", "other"])
    func unknownSources(raw: String) {
        #expect(Item.Source(rawValue: raw) == nil)
    }
}
