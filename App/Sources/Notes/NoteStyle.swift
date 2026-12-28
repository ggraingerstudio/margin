import AppKit
import MarginDesign
import MarginKit
import SwiftUI

extension NSAttributedString.Key {
    /// Ordinary writing, which brightens on the line being written.
    static let notePlain = NSAttributedString.Key("margin.notePlain")
    /// A heading's text, shown in capitals.
    static let noteHeading = NSAttributedString.Key("margin.noteHeading")
    /// A list marker character and what to show in its place.
    static let noteGlyph = NSAttributedString.Key("margin.noteGlyph")
    /// A list item's level, 0 to 3, for its indent guides.
    static let noteLevel = NSAttributedString.Key("margin.noteLevel")
    /// A line made into a to-do: the id that ties it to the task.
    static let noteTodo = NSAttributedString.Key("margin.noteTodo")
}

/// How a note's Markdown looks (Figma N1.3, 51:6103): Body text, small capital headings,
/// bullets, muted tags and links.
enum NoteStyle {
    /// Space after each line, the gap between Figma's text rows.
    static let paragraphGap: CGFloat = 10
    /// The margin left of the text (and right of it), where a click picks whole lines.
    static let gutter: CGFloat = 20
    static let lineHeight: CGFloat = 17
    static let caretLineColor = NSColor(Color.Margin.textPrimary)
    /// How far each list level steps in (Figma N5.1).
    static let levelIndent: CGFloat = 18
    /// The bullet for each level.
    static let bullets = ["•", "◦", "▪", "•"]
    /// Room kept at the end of a to-do line for its list tag.
    static let todoTagRoom: CGFloat = 128
    /// How far a linked to-do's row reaches past its text, left and above and below.
    static let todoRowInset: CGFloat = 8

    static var body: [NSAttributedString.Key: Any] {
        [
            .font: font(.body),
            .foregroundColor: NSColor(Color.Margin.textSecondary),
            .paragraphStyle: paragraph(indent: 0),
            .notePlain: true,
        ]
    }

    /// Restyles whole lines of `storage`.
    static func apply(to storage: NSTextStorage, in range: NSRange) {
        guard range.length > 0 else { return }
        let removed: [NSAttributedString.Key] = [
            .link,
            .underlineStyle,
            .underlineColor,
            .strikethroughStyle,
            .kern,
            .noteHeading,
            .noteGlyph,
            .notePlain,
            .noteTodo,
            .noteLevel,
            .noteTable,
        ]
        for key in removed {
            storage.removeAttribute(key, range: range)
        }
        storage.addAttributes(body, range: range)
        let text = storage.attributedSubstring(from: range).string
        for span in NoteText.spans(in: text) {
            let spanRange = NSRange(location: range.location + span.range.location, length: span.range.length)
            style(span, at: spanRange, in: storage)
        }
        styleTables(in: storage, range: range)
    }

    /// The paragraph as it's drawn: capitals for headings, symbols for list markers. Nil when
    /// nothing differs.
    static func displayed(_ text: NSAttributedString) -> NSAttributedString? {
        var changes: [(NSRange, String)] = []
        let whole = NSRange(location: 0, length: text.length)
        text.enumerateAttribute(.noteHeading, in: whole) { value, range, _ in
            guard value != nil else { return }
            let original = (text.string as NSString).substring(with: range)
            let upper = original.uppercased()
            // Capitals that change the length (ß → SS) would move the caret off its letter.
            if (upper as NSString).length == range.length {
                changes.append((range, upper))
            }
        }
        text.enumerateAttribute(.noteGlyph, in: whole) { value, range, _ in
            if let glyph = value as? String, (glyph as NSString).length == range.length {
                changes.append((range, glyph))
            }
        }
        guard !changes.isEmpty else { return nil }
        let shown = NSMutableAttributedString(attributedString: text)
        for (range, replacement) in changes {
            shown.replaceCharacters(in: range, with: replacement)
        }
        return shown
    }

    /// The marker to start the next line of a list with, if `line` is in one.
    static func listMarker(of line: String) -> String? {
        let indent = String(line.prefix { $0 == " " })
        let rest = line.dropFirst(indent.count)
        for bullet in ["- ", "* "] where rest.hasPrefix(bullet) {
            let isCheckbox = ["[ ] ", "[x] ", "[X] "].contains { rest.dropFirst(2).hasPrefix($0) }
            return indent + bullet + (isCheckbox ? "[ ] " : "")
        }
        return nil
    }

    // MARK: - Private

    private static func style(_ span: NoteSpan, at range: NSRange, in storage: NSTextStorage) {
        let muted = NSColor(Color.Margin.textMuted)
        switch span.kind {
        case let .heading(level):
            storage.addAttributes([
                .font: font(level == 1 ? .monoID : .monoLabel),
                .kern: MarginTextStyle.monoLabel.tracking,
                .foregroundColor: muted,
                .noteHeading: true,
            ], range: range)
            storage.removeAttribute(.notePlain, range: range)
        case .marker:
            styleMarker(at: range, in: storage)
        case .bullet:
            break
        case let .checkbox(isChecked):
            if isChecked {
                storage.addAttributes([
                    .foregroundColor: muted,
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                ], range: range)
                storage.removeAttribute(.notePlain, range: range)
            }
        case .tag:
            storage.addAttributes([.font: font(.monoMeta), .foregroundColor: muted], range: range)
            storage.removeAttribute(.notePlain, range: range)
        case let .link(name):
            storage.addAttribute(.foregroundColor, value: NSColor(Color.Margin.textDim), range: range)
            let title = NSRange(location: range.location + 2, length: max(0, range.length - 4))
            storage.addAttributes([
                .foregroundColor: NSColor(Color.Margin.textPrimary),
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .underlineColor: NSColor(Color.Margin.textDim),
                .link: name,
            ], range: title)
            storage.removeAttribute(.notePlain, range: range)
        case let .todoID(id):
            styleTodo(id, marker: range, in: storage)
        case .webLink, .markdownLink:
            styleWebLink(span.kind, at: range, in: storage)
        }
    }

