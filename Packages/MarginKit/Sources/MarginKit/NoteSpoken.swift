import Foundation

/// A note's text as VoiceOver should read it: the Markdown that's drawn as styling is spoken
/// as words or left silent. The result is exactly as long, character for character, so the
/// text view's line and word ranges still point at the same places.
public enum NoteSpoken {
    public static func text(_ text: String) -> String {
        let spoken = NSMutableString(string: text)
        let string = text as NSString
        string.enumerateSubstrings(
            in: NSRange(location: 0, length: string.length),
            options: [.byLines, .substringNotRequired]
        ) { _, range, _, _ in
            speakLine(range, of: string, into: spoken)
        }
        for todo in NoteText.todoLines(in: text) {
            blank(todo.marker, in: spoken)
        }
        for match in markdownLinks(in: text) {
            // `[words](url)`: only the words.
            blank(NSRange(location: match.range.location, length: 1), in: spoken)
            let words = match.range(at: 1)
            blank(NSRange(location: words.upperBound, length: match.range.upperBound - words.upperBound), in: spoken)
        }
        return spoken as String
    }

    private static func speakLine(_ range: NSRange, of string: NSString, into spoken: NSMutableString) {
        let line = string.substring(with: range)
        let indent = line.prefix { $0 == " " }.count
        let rest = line.dropFirst(indent)
        let start = range.location + indent
        if NoteTable.isDivider(line) {
            blank(range, in: spoken)
            return
        }
        if NoteTable.isRow(line) {
            // Pipes between cells pause; the outer ones say nothing.
            let content = line as NSString
            var bars: [Int] = []
            for index in 0 ..< content.length where content.character(at: index) == 0x7C {
                bars.append(index)
            }
            for (number, bar) in bars.enumerated() {
                let isEdge = number == 0 || number == bars.count - 1
                spoken.replaceCharacters(
                    in: NSRange(location: range.location + bar, length: 1),
                    with: isEdge ? " " : ","
                )
            }
            return
        }
        let replacements: [(String, String)] = [
            ("- [ ] ", "To do "), ("* [ ] ", "To do "),
            ("- [x] ", "Done, "), ("- [X] ", "Done, "), ("* [x] ", "Done, "), ("* [X] ", "Done, "),
            ("### ", "    "), ("## ", "   "), ("# ", "  "),
            ("- ", "• "), ("* ", "• "),
        ]
        for (marker, words) in replacements where rest.hasPrefix(marker) {
            spoken.replaceCharacters(in: NSRange(location: start, length: (marker as NSString).length), with: words)
            return
        }
    }

    private static func blank(_ range: NSRange, in spoken: NSMutableString) {
        guard range.length > 0, range.upperBound <= spoken.length else { return }
        spoken.replaceCharacters(in: range, with: String(repeating: " ", count: range.length))
    }

    private static let linkPattern = try? NSRegularExpression(pattern: #"\[([^\[\]]+)\]\((?:https?|mailto):[^)\s]+\)"#)

    private static func markdownLinks(in text: String) -> [NSTextCheckingResult] {
        linkPattern?.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)) ?? []
    }
}
