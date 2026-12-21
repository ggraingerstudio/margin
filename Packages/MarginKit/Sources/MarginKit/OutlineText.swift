import Foundation

/// Reads an outline from plain text or Markdown: indented lines, bullets, checkboxes and
/// headings.
public enum OutlineText {
    public struct Line: Hashable, Sendable {
        public var text: String
        public var depth: Int
        public var kind: Item.Kind
        public var state: Item.State

        public init(_ text: String, depth: Int = 0, kind: Item.Kind = .task, state: Item.State = .open) {
            self.text = text
            self.depth = depth
            self.kind = kind
            self.state = state
        }
    }

    /// The title if `line` starts a section: "## Produce" gives "Produce".
    public static func sectionTitle(_ line: String) -> String? {
        let hashes = line.prefix { $0 == "#" }
        guard (1 ... 6).contains(hashes.count), line.dropFirst(hashes.count).first?.isWhitespace == true else {
            return nil
        }
        let title = line.dropFirst(hashes.count).trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : title
    }

    /// Every line that isn't blank. Lines after a heading go under it.
    public static func lines(in text: String) -> [Line] {
        var lines: [Line] = []
        var indents: [Int] = []
        var base = 0
        for raw in text.split(whereSeparator: \.isNewline) {
            let content = raw.trimmingCharacters(in: .whitespaces)
            guard !content.isEmpty else { continue }
            if let title = sectionTitle(content) {
                lines.append(Line(title, kind: .section))
                indents = []
                base = 1
                continue
            }
            let indent = raw.prefix(while: \.isWhitespace).reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
            while let last = indents.last, last >= indent {
                indents.removeLast()
            }
            let (text, state) = task(content)
            if !text.isEmpty {
                lines.append(Line(text, depth: base + indents.count, state: state))
                indents.append(indent)
            }
        }
        return lines
    }

    /// Takes off a bullet or number, then a checkbox.
    private static func task(_ line: String) -> (text: String, state: Item.State) {
        var rest = Substring(line)
        if let bullet = rest.firstMatch(of: /^(?:[-*+•–]|\d{1,3}[.)])(?:\s+|$)/) {
            rest = rest[bullet.range.upperBound...]
        }
        var state = Item.State.open
        if let box = rest.firstMatch(of: /^\[([ xX\-])\](?:\s+|$)/) {
            state = box.1 == " " ? .open : box.1 == "-" ? .skipped : .done
            rest = rest[box.range.upperBound...]
        }
        return (rest.trimmingCharacters(in: .whitespaces), state)
    }
}
