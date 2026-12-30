#if canImport(AppKit)
    import AppKit

    /// Text pasted from the web, Apple Notes or Docs, as Markdown a note can hold (GGS-183):
    /// headings, bullet and numbered lists, and links keep their shape. Bold and italic become
    /// plain words until notes draw them (GGS-182).
    public enum RichPaste {
        /// Reads the pasteboard's HTML or RTF. Nil when it only has plain text, or nothing.
        @MainActor
        public static func markdown(from pasteboard: NSPasteboard) -> String? {
            let text: NSAttributedString? = if let html = pasteboard.data(forType: .html) {
                NSAttributedString(html: html, documentAttributes: nil)
            } else if let rtf = pasteboard.data(forType: .rtf) {
                NSAttributedString(rtf: rtf, documentAttributes: nil)
            } else {
                nil
            }
            return text.map(markdown(from:))
        }

        /// The Markdown for `text`, paragraph by paragraph.
        public static func markdown(from text: NSAttributedString) -> String {
            let string = text.string as NSString
            let body = bodySize(of: text)
            var lines: [String] = []
            string.enumerateSubstrings(
                in: NSRange(location: 0, length: string.length),
                options: [.byParagraphs, .substringNotRequired]
            ) { _, range, _, _ in
                lines.append(line(text, range, body: body))
            }
            // No more than one empty line in a row, and none at the ends.
            var tidy: [String] = []
            for line in lines where !(line.isEmpty && (tidy.last?.isEmpty ?? true)) {
                tidy.append(line)
            }
            while tidy.last?.isEmpty == true {
                tidy.removeLast()
            }
            return tidy.joined(separator: "\n")
        }

        private static func line(_ text: NSAttributedString, _ range: NSRange, body: CGFloat) -> String {
            guard range.length > 0 else { return "" }
            let style = text.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle
            var words = inline(text, range)
            // Lists from HTML carry their marker as text, "\t•\t" or "\t1.\t", ahead of the words.
            if let lists = style?.textLists, let list = lists.last {
                words = words.replacingOccurrences(of: #"^\t?[^\t]*\t"#, with: "", options: .regularExpression)
                let indent = String(repeating: " ", count: NoteLists.step * (lists.count - 1))
                let numbered = list.markerFormat.rawValue.contains("decimal")
                let marker = numbered ? "\(list.startingItemNumber + itemIndex(text, range, list)). " : "- "
                return indent + marker + words.trimmingCharacters(in: .whitespaces)
            }
            let trimmed = words.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return "" }
            if let level = headingLevel(text, range, body: body) {
                return String(repeating: "#", count: level) + " " + trimmed
            }
            return trimmed
        }

        /// The words in `range`, links written `[words](url)`.
        private static func inline(_ text: NSAttributedString, _ range: NSRange) -> String {
            var out = ""
            text.enumerateAttribute(.link, in: range) { value, part, _ in
                let words = (text.string as NSString).substring(with: part)
                    .replacingOccurrences(of: "\u{2028}", with: " ")
                let url = (value as? URL)?.absoluteString ?? (value as? String)
                if let url, url.hasPrefix("http") || url.hasPrefix("mailto:"),
                   !words.trimmingCharacters(in: .whitespaces).isEmpty
                {
                    out += words == url ? url : "[\(words.trimmingCharacters(in: .whitespaces))](\(url))"
                } else {
                    out += words
                }
            }
            return out
        }

        /// A line in bigger type than the body is a heading: much bigger `#`, bigger `##`, and
        /// a bold line a little bigger `###`.
        private static func headingLevel(_ text: NSAttributedString, _ range: NSRange, body: CGFloat) -> Int? {
            guard let font = text.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont
            else { return nil }
            let ratio = font.pointSize / max(body, 1)
            let isBold = font.fontDescriptor.symbolicTraits.contains(.bold)
            if ratio >= 1.5 {
                return 1
            }
            if ratio >= 1.2 {
                return 2
            }
            if ratio >= 1.05, isBold {
                return 3
            }
            return nil
        }

        /// The size most of the text is in.
        private static func bodySize(of text: NSAttributedString) -> CGFloat {
            var counts: [CGFloat: Int] = [:]
            text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { value, range, _ in
                if let font = value as? NSFont {
                    counts[font.pointSize, default: 0] += range.length
                }
            }
            return counts.max { $0.value < $1.value }?.key ?? 12
        }

        /// Which item of `list` the paragraph at `range` is, counting back to the list's start.
        private static func itemIndex(_ text: NSAttributedString, _ range: NSRange, _ list: NSTextList) -> Int {
            var index = 0
            var location = range.location
            let string = text.string as NSString
            while location > 0 {
                let previous = string.paragraphRange(for: NSRange(location: location - 1, length: 0))
                let style = text.attribute(
                    .paragraphStyle,
                    at: previous.location,
                    effectiveRange: nil
                ) as? NSParagraphStyle
                guard let lists = style?.textLists, lists.contains(list) else { break }
                if lists.last == list {
                    index += 1
                }
                location = previous.location
            }
            return index
        }
    }
#endif
