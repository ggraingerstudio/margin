import Foundation

/// The motion frames in Figma (41:2431) as data. The tests check each one, and debug builds
/// can play them in the notch.
public struct DotFrame: Identifiable, Sendable {
    public let id: String
    public let title: String
    /// Each state the dots go through, starting with the one before the change.
    public let steps: [DotState]

    /// Tasks are digits in Up next order. The first five get dots.
    public static let all: [DotFrame] = [
        DotFrame("A", "Complete the next task", "123456", "23456", done: "1"),
        DotFrame("B", "Complete an overdue task", "123456", "23456", done: "1", redBefore: "1"),
        DotFrame("C", "Complete a task further down", "123456", "12456", done: "3", redBefore: "1", red: "1"),
        DotFrame("D", "A task becomes overdue", "12345", "12345", red: "4"),
        DotFrame("E", "A new task lands in the top 5", "12345", "126345", redBefore: "1", red: "1"),
        DotFrame("F", "Skip a task", "123456", "13456"),
        DotFrame("G", "Fewer than 5 left", "123", "23", done: "1"),
        DotFrame("H", "Last task done", "1", "", done: "1"),
        DotFrame("I", "First task", "", "1"),
        DotFrame(id: "J", title: "Filling in, 1 to 5", steps: (1 ... 5).map { state(String("12345".prefix($0))) }),
        DotFrame("K", "Next task turns overdue", "12345", "12345", red: "1"),
        DotFrame("L", "A different task becomes next", "12345", "14235", redBefore: "1", red: "1"),
        DotFrame("M", "Overdue cleared", "12345", "23145", redBefore: "1"),
    ]

    init(id: String, title: String, steps: [DotState]) {
        self.id = id
        self.title = title
        self.steps = steps
    }

    private init(
        _ id: String,
        _ title: String,
        _ before: String,
        _ after: String,
        done: String = "",
        redBefore: String = "",
        red: String = ""
    ) {
        self.init(id: id, title: title, steps: [
            Self.state(before, red: redBefore),
            Self.state(after, red: red, done: done),
        ])
    }

    /// The same id every time for a task's digit.
    static func taskID(_ digit: Character) -> UUID {
        UUID(uuidString: "00000000-0000-0000-0000-00000000000\(digit)") ?? UUID()
    }

    private static func state(_ tasks: String, red: String = "", done: String = "") -> DotState {
        let now = Date(timeIntervalSince1970: 1_796_817_600)
        let items = tasks.map { digit in
            Item(
                id: taskID(digit),
                listID: TaskList.todayID,
                text: "Task \(digit)",
                sortKey: SortKey.first,
                due: red.contains(digit) ? DueDate(date: now.addingTimeInterval(-60), hasTime: true) : nil,
                record: RecordInfo(createdAt: now)
            )
        }
        return DotState(upNext: items, done: Set(done.map(taskID)), now: now, calendar: .current)
    }
}
