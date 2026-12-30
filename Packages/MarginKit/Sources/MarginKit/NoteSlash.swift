import Foundation

/// The `/` menu in a note (GGS-184): typed at the start of a line, it lists what the line can
/// become, filtered by what follows the `/`.
public enum NoteSlash {
    public struct Item: Hashable, Sendable, Identifiable {
        public var id: String {
            title
        }

        public let title: String
        /// Other words that find it.
        public let keywords: [String]
        /// What replaces the `/word`.
        public let markdown: String
        /// Where the caret goes in `markdown`, counted from its start; its end when nil.
        public let caret: Int?
        /// A short example shown beside the title.
        public let hint: String

        init(_ title: String, _ keywords: [String], _ markdown: String, caret: Int? = nil, hint: String) {
            self.title = title
            self.keywords = keywords
            self.markdown = markdown
            self.caret = caret
            self.hint = hint
        }
    }

    public static let items: [Item] = [
        Item("Heading", ["h1", "title", "big"], "# ", hint: "#"),
        Item("Subheading", ["h2", "section"], "## ", hint: "##"),
        Item("Small heading", ["h3"], "### ", hint: "###"),
        Item("Bullet", ["list", "dash", "ul"], "- ", hint: "-"),
        Item("Numbered", ["number", "ordered", "ol", "1"], "1. ", hint: "1."),
        Item("Checkbox", ["todo", "to-do", "task", "check", "box"], "- [ ] ", hint: "[ ]"),
        Item("Link to a note", ["note", "wiki", "[["], "[[", hint: "[["),
        Item("Table", ["grid", "columns", "rows"], "|  |  |\n| --- | --- |\n|  |  |", caret: 2, hint: "| |"),
    ]

    /// The `/word` being typed at the start of the line before `caret`: after any indent, with
    /// only letters and digits after the `/`. A `/` mid-line (and/or, 3/4) is never it.
    public static func open(in text: String, caret: Int) -> (query: String, start: Int)? {
        let string = text as NSString
        guard caret >= 1, caret <= string.length else { return nil }
        let line = string.lineRange(for: NSRange(location: caret - 1, length: 0))
        let before = string.substring(with: NSRange(location: line.location, length: caret - line.location))
        let indent = before.prefix { $0 == " " }.count
        let rest = before.dropFirst(indent)
        guard rest.first == "/" else { return nil }
        let query = String(rest.dropFirst())
        guard query.count <= 20, query.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { return nil }
        // Nothing after the caret on the line either, or it's not a fresh line.
        let after = string.substring(with: NSRange(location: caret, length: line.upperBound - caret))
        guard after.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (query, line.location + indent)
    }

    /// The items for `query`: titles starting with it first, then any word or keyword that does.
    public static func matches(_ query: String, includingTables: Bool = true) -> [Item] {
        let pool = includingTables ? items : items.filter { $0.title != "Table" }
        let query = query.lowercased()
        guard !query.isEmpty else { return pool }
        let starts = pool.filter { $0.title.lowercased().hasPrefix(query) }
        let others = pool.filter { item in
            !starts.contains(item) && (item.title.lowercased().split(separator: " ").contains { $0.hasPrefix(query) }
                || item.keywords.contains { $0.hasPrefix(query) })
        }
        return starts + others
    }
}
