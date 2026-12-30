import Foundation
import MarginKit
import Testing

struct NoteListsTests {
    @Test func readsLevels() {
        let text = "- a\n  - b\n    - [ ] c\n      * d\n        - e\nplain"
        let levels = [0, 4, 10, 22, 32, 44].map { NoteLists.item(at: $0, in: text)?.level }
        #expect(levels == [0, 1, 2, 3, 3, nil])
        #expect(NoteLists.item(at: 11, in: text)?.contentStart == 20)
    }

    @Test func indentsWithItsChildren() throws {
        let text = "- a\n- b\n  - c\n- d"
        let edit = try #require(NoteLists.indent(at: 5, in: text, by: 1))
        #expect(apply(edit, to: text) == "- a\n  - b\n    - c\n- d")
        #expect(edit.caretShift == 2)
    }

    @Test func outdentsWithItsChildren() throws {
        let text = "- a\n  - b\n    - c\n- d"
        let edit = try #require(NoteLists.indent(at: 6, in: text, by: -1))
        #expect(apply(edit, to: text) == "- a\n- b\n  - c\n- d")
        #expect(edit.caretShift == -2)
    }

    @Test func stopsAtTheEdges() {
        // The first item has nothing to nest under.
        #expect(NoteLists.indent(at: 0, in: "- a\n- b", by: 1) == nil)
        // One level deeper than the item above, at most.
        #expect(NoteLists.indent(at: 10, in: "- a\n  - b\n  - c", by: 1) != nil)
        #expect(NoteLists.indent(at: 4, in: "- a\n  - b", by: 1) == nil)
        // Four levels.
        #expect(NoteLists.indent(at: 30, in: "- a\n  - b\n    - c\n      - d\n      - e", by: 1) == nil)
        // A child that would go past four levels holds its parent back.
        #expect(NoteLists.indent(at: 18, in: "- a\n  - b\n    - c\n    - d\n      - e", by: 1) == nil)
        #expect(NoteLists.indent(at: 0, in: "- a", by: -1) == nil)
        #expect(NoteLists.indent(at: 0, in: "plain", by: 1) == nil)
    }

    private func apply(_ edit: NoteLists.Edit, to text: String) -> String {
        (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    }
}