    /// A web address, or `[words](url)` showing only its words.
    private static func styleWebLink(_ kind: NoteSpan.Kind, at range: NSRange, in storage: NSTextStorage) {
        switch kind {
        case let .webLink(text):
            guard let url = NoteText.url(forWebLink: text) else { return }
            storage.addAttributes(webLinkLook(url), range: range)
        case let .markdownLink(url, words):
            guard let url = URL(string: url) else { return }
            // `[` and `](url)` take no room; the words show as the link.
            let hidden: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 0.01),
                .foregroundColor: NSColor.clear,
            ]
            storage.addAttributes(
                hidden,
                range: NSRange(location: range.location, length: words.location - range.location)
            )
            storage.addAttributes(
                hidden,
                range: NSRange(location: words.upperBound, length: range.upperBound - words.upperBound)
            )
            storage.removeAttribute(.notePlain, range: range)
            storage.addAttributes(webLinkLook(url), range: words)
        default:
            break
        }
    }

    /// A web link: underlined in the accent's place of a muted line, opening in the browser.
    private static func webLinkLook(_ url: URL) -> [NSAttributedString.Key: Any] {
        [
            .foregroundColor: NSColor(Color.Margin.textPrimary),
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .underlineColor: NSColor(Color.Margin.textDim),
            .link: url,
        ]
    }

    /// The ` ^id` is hidden, and the line keeps room at its end for the list it went to.
    private static func styleTodo(_ id: String, marker range: NSRange, in storage: NSTextStorage) {
        storage.addAttributes([
            .font: NSFont.systemFont(ofSize: 0.01),
            .foregroundColor: NSColor.clear,
        ], range: range)
        storage.removeAttribute(.notePlain, range: range)
        let line = (storage.string as NSString).paragraphRange(for: range)
        storage.addAttribute(.noteTodo, value: id, range: line)
        let current = storage.attribute(.paragraphStyle, at: line.location, effectiveRange: nil) as? NSParagraphStyle
        let style = (current ?? paragraph(indent: 0))
            .mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
        style.tailIndent = -todoTagRoom
        // One line, cut in the middle with "…" when it's long, like a task in a list. The line being
        // written wraps instead (NoteBodyView.wrapCaretTodo).
        style.lineBreakMode = .byTruncatingMiddle
        // Room inside the row it's drawn in, like a task in a list.
        style.firstLineHeadIndent += todoRowInset
        style.headIndent += todoRowInset
        storage.addAttribute(.paragraphStyle, value: style, range: line)
    }

    /// `## ` disappears; `- ` shows as a bullet with a hanging indent; `- [ ] ` as a box.
    private static func styleMarker(at range: NSRange, in storage: NSTextStorage) {
        storage.removeAttribute(.notePlain, range: range)
        let marker = (storage.string as NSString).substring(with: range)
        let hidden: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 0.01),
            .foregroundColor: NSColor.clear,
        ]
        if marker.hasPrefix("#") {
            storage.addAttributes(hidden, range: range)
            return
        }
        let indent = marker.prefix { $0 == " " }.count
        let level = min(indent / NoteLists.step, NoteLists.deepest)
        let symbolAt = range.location + indent
        let muted = NSColor(Color.Margin.textMuted)
        let lineRange = (storage.string as NSString).paragraphRange(for: range)
        // The indent is drawn by the paragraph, not by the spaces.
        storage.addAttributes(hidden, range: NSRange(location: range.location, length: indent))
        if marker.contains("[") {
            // "- [ ] ": only the box shows, where the "[" is.
            let isChecked = !marker.contains("[ ]")
            storage.addAttributes(hidden, range: NSRange(location: symbolAt, length: 2))
            // The font's box has sharp corners: it only keeps the space, and the text view
            // draws Margin's checkbox over it (`drawCheckboxes`).
            storage.addAttributes([
                .foregroundColor: NSColor.clear,
                .noteGlyph: isChecked ? "☑" : "☐",
                // Room for the drawn box and a gap after it.
                .kern: 7,
            ], range: NSRange(location: symbolAt + 2, length: 1))
            storage.addAttributes(hidden, range: NSRange(location: symbolAt + 3, length: 2))
        } else {
            storage.addAttributes(
                [.foregroundColor: muted, .noteGlyph: bullets[level]],
                range: NSRange(location: symbolAt, length: 1)
            )
            // "•  " in Figma: a wider space after the bullet.
            storage.addAttribute(.kern, value: 4, range: NSRange(location: symbolAt, length: 1))
        }
        let markerWidth = NSAttributedString(string: "•  ", attributes: [.font: font(.body)]).size().width
        let start = CGFloat(level) * levelIndent
        storage.addAttributes([
            .paragraphStyle: paragraph(indent: start + markerWidth, firstLine: start),
            .noteLevel: level,
        ], range: lineRange)
    }

    private static func paragraph(indent: CGFloat, firstLine: CGFloat = 0) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacing = paragraphGap
        style.headIndent = indent
        style.firstLineHeadIndent = firstLine
        return style
    }

    static func font(_ style: MarginTextStyle) -> NSFont {
        MarginFonts.ctFont(style.family, weight: style.weight, size: style.size) as NSFont
    }
}
