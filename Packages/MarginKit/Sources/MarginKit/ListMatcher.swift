import Foundation

/// Finds the list a typed `#token` means: "#rel" finds "Release v0.3".
public enum ListMatcher {
    /// Index of the best match in `titles`, or nil. Exact beats prefix, prefix beats the start
    /// of a later word, and ties go to the earlier list. Ignores case, accents, spaces and
    /// punctuation.
    public static func bestMatch(for token: String, in titles: [String]) -> Int? {
        normalized(token).isEmpty ? nil : ranked(for: token, in: titles).first
    }

    /// Indexes of every title `token` matches, best first. An empty token matches them all,
    /// in order.
    public static func ranked(for token: String, in titles: [String]) -> [Int] {
        let wanted = normalized(token)
        guard !wanted.isEmpty else { return Array(titles.indices) }
        let scored = titles.enumerated().compactMap { index, title in
            score(wanted, title).map { (index: index, score: $0) }
        }
        // Ties keep the lists' order.
        return scored.sorted { ($0.score, $0.index) < ($1.score, $1.index) }.map(\.index)
    }

    /// How to type `title` after `#` so it's read as one word that finds it again:
    /// "Release v0.3" is `#Releasev03`.
    public static func token(for title: String) -> String {
        title.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }

    /// Lower is better; nil means no match.
    private static func score(_ wanted: String, _ title: String) -> Int? {
        let whole = normalized(title)
        if whole == wanted {
            return 0
        }
        if whole.hasPrefix(wanted) {
            return 1
        }
        let words = title.split(whereSeparator: \.isWhitespace)
        let startsLaterWord = words.indices.dropFirst().contains { start in
            normalized(words[start...].joined()).hasPrefix(wanted)
        }
        return startsLaterWord ? 2 : nil
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }
}
