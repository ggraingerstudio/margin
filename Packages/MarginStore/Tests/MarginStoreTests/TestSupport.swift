import Foundation
import GRDB
import MarginKit
@testable import MarginStore

/// Whole seconds, so dates come back from the database exactly equal. Noon UTC, a Wednesday.
let testNow = Date(timeIntervalSince1970: 1_796_817_600)

let utcCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}()

func makeItem(_ text: String, in list: UUID = TaskList.todayID, key: String = "a0", due: Date? = nil) -> Item {
    Item(
        listID: list,
        text: text,
        sortKey: key,
        due: due.map { DueDate(date: $0, hasTime: true) },
        record: RecordInfo(createdAt: testNow)
    )
}

func makeNote(_ title: String, _ body: String = "", pinned: Bool = false, key: String = "a0", age: Double = 0) -> Note {
    Note(
        title: title,
        body: body,
        isPinned: pinned,
        sortKey: key,
        record: RecordInfo(createdAt: testNow.addingTimeInterval(-age))
    )
}

func makeList(_ title: String, key: String = "a1") -> TaskList {
    TaskList(title: title, sortKey: key, record: RecordInfo(createdAt: testNow))
}

/// Runs `body` with a database file in its own temporary folder.
func withTemporaryDatabase(_ body: (URL) async throws -> Void) async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("MarginTests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    try await body(folder.appendingPathComponent("Margin/margin.sqlite"))
}
