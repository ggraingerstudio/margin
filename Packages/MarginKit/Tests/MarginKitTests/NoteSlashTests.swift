import Testing
@testable import MarginKit

struct NoteSlashTests {
    @Test func opensOnlyAtTheStartOfALine() {
        #expect(NoteSlash.open(in: "/he", caret: 3)?.query == "he")
        #expect(NoteSlash.open(in: "Milk\n  /", caret: 8)?.start == 7)
        #expect(NoteSlash.open(in: "and/or", caret: 4) == nil)
        #expect(NoteSlash.open(in: "3/4", caret: 2) == nil)
        #expect(NoteSlash.open(in: "/he llo", caret: 7) == nil)
        #expect(NoteSlash.open(in: "/he words after", caret: 3) == nil)
    }

    @Test func filtersByTitleThenKeyword() {
        #expect(NoteSlash.matches("he").map(\.title) == ["Heading", "Small heading"])
        #expect(NoteSlash.matches("sub").map(\.title) == ["Subheading"])
        #expect(NoteSlash.matches("todo").first?.title == "Checkbox")
        #expect(NoteSlash.matches("").count == NoteSlash.items.count)
        #expect(!NoteSlash.matches("", includingTables: false).contains { $0.title == "Table" })
    }
}
