import Foundation

/// A piece of a capture line that became a date, list or priority.
public struct CaptureChip: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case date
        case list
        case priority
    }

    public var kind: Kind
    /// Where it is in the source text, including a leading "at", "on" or "by".
    public var range: Range<String.Index>
}

/// What a line typed into the capture field means.
public struct CaptureResult: Equatable, Sendable {
    /// The text without its chips.
    public var title: String
    public var due: DueDate?
    /// The word after `#`, as typed.
    public var listToken: String?
    public var priority: Priority = .none
    /// In the order they appear.
    public var chips: [CaptureChip] = []
}

/// Turns "Call dentist tmrw 4pm #personal !high" into a title plus a date, list and priority.
///
/// It never fails. Anything it isn't sure about stays in the title, and so does the whole
/// line when nothing but chips would be left. When a line has two dates, the last one counts,
/// because people type the title first: "Email Monday report tomorrow" is due tomorrow.
public enum CaptureParser {
    /// - Parameters:
    ///   - lists: titles of the existing lists. When given, a `#token` that matches none of
    ///     them (see `ListMatcher`) stays text.
    public static func parse(
        _ text: String,
        now: Date,
        calendar: Calendar,
        locale: Locale,
        lists: [String]? = nil
    ) -> CaptureResult {
        let tokens = CaptureToken.tokenize(text)
        let scanner = CaptureDateScanner(tokens: tokens, now: now, calendar: calendar, locale: locale)
        let when = scanner.scan()

        var result = CaptureResult(title: "", due: when.due)
        result.chips = when.ranges.map { .init(kind: .date, range: $0) }

        if let token = tokens.last(where: { isList($0, in: lists) }) {
            result.listToken = String(token.text.dropFirst())
            result.chips.append(.init(kind: .list, range: token.range))
        }
        for token in tokens.reversed() {
            if let priority = priorities[token.word] {
                result.priority = priority
                result.chips.append(.init(kind: .priority, range: token.range))
                break
            }
        }
        result.chips.sort { $0.range.lowerBound < $1.range.lowerBound }

        result.title = title(of: text, without: result.chips.map(\.range))
        guard result.title.contains(where: { $0.isLetter || $0.isNumber || $0.isSymbol }) else {
            return CaptureResult(title: text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result
    }

    /// `!1` is the most important, as in most to-do apps.
    private static let priorities: [String: Priority] = [
        "!high": .high, "!1": .high,
        "!medium": .medium, "!med": .medium, "!2": .medium,
        "!low": .low, "!3": .low,
    ]

    /// `#personal`, but not `#42`, which is usually a ticket.
    private static func isList(_ token: CaptureToken, in lists: [String]?) -> Bool {
        guard token.text.hasPrefix("#") else { return false }
        let name = token.text.dropFirst()
        guard name.contains(where: \.isLetter),
              name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
        else { return false }
        guard let lists else { return true }
        return ListMatcher.bestMatch(for: String(name), in: lists) != nil
    }

    /// Cuts `ranges` (in order, not overlapping) out of `text` and closes the gaps.
    private static func title(of text: String, without ranges: [Range<String.Index>]) -> String {
        var title = ""
        var start = text.startIndex
        for end in ranges.map(\.lowerBound) + [text.endIndex] {
            let piece = text[start ..< end].trimmingCharacters(in: .whitespacesAndNewlines)
            if let first = piece.first {
                let joinsWord = !title.isEmpty && !CaptureToken.trailingPunctuation.contains(first)
                title += (joinsWord ? " " : "") + piece
            }
            if let range = ranges.first(where: { $0.lowerBound == end }) {
                start = range.upperBound
            }
        }
        // "Call mom, tomorrow" leaves "Call mom,"; "tomorrow: call mom" leaves ": call mom".
        let separators = CharacterSet(charactersIn: ",;:").union(.whitespaces)
        return ranges.isEmpty ? title : title.trimmingCharacters(in: separators)
    }
}

/// A word of the source text, without the punctuation after it.
struct CaptureToken {
    static let trailingPunctuation: Set<Character> = [",", ".", ";", ":", "!", "?"]

    let text: Substring
    /// Lowercased and without accents, for matching.
    let word: String
    let hasTrailingPunctuation: Bool

    var range: Range<String.Index> {
        text.startIndex ..< text.endIndex
    }

    static func tokenize(_ text: String) -> [CaptureToken] {
        text.split(whereSeparator: \.isWhitespace).map { raw in
            var core = raw
            // The period in "4 p.m." is part of the word.
            let isMeridiem = ["a.m.", "p.m."].contains { raw.lowercased().hasSuffix($0) }
            while !isMeridiem, core.count > 1, let last = core.last, trailingPunctuation.contains(last) {
                core.removeLast()
            }
            return CaptureToken(
                text: core,
                word: fold(String(core)),
                hasTrailingPunctuation: core.endIndex != raw.endIndex
            )
        }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
}
