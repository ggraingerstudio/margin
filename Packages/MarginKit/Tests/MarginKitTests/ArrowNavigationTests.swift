import Foundation
import Testing
@testable import MarginKit

struct ArrowNavigationTests {
    /// Home, roughly: a field with a button in it, a small link, two rows, two columns.
    private let home: [String: CGRect] = [
        "field": CGRect(x: 0, y: 0, width: 600, height: 42),
        "picker": CGRect(x: 520, y: 0, width: 70, height: 42),
        "link": CGRect(x: 530, y: 66, width: 50, height: 16),
        "row1": CGRect(x: 8, y: 90, width: 584, height: 34),
        "row2": CGRect(x: 8, y: 124, width: 584, height: 34),
        "note": CGRect(x: 0, y: 200, width: 290, height: 50),
        "list": CGRect(x: 310, y: 200, width: 290, height: 40),
    ]

    private func go(_ direction: ArrowNavigation.Direction, from id: String) -> String? {
        var others = home
        let start = others.removeValue(forKey: id) ?? .zero
        return ArrowNavigation.next(direction, from: start, among: others)
    }

    @Test func downAndUpFollowTheMainColumn() {
        #expect(go(.down, from: "field") == "row1")
        #expect(go(.down, from: "row1") == "row2")
        #expect(go(.down, from: "row2") == "note")
        #expect(go(.up, from: "note") == "row2")
        #expect(go(.up, from: "list") == "row2")
        #expect(go(.up, from: "row1") == "field")
        #expect(go(.down, from: "note") == nil)
        #expect(go(.up, from: "field") == nil)
    }

    @Test func sidewaysReachesWhatsBesideOrInside() {
        #expect(go(.right, from: "note") == "list")
        #expect(go(.left, from: "list") == "note")
        #expect(go(.right, from: "field") == "picker")
        #expect(go(.left, from: "picker") == "field")
        #expect(go(.right, from: "row1") == "link")
        #expect(go(.right, from: "row2") == nil)
        #expect(go(.left, from: "row2") == nil)
    }

    @Test func buttonsInRowsMakeAColumn() throws {
        let frames = [
            "card1": CGRect(x: 0, y: 0, width: 600, height: 60),
            "more1": CGRect(x: 550, y: 0, width: 50, height: 60),
            "card2": CGRect(x: 0, y: 68, width: 600, height: 60),
            "more2": CGRect(x: 550, y: 68, width: 50, height: 60),
        ]
        #expect(try ArrowNavigation.next(.down, from: #require(frames["more1"]), among: frames) == "more2")
        #expect(try ArrowNavigation.next(.down, from: #require(frames["card1"]), among: frames) == "card2")
    }

    @Test func picksTheClosestWhenTheSelectionIsGone() {
        let gone = CGRect(x: 8, y: 124, width: 584, height: 34)
        #expect(ArrowNavigation.nearest(to: gone, among: home) == "row2")
        #expect(ArrowNavigation.nearest(to: gone, among: [String: CGRect]()) == nil)
    }
}
