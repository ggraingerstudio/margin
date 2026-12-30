import Foundation
import Testing
@testable import MarginKit

struct TemplateTextTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    @Test func readsNestingSectionsAndDates() {
        let lines = TemplateText.lines(from: "## Before\nBook ride +5d\n  Confirm tomorrow\nPack\n")
        #expect(lines.count == 3)
        #expect(lines[0].kind == .section)
        #expect(lines[1].text == "Book ride")
        #expect(lines[1].relativeDue == "+5d")
        #expect(lines[1].children.first?.text == "Confirm")
        #expect(lines[1].children.first?.relativeDue == "tomorrow")
        #expect(TemplateText.count(lines) == 4)
        #expect(TemplateText.lines(from: TemplateText.text(of: lines)) == lines)
    }

    @Test func worksOutDatesFromTheDayItsStamped() {
        let now = Date(timeIntervalSince1970: 86400 * 10 + 3600)
        let start = calendar.startOfDay(for: now)
        #expect(TemplateText.due("+2d", from: now, calendar: calendar)?.date == start.addingTimeInterval(86400 * 2))
        #expect(TemplateText.due("+1w", from: now, calendar: calendar)?.date == start.addingTimeInterval(86400 * 7))
        #expect(TemplateText.due("soon", from: now, calendar: calendar) == nil)
        let due = DueDate(date: start.addingTimeInterval(86400 * 14), hasTime: false)
        #expect(TemplateText.relative(due, from: now, calendar: calendar) == "+2w")
    }

    @Test func matchesCommandsAndNames() {
        let record = RecordInfo(createdAt: Date())
        let weekly = Template(name: "Weekly review", command: "/weekly-review", body: [], record: record)
        let trip = Template(name: "Trip packing", command: "/trip", body: [], record: record)
        #expect(TemplateText.matches("/", in: [weekly, trip])?.count == 2)
        #expect(TemplateText.matches("/tr", in: [weekly, trip]) == [trip])
        #expect(TemplateText.matches("/rev", in: [weekly, trip]) == [weekly])
        #expect(TemplateText.matches("milk", in: [weekly, trip]) == nil)
        #expect(TemplateText.command(for: "Weekly review!") == "/weekly-review")
    }
}
