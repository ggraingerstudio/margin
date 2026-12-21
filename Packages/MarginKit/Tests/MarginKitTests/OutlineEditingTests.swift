import Foundation
import Testing
@testable import MarginKit

struct OutlineEditingTests {
    /// Section, a, a1, a2, b, Other (folded), hidden, c
    private let items: [Item]
    private let rows: [OutlineRow]

    init() {
        var section = item("Section", "a0")
        section.kind = .section
        let first = item("a", "a0", in: section)
        var folded = item("Other", "a1")
        folded.kind = .section
        folded.isFolded = true
        items = [
            section, first, item("a1", "a0", in: first), item("a2", "a1", in: first), item("b", "a1", in: section),
            folded, item("hidden", "a0", in: folded), item("c", "a2"),
        ]
        rows = Outline.unfolded(Outline.rows(items))
    }

    @Test func foldedSectionsHideWhatIsUnderThem() {
        #expect(rows.map(\.item.text) == ["Section", "a", "a1", "a2", "b", "Other", "c"])
        #expect(Outline.subtree(at: 1, in: rows) == 1 ..< 4)
        #expect(Outline.subtree(at: 6, in: rows) == 6 ..< 7)
    }

    @Test func depthsNeverStealRowsOrSkipLevels() {
        #expect(Outline.depths(after: nil, in: rows) == 0 ... 0)
        #expect(Outline.depths(after: 0, in: rows) == 1 ... 1)
        #expect(Outline.depths(after: 2, in: rows) == 2 ... 3)
        #expect(Outline.depths(after: 3, in: rows) == 1 ... 3)
        #expect(Outline.depths(after: 4, in: rows) == 0 ... 2)
        // Into a folded section it would vanish.
        #expect(Outline.depths(after: 5, in: rows) == 0 ... 0)
        #expect(Outline.depths(after: 6, in: rows) == 0 ... 1)
    }

    @Test func fourLevelsAtMost() {
        let deep = (0 ..< 4).map { OutlineRow(item: item("\($0)", "a0"), depth: $0) }
        #expect(Outline.depths(after: 3, in: deep) == 0 ... 3)
    }

    @Test func spotsNameTheParentAndTheLineBefore() {
        #expect(Outline.spot(after: nil, depth: 0, in: rows) == OutlineSpot())
        #expect(Outline.spot(after: 0, depth: 1, in: rows) == spot("Section", nil))
        #expect(Outline.spot(after: 3, depth: 2, in: rows) == spot("a", "a2"))
        #expect(Outline.spot(after: 3, depth: 1, in: rows) == spot("Section", "a"))
        #expect(Outline.spot(after: 3, depth: 3, in: rows) == spot("a2", nil))
        #expect(Outline.spot(after: 2, depth: 0, in: rows) == spot(nil, "Section"))
    }

    @Test func tabNestsUnderTheRowAbove() {
        #expect(Outline.nesting(id("b"), in: rows) == id("a"))
        #expect(Outline.nesting(id("a2"), in: rows) == id("a1"))
        #expect(Outline.nesting(id("c"), in: rows) == id("Other"))
        #expect(Outline.nesting(id("a"), in: rows) == nil)
        #expect(Outline.nesting(id("Other"), in: rows) == nil)
    }

    @Test func rowsShiftPastTheirNeighbors() {
        #expect(Outline.shifting(id("a"), down: true, in: rows) == spot("Section", "b"))
        #expect(Outline.shifting(id("b"), down: false, in: rows) == spot("Section", nil))
        #expect(Outline.shifting(id("c"), down: false, in: rows) == spot(nil, "Section"))
        #expect(Outline.shifting(id("b"), down: true, in: rows) == nil)
        #expect(Outline.shifting(id("Section"), down: false, in: rows) == nil)
    }

    @Test func readsPastedText() {
        let text = """
        Loose line

        ## Produce
        - Bananas
        - [x] Spinach
            - washed
        \t1. twice
        * [-] Lemons
        ### Dairy
        Oat milk
        - [ ]
        """
        #expect(OutlineText.lines(in: text) == [
            .init("Loose line"),
            .init("Produce", kind: .section),
            .init("Bananas", depth: 1),
            .init("Spinach", depth: 1, state: .done),
            .init("washed", depth: 2),
            .init("twice", depth: 2),
            .init("Lemons", depth: 1, state: .skipped),
            .init("Dairy", kind: .section),
            .init("Oat milk", depth: 1),
        ])
    }

    @Test func onlyAHeadingStartsASection() {
        #expect(OutlineText.sectionTitle("## Build & sign ") == "Build & sign")
        #expect(OutlineText.sectionTitle("#release") == nil)
        #expect(OutlineText.sectionTitle("## ") == nil)
        #expect(OutlineText.sectionTitle("Buy 2 # things") == nil)
    }

    private func spot(_ parent: String?, _ previous: String?) -> OutlineSpot {
        OutlineSpot(parentID: parent.flatMap(id), previousID: previous.flatMap(id))
    }

    private func id(_ text: String) -> UUID {
        items.first { $0.text == text }?.id ?? UUID()
    }
}

private func item(_ text: String, _ key: String, in parent: Item? = nil) -> Item {
    Item(
        listID: TaskList.todayID,
        parentID: parent?.id,
        text: text,
        sortKey: key,
        record: RecordInfo(createdAt: Date(timeIntervalSince1970: 0))
    )
}
