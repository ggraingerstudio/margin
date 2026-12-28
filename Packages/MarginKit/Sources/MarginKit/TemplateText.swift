import Foundation

/// Templates for lists (GGS-124): an outline you stamp into a list by typing its `/command` in
/// "Add a task". Lines may end in a date relative to the day it's stamped: `+2d`, `+1w`,
/// `today`, `tomorrow`. A line starting `## ` is a section.
public enum TemplateText {
    /// Two spaces per level, like the outline's own paste.
    static let step = 2

    /// An outline, one line per row, as typed or pasted.
    public static func lines(from text: String) -> [Template.Line] {
        var roots: [Template.Line] = []
        var path: [Int] = [] // indexes down to the last line at each level
        for raw in text.components(separatedBy: .newlines) {
            let indent = raw.prefix { $0 == " " || $0 == "\t" }
                .reduce(0) { $0 + ($1 == "\t" ? step : 1) }
            var body = raw.trimmingCharacters(in: .whitespaces)
            guard !body.isEmpty else { continue }
            var kind = Item.Kind.task
            if body.hasPrefix("## ") {
                kind = .section
                body = String(body.dropFirst(3))
            }
            for marker in ["- [ ] ", "- ", "* ", "• "] where body.hasPrefix(marker) {
                body = String(body.dropFirst(marker.count))
                break
            }
            let (text, due) = splitDue(body.trimmingCharacters(in: .whitespaces))
            let line = Template.Line(kind: kind, text: text, relativeDue: due)
            let level = kind == .section ? 0 : min(indent / step, path.count)
            path = Array(path.prefix(level))
            insert(line, at: path, into: &roots)
            path.append(childCount(at: path, in: roots) - 1)
        }
        return roots
    }

    /// A list's rows as a template: every line comes back open, and due dates become days
    /// from `now`.
    public static func lines(from rows: [OutlineRow], now: Date, calendar: Calendar) -> [Template.Line] {
        var roots: [Template.Line] = []
        var path: [Int] = []
        for row in rows {
            let line = Template.Line(
                kind: row.item.kind,
                text: row.item.text,
                relativeDue: relative(row.item.due, from: now, calendar: calendar)
            )
            let level = min(row.depth, path.count)
            path = Array(path.prefix(level))
            insert(line, at: path, into: &roots)
            path.append(childCount(at: path, in: roots) - 1)
        }
        return roots
    }

    /// The outline back as text, for showing or editing.
    public static func text(of lines: [Template.Line], depth: Int = 0) -> String {
        lines.map { line in
            let pad = String(repeating: " ", count: depth * step)
            let head = line.kind == .section ? "## " : ""
            let due = line.relativeDue.map { " " + $0 } ?? ""
            let own = pad + head + line.text + due
            return line.children.isEmpty ? own : own + "\n" + text(of: line.children, depth: depth + 1)
        }.joined(separator: "\n")
    }

    /// How many rows it adds.
    public static func count(_ lines: [Template.Line]) -> Int {
        lines.reduce(0) { $0 + 1 + count($1.children) }
    }

    /// `+2d` and friends, from the day it's stamped. Nil when it isn't one.
    public static func due(_ relative: String, from now: Date, calendar: Calendar) -> DueDate? {
        let token = relative.lowercased()
        let today = calendar.startOfDay(for: now)
        let days: Int
        switch token {
        case "today": days = 0
        case "tomorrow": days = 1
        default:
            guard token.hasPrefix("+"), let unit = token.last, let amount = Int(token.dropFirst().dropLast()),
                  amount >= 0, amount <= 366
            else { return nil }
            switch unit {
            case "d": days = amount
            case "w": days = amount * 7
            default: return nil
            }
        }
        guard let date = calendar.date(byAdding: .day, value: days, to: today) else { return nil }
        return DueDate(date: date, hasTime: false)
    }

    /// The other way, for "Save as template": a due date as days from `now`, or nil when it's
    /// past or has none.
    public static func relative(_ due: DueDate?, from now: Date, calendar: Calendar) -> String? {
        guard let due else { return nil }
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due.date)
        ).day ?? 0
        switch days {
        case ..<0: return nil
        case 0: return "today"
        case 1: return "tomorrow"
        default: return days % 7 == 0 ? "+\(days / 7)w" : "+\(days)d"
        }
    }

    /// A command from a name: "Weekly review" → `/weekly-review`.
    public static func command(for name: String) -> String {
        let words = name.lowercased().split { !$0.isLetter && !$0.isNumber }
        return "/" + (words.isEmpty ? "template" : words.joined(separator: "-"))
    }

    /// The templates for what's typed in "Add a task": it starts with `/`, and the rest is
    /// in a template's command or name. Nil when it doesn't start with `/`.
    public static func matches(_ typed: String, in templates: [Template]) -> [Template]? {
        guard typed.hasPrefix("/"), !typed.contains(" ") || typed.count < 3 else { return nil }
        let query = typed.dropFirst().lowercased().trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return templates }
        let starts = templates.filter { $0.command.dropFirst().lowercased().hasPrefix(query) }
        let rest = templates.filter { template in
            !starts.contains(template) && template.name.lowercased().split(separator: " ")
                .contains { $0.hasPrefix(query) }
        }
        return starts + rest
    }

    /// The two a new Mac starts with.
    public static let starters: [(name: String, body: String)] = [
        ("Weekly review", """
        Clear the inbox today
        Look over last week
          What got done
          What slipped
        Plan next week today
        Pick three things that matter tomorrow
        """),
        ("Trip packing", """
        ## Before
        Book the ride to the airport +5d
        Check in online +6d
        ## Pack
        Passport and wallet
        Chargers
        Clothes
          Something warm
        Toiletries
        """),
    ]

    // MARK: - Private

    private static func splitDue(_ text: String) -> (String, String?) {
        guard let space = text.lastIndex(of: " ") else { return (text, nil) }
        let last = String(text[text.index(after: space)...])
        guard due(last, from: Date(timeIntervalSince1970: 0), calendar: Calendar(identifier: .gregorian)) != nil
        else { return (text, nil) }
        return (String(text[..<space]), last.lowercased())
    }

    private static func insert(_ line: Template.Line, at path: [Int], into lines: inout [Template.Line]) {
        guard let first = path.first else {
            lines.append(line)
            return
        }
        insert(line, at: Array(path.dropFirst()), into: &lines[first].children)
    }

    private static func childCount(at path: [Int], in lines: [Template.Line]) -> Int {
        guard let first = path.first else { return lines.count }
        return childCount(at: Array(path.dropFirst()), in: lines[first].children)
    }
}
