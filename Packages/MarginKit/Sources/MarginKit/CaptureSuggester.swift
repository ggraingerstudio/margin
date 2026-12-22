import Foundation

/// What Home's capture field makes: a to-do, or a note.
public enum CaptureMode: String, CaseIterable, Sendable {
    case todo
    case note

    /// How it's typed to switch to it: `/t`, `/n`.
    public var command: String {
        self == .todo ? "/t" : "/n"
    }

    /// What its suggestion says it does.
    public var summary: String {
        self == .todo ? "Add a to-do" : "Write a note"
    }

    /// The words after `/` that switch to it, short first.
    var names: [String] {
        self == .todo ? ["t", "todo", "task"] : ["n", "note"]
    }
}

/// A way to finish the word being typed in the capture field.
public struct CaptureSuggestion: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        /// Switches the field to making this.
        case mode(CaptureMode)
        /// Puts this in place of the word.
        case insert(String)
    }

    /// As it's typed: `/n`, `!high`, `#Groceries`.
    public var label: String
    /// What it does: "Write a note", "High priority", the list's name.
    public var detail: String
    public var action: Action

    public init(label: String, detail: String, action: Action) {
        self.label = label
        self.detail = detail
        self.action = action
    }
}

/// The suggestions for the word at the end of the field.
public struct CaptureSuggestions: Equatable, Sendable {
    /// The word they'd replace.
    public var range: Range<String.Index>
    public var items: [CaptureSuggestion]
}

/// Suggests commands after `/`, priorities after `!` and lists after `#`, for the word being
/// typed at the end of the field.
public enum CaptureSuggester {
    public static let limit = 5

    /// None once a space follows the word, when nothing matches, or when the word is already
    /// exactly the one thing it could be. Priorities and lists are only for to-dos.
    public static func suggestions(for text: String, mode: CaptureMode, lists: [String]) -> CaptureSuggestions? {
        guard let range = lastWord(in: text) else { return nil }
        let word = text[range]
        let rest = String(word.dropFirst())
        var items: [CaptureSuggestion]
        switch word.first {
        case "/": items = commands(matching: CaptureToken.fold(rest), mode: mode)
        case "!" where mode == .todo: items = priorities(matching: CaptureToken.fold(rest))
        case "#" where mode == .todo: items = Self.lists(matching: rest, in: lists)
        default: return nil
        }
        // A finished `!high` or `#Groceries` is already a chip; there's nothing to pick.
        items.removeAll { item in
            if case .insert = item.action {
                return item.label.compare(word, options: .caseInsensitive) == .orderedSame
            }
            return false
        }
        return items.isEmpty ? nil : CaptureSuggestions(range: range, items: Array(items.prefix(limit)))
    }

    /// `/n` or `/t` typed as a whole word with a space after it, which switches the field.
    /// The range covers the word and that space.
    public static func typedCommand(in text: String) -> (mode: CaptureMode, range: Range<String.Index>)? {
        var start = text.startIndex
        while start < text.endIndex {
            guard let wordStart = text[start...].firstIndex(where: { !$0.isWhitespace }) else { return nil }
            let wordEnd = text[wordStart...].firstIndex(where: \.isWhitespace) ?? text.endIndex
            let word = text[wordStart ..< wordEnd]
            if wordEnd < text.endIndex, word.first == "/",
               let mode = CaptureMode.allCases
                   .first(where: { $0.names.contains(CaptureToken.fold(String(word.dropFirst()))) })
            {
                return (mode, wordStart ..< text.index(after: wordEnd))
            }
            start = wordEnd
        }
        return nil
    }

    /// `text` once `item` is picked: the word replaced by what it inserts and a space, or gone
    /// when it switches the field.
    public static func apply(_ item: CaptureSuggestion, to text: String, at range: Range<String.Index>) -> String {
        var result = text
        switch item.action {
        case let .insert(word):
            result.replaceSubrange(range, with: word + " ")
        case .mode:
            result.removeSubrange(range)
            result = result.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
            if !result.isEmpty {
                result += " "
            }
        }
        return result
    }

    // MARK: - Private

    /// The run of non-space characters the text ends with.
    private static func lastWord(in text: String) -> Range<String.Index>? {
        guard let last = text.last, !last.isWhitespace else { return nil }
        let start = text.lastIndex(where: \.isWhitespace).map(text.index(after:)) ?? text.startIndex
        return start ..< text.endIndex
    }

    /// The mode it isn't in comes first, since that's the one worth switching to.
    private static func commands(matching rest: String, mode: CaptureMode) -> [CaptureSuggestion] {
        let order: [CaptureMode] = mode == .todo ? [.note, .todo] : [.todo, .note]
        return order
            .filter { candidate in candidate.names.contains { $0.hasPrefix(rest) } }
            .map { CaptureSuggestion(label: $0.command, detail: $0.summary, action: .mode($0)) }
    }

    /// `!1` is the most important, as in the parser.
    private static let priorityNames: [(word: String, digit: String)] = [
        ("high", "1"),
        ("medium", "2"),
        ("low", "3"),
    ]

    private static func priorities(matching rest: String) -> [CaptureSuggestion] {
        priorityNames
            .filter { $0.word.hasPrefix(rest) || $0.digit == rest }
            .map { name in
                CaptureSuggestion(
                    label: "!" + name.word,
                    detail: "\(name.word.capitalized) priority",
                    action: .insert("!" + name.word)
                )
            }
    }

    /// `#42` is usually a ticket, so digits alone suggest nothing.
    private static func lists(matching rest: String, in titles: [String]) -> [CaptureSuggestion] {
        guard rest.isEmpty || rest.contains(where: \.isLetter) else { return [] }
        return ListMatcher.ranked(for: rest, in: titles).compactMap { index in
            let token = ListMatcher.token(for: titles[index])
            guard token.contains(where: \.isLetter) else { return nil }
            return CaptureSuggestion(label: "#" + token, detail: titles[index], action: .insert("#" + token))
        }
    }
}
