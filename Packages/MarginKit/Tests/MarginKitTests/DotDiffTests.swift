import Foundation
import Testing
@testable import MarginKit

/// One check per motion frame in Figma 41:2431. Digits are tasks; see `DotFrame.all`.
struct DotDiffTests {
    @Test func finishing() throws {
        let next = try diff("A")
        #expect(next.exits == [task("1"): .done])
        #expect(next.entrances == [task("6"): .fromRight])
        #expect(next.recolored == [task("2"): .next])
        #expect(next.travelers.isEmpty)

        let overdue = try diff("B")
        #expect(overdue.exits == [task("1"): .done])
        #expect(overdue.recolored.isEmpty)

        let furtherDown = try diff("C")
        #expect(furtherDown.exits == [task("3"): .done])
        #expect(furtherDown.recolored.isEmpty)

        let fewer = try diff("G")
        #expect(fewer.exits == [task("1"): .done])
        #expect(fewer.entrances.isEmpty)

        #expect(try diff("H").exits == [task("1"): .done])
    }

    @Test func skippingIsNotFinishing() throws {
        let skip = try diff("F")
        #expect(skip.exits == [task("2"): .dropped])
        #expect(skip.entrances == [task("6"): .fromRight])
    }

    @Test func arriving() throws {
        let inTheMiddle = try diff("E")
        #expect(inTheMiddle.entrances == [task("6"): .fromNotch])
        #expect(inTheMiddle.exits == [task("5"): .pushedOut])
        #expect(inTheMiddle.travelers.isEmpty)
        #expect(try diff("I").entrances == [task("1"): .fromNotch])

        let filling = try frame("J")
        for (index, step) in zip(filling.steps, filling.steps.dropFirst()).enumerated() {
            let added = Character("\(index + 2)")
            #expect(DotDiff(from: step.0, to: step.1).entrances == [task(added): .fromNotch])
        }
    }

    @Test func changingPlaces() throws {
        let overdue = try diff("D")
        #expect(overdue.travelers == [task("4")])
        #expect(overdue.passed == [task("1"), task("2"), task("3")])
        #expect(overdue.recolored == [task("4"): .overdue])

        let next = try diff("L")
        #expect(next.travelers == [task("4")])
        #expect(next.passed == [task("2"), task("3")])
        #expect(next.recolored == [task("4"): .next, task("2"): .later])

        let cleared = try diff("M")
        #expect(cleared.travelers == [task("1")])
        #expect(cleared.passed == [task("2"), task("3")])
        #expect(cleared.recolored == [task("1"): .later])
    }

    @Test func changingColorInPlace() throws {
        let diff = try diff("K")
        #expect(diff.recolored == [task("1"): .overdue, task("2"): .next])
        #expect(diff.travelers.isEmpty)
    }

    @Test func aSwapMovesTheTaskThatBecameOverdue() throws {
        let before = try frame("D").steps[0].ranked.prefix(2).map(\.self)
        var late = before[1]
        late.dot = .overdue
        let open = Set(before.map(\.id))
        let diff = DotDiff(
            from: DotState(ranked: before, open: open),
            to: DotState(ranked: [late, before[0]], open: open)
        )
        #expect(diff.travelers == [late.id])
        #expect(diff.passed == [before[0].id])
    }

    private func frame(_ id: String) throws -> DotFrame {
        try #require(DotFrame.all.first { $0.id == id })
    }

    private func diff(_ id: String) throws -> DotDiff {
        let steps = try frame(id).steps
        return DotDiff(from: steps[0], to: steps[1])
    }

    private func task(_ digit: Character) -> UUID {
        DotFrame.taskID(digit)
    }
}
