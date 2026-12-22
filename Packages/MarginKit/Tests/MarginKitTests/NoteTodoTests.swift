import Foundation
import MarginKit
import Testing

struct NoteTodoTests {
    @Test(arguments: [
        ("Ask IT for the cert", "- [ ] Ask IT for the cert ^abc123", "Ask IT for the cert"),
        ("- Ask IT", "- [ ] Ask IT ^abc123", "Ask IT"),
        ("  * [x] Nested", "  - [ ] Nested ^abc123", "Nested"),
        ("Send [[Dana]] the copy", "- [ ] Send [[Dana]] the copy ^abc123", "Send Dana the copy"),
    ])
    func promotesALine(line: String, becomes: String, todo: String) throws {
        let text = "Intro\n\(line)\nAfter"
        let result = try #require(NoteText.promote(lineAt: 8, in: text, id: "abc123"))
        #expect(result.text == "Intro\n\(becomes)\nAfter")
        #expect(result.todo == todo)
    }

    @Test(arguments: ["## Heading", "", "   ", "- [ ] Done already ^zzz999", "- "])
    func doesNotPromote(line: String) {
        #expect(NoteText.promote(lineAt: 0, in: line, id: "abc123") == nil)
    }

    @Test func findsTodoLines() {
        let text = "- [ ] One ^aaaaaa\nplain ^bbbbbb\n- [x] Two ^cccccc\n- [ ] not tied ^TOOLONG1"
        let lines = NoteText.todoLines(in: text)
        #expect(lines.map(\.id) == ["aaaaaa", "bbbbbb", "cccccc"])
        #expect(lines.map(\.isChecked) == [false, false, true])
        #expect((text as NSString).substring(with: lines[0].marker) == " ^aaaaaa")
        #expect((text as NSString).substring(with: lines[2].line) == "- [x] Two ^cccccc")
    }

    @Test func checksByID() {
        let text = "a\n- [ ] One ^aaaaaa\n- [ ] Two ^bbbbbb"
        #expect(NoteText.setChecked(true, lineID: "bbbbbb", in: text) == "a\n- [ ] One ^aaaaaa\n- [x] Two ^bbbbbb")
        #expect(NoteText.setChecked(false, lineID: "bbbbbb", in: text) == nil)
        #expect(NoteText.setChecked(true, lineID: "nope00", in: text) == nil)
    }

    @Test func readsAndTogglesACheckboxLine() {
        let text = "- [x] Done\nplain"
        #expect(NoteText.checkbox(at: 3, in: text) == true)
        #expect(NoteText.checkbox(at: 12, in: text) == nil)
        #expect(NoteText.setChecked(false, lineAt: 3, in: text) == "- [ ] Done\nplain")
    }

    @Test func hidesTheIDAndKeepsItOutOfPreviews() {
        let text = "- [ ] Ask IT ^abc123"
        #expect(NoteText.spans(in: text).contains(NoteSpan(.todoID("abc123"), NSRange(location: 12, length: 8))))
        #expect(NoteText.preview(of: text) == "Ask IT")
    }

    @Test func makesShortIDs() {
        let id = NoteText.newTodoID()
        #expect(id.count == 6)
        #expect(NoteText.todoLines(in: "- [ ] x ^\(id)").first?.id == id)
    }
}
