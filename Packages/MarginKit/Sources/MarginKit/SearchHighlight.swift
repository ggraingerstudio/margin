import Foundation

/// Where a search's words show up in a result, to highlight them (Figma N3.1 51:6592).
/// Matches the way the search does: each word may be the start of one, ignoring case and accents.
public enum SearchHighlight {
    public static func ranges(of query: String, in text: String) -> [Range<String.Index>] {
        let words = query.split(whereSeparator: { $0.isWhitespace || $0 == "#" }).map(String.init)
        var found: [Range<String.Index>] = []
        for word in words {
            var start = text.startIndex
            while start < text.endIndex,
                  let range = text.range(
                      of: word, options: [.caseInsensitive, .diacriticInsensitive], range: start ..< text.endIndex
                  )
            {
                if range.lowerBound == text.startIndex || !text[text.index(before: range.lowerBound)].isLetter {
                    found.append(range)
                }
                start = range.upperBound
            }
        }
        return merged(found)
    }

    /// Overlapping ranges become one, in order.
    private static func merged(_ ranges: [Range<String.Index>]) -> [Range<String.Index>] {
        var result: [Range<String.Index>] = []
        for range in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = result.last, range.lowerBound <= last.upperBound {
                result[result.count - 1] = last.lowerBound ..< max(last.upperBound, range.upperBound)
            } else {
                result.append(range)
            }
        }
        return result
    }
}
