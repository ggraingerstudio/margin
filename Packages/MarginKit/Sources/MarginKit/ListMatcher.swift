import Foundation

/// Finds the list a typed `#token` means: "#rel" finds "Release v0.3".
public enum ListMatcher {
    /// Index of the best match in `titles`, or nil. Exact beats prefix, prefix beats the start
    /// of a later word, and ties go to the earlier list. Ignores case, accents, spaces and
    /// punctuation.
    public static func bestMatch(for token: String, in titles: [String]) -> Int? {
        let wanted = normalized(token)
        guard !wanted.isEmpty else { return nil }
        var best: (index: Int, score: Int)?
        for (index, title) in titles.enumerated() {
            if let score = score(wanted, title), score < best?.score ?? Int.max {
                best = (index, score)
            }
        }
        return best?.index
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
