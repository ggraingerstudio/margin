import Foundation
import Testing
@testable import MarginKit

struct NoteLineBlockTests {
    private let text = "# Trip\nPack\n- Book the train\n- [x] Passport\n- [ ] Visa ^abc123\n\nEnd"

    private func block(_ first: String, through last: String) -> NSRange {
        let string = text as NSString
        let start = string.range(of: first)
        let end = string.range(of: last)
        return NoteLineBlock.lines(touching: NSUnionRange(start, end), in: text)
    }

    private func applied(_ edit: NoteLists.Edit?) -> String? {
        edit.map { (text as NSString).replacingCharacters(in: $0.range, with: $0.replacement) }
    }

    @Test func turnsLinesIntoCheckboxesButLeavesToDos() {
        let result = applied(NoteLineBlock.turn(block("Pack", through: "Visa"), into: .checkbox, in: text))
        #expect(result == "# Trip\n- [ ] Pack\n- [ ] Book the train\n- [x] Passport\n- [ ] Visa ^abc123\n\nEnd")
    }

    @Test func turnsLinesIntoPlainText() {
        let result = applied(NoteLineBlock.turn(block("Trip", through: "Passport"), into: .plain, in: text))
        #expect(result == "Trip\nPack\nBook the train\nPassport\n- [ ] Visa ^abc123\n\nEnd")
    }

    @Test func nothingChangesWhenEveryLineIsAlreadyThatKind() {
        #expect(NoteLineBlock.turn(block("Book", through: "Book"), into: .bullet, in: text) == nil)
    }

    @Test func checksEveryBoxToDosToo() {
        let result = applied(NoteLineBlock.check(block("Passport", through: "Visa"), true, in: text))
        #expect(result == "# Trip\nPack\n- Book the train\n- [x] Passport\n- [x] Visa ^abc123\n\nEnd")
        #expect(NoteLineBlock.boxes(in: block("Pack", through: "Visa"), of: text) == (checked: 1, open: 1))
    }

    @Test func indentsOnlyListLines() {
        let result = applied(NoteLineBlock.indent(block("Pack", through: "Passport"), by: 1, in: text))
        #expect(result == "# Trip\nPack\n  - Book the train\n  - [x] Passport\n- [ ] Visa ^abc123\n\nEnd")
        #expect(NoteLineBlock.indent(block("Pack", through: "Passport"), by: -1, in: text) == nil)
    }

    @Test func promotesEachLineInOrderKeepingChecks() {
        var ids = ["aaaaa1", "aaaaa2", "aaaaa3"]
        let range = block("Pack", through: "Visa")
        #expect(NoteLineBlock.promotable(range, in: text) == 3)
        let result = NoteLineBlock.promote(range, in: text) { ids.removeLast() }
        #expect(result?.lines.map(\.todo) == ["Pack", "Book the train", "Passport"])
        #expect(result?.lines.map(\.isChecked) == [false, false, true])
        #expect(result?.text == """
        # Trip
        - [ ] Pack ^aaaaa1
        - [ ] Book the train ^aaaaa2
        - [x] Passport ^aaaaa3
        - [ ] Visa ^abc123

        End
        """)
    }

    @Test func copiesWithoutToDoIDs() {
        #expect(NoteLineBlock.copy(block("Passport", through: "Visa"), in: text) == "- [x] Passport\n- [ ] Visa\n")
    }

    @Test func findsTheHeadingAbove() {
        #expect(NoteLineBlock.heading(above: block("Book", through: "Book").location, in: text) == "Trip")
        #expect(NoteLineBlock.heading(above: 0, in: text) == nil)
    }
}
