import AppKit
import MarginKit

/// What VoiceOver reads in a note: the words, not the Markdown behind the styling, nor the
/// hidden ids that tie lines to to-dos. Same length as the text, so ranges line up.
extension NoteBodyView {
    override func accessibilityValue() -> String? {
        NoteSpoken.text(string)
    }

    override func accessibilityString(for range: NSRange) -> String? {
        let spoken = NoteSpoken.text(string) as NSString
        guard range.upperBound <= spoken.length else { return super.accessibilityString(for: range) }
        return spoken.substring(with: range)
    }

    override func accessibilityAttributedString(for range: NSRange) -> NSAttributedString? {
        accessibilityString(for: range).map { NSAttributedString(string: $0) }
    }
}
