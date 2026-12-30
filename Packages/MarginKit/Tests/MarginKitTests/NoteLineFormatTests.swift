import Foundation
import MarginKit
import Testing

struct NoteLineFormatTests {
    @Test func readsKinds() {
        let text = "plain\n# Big\n### Small\n  - item\n- [x] done\n- [ ] Call Dana ^abc123"
        let kinds = [0, 6, 12, 22, 31, 42].map { NoteLineFormat.kind(at: $0, in: text) }
        #expect(kinds == [.plain, .heading(1), .heading(3), .bullet, .checkbox, .todo])
    }

    @Test func headingCycles() {
        #expect(format(.heading, "Plans") == "# Plans")
        #expect(format(.heading, "# Plans") == "## Plans")
        #expect(format(.heading, "## Plans") == "Plans")
        #expect(format(.heading, "  - Plans") == "# Plans")
    }

    @Test func bulletTogglesAndKeepsTheLevel() {
        #expect(format(.bullet, "Milk") == "- Milk")
        #expect(format(.bullet, "- Milk") == "Milk")
        #expect(format(.bullet, "  - [x] Milk") == "  - Milk")
        #expect(format(.bullet, "# Milk") == "- Milk")
        #expect(format(.bullet, "   Milk") == "- Milk")
    }

    @Test func checkboxTogglesAndKeepsTheLevel() {
        #expect(format(.checkbox, "Milk") == "- [ ] Milk")
        #expect(format(.checkbox, "    - Milk") == "    - [ ] Milk")
        #expect(format(.checkbox, "- [ ] Milk") == "Milk")
    }

    @Test func actsOnTheCaretsLineOnly() throws {
        let text = "one\ntwo\nthree"
        let edit = try #require(NoteLineFormat.apply(.bullet, at: 5, in: text))
        #expect(apply(edit, to: text) == "one\n- two\nthree")
        #expect(edit.caretShift == 2)
    }

    @Test func leavesToDoLinesAlone() {
        #expect(NoteLineFormat.apply(.bullet, at: 0, in: "- [ ] Call Dana ^abc123") == nil)
    }

    private func format(_ format: NoteLineFormat.Format, _ line: String) -> String? {
        NoteLineFormat.apply(format, at: 0, in: line).map { apply($0, to: line) }
    }

    private func apply(_ edit: NoteLists.Edit, to text: String) -> String {
        (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    }
}
