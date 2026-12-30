import Foundation
import Testing
@testable import MarginKit

struct NoteTableTests {
    let table = "Intro\n| Item | Qty |\n| --- | --- |\n| Milk | 2 |\nAfter"

    private func apply(_ edit: NoteTable.Edit?, to text: String) -> (String, Int)? {
        guard let edit else { return nil }
        return ((text as NSString).replacingCharacters(in: edit.range, with: edit.replacement), edit.caret)
    }

    @Test func findsTablesAndTheirCells() throws {
        let block = try #require(NoteTable.blocks(in: table).first)
        #expect(block.rows == [["Item", "Qty"], ["Milk", "2"]])
        #expect(block.columns == 2)
        #expect(NoteTable.blocks(in: "| not | a table |\nno divider").isEmpty)
    }

    @Test func tabMovesToTheNextCellAndAddsARowAtTheEnd() throws {
        let start = (table as NSString).range(of: "Item").location
        let next = try #require(NoteTable.moveCell(from: start, in: table))
        #expect((table as NSString).substring(with: NSRange(location: next.caret, length: 3)) == "Qty")
        let back = try #require(NoteTable.moveCell(from: next.caret, in: table, backwards: true))
        #expect(back.caret == start)
        let last = (table as NSString).range(of: "2 |").location + 1
        let (grown, caret) = try #require(apply(NoteTable.moveCell(from: last, in: table), to: table))
        #expect(grown.contains("| Milk | 2 |\n|    |    |\nAfter") || grown.contains("| Milk | 2 |\n|   |   |\nAfter"))
        #expect(NoteTable.block(at: caret, in: grown) != nil)
    }

    @Test func addsAColumnInEveryRow() throws {
        let caret = (table as NSString).range(of: "Item").location
        let (wider, _) = try #require(apply(NoteTable.addColumn(at: caret, in: table), to: table))
        let block = try #require(NoteTable.blocks(in: wider).first)
        #expect(block.columns == 3)
        #expect(block.rows[0] == ["Item", "", "Qty"])
        #expect(wider.contains("| --- | --- | --- |"))
    }

    @Test func removesAnEmptyRowOnBackspace() throws {
        let (grown, caret) = try #require(apply(
            NoteTable.addRow(at: (table as NSString).range(of: "Milk").location, in: table),
            to: table
        ))
        let (back, _) = try #require(apply(NoteTable.removeEmptyRow(at: caret, in: grown), to: grown))
        #expect(back == table)
        #expect(NoteTable.removeEmptyRow(at: (table as NSString).range(of: "Milk").location, in: table) == nil)
    }

    @Test func aHeaderRowAndReturnStartsATable() throws {
        let text = "| Day | Plan |"
        let (made, caret) = try #require(apply(NoteTable.startTable(at: (text as NSString).length, in: text), to: text))
        #expect(made.hasPrefix("| Day | Plan |\n| --- | --- |\n|"))
        #expect(NoteTable.block(at: caret, in: made)?.rows.count == 2)
        #expect(NoteTable.startTable(at: 3, in: text) == nil)
    }
}
