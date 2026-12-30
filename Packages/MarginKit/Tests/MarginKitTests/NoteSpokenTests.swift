import Foundation
import Testing
@testable import MarginKit

struct NoteSpokenTests {
    @Test func speaksMarkdownAsWordsAndKeepsTheLength() {
        let text = "## Produce\n- [ ] Avocados ^8vi9fv\n- [x] Garlic\n- Lemons\n"
            + "See [the site](https://a.b)\n| A | B |\n| --- | --- |"
        let spoken = NoteSpoken.text(text)
        #expect((spoken as NSString).length == (text as NSString).length)
        let lines = spoken.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        #expect(lines == ["Produce", "To do Avocados", "Done, Garlic", "• Lemons", "See  the site", "A , B", ""])
    }
}
