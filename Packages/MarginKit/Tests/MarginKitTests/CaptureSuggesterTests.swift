import Foundation
import MarginKit
import Testing

struct CaptureSuggesterTests {
    private let lists = ["Today", "Release v0.3", "Groceries", "Personal"]

    private func labels(_ text: String, mode: CaptureMode = .todo) -> [String] {
        CaptureSuggester.suggestions(for: text, mode: mode, lists: lists)?.items.map(\.label) ?? []
    }

    @Test func slashListsCommandsWithTheOtherModeFirst() {
        #expect(labels("/") == ["/n", "/t"])
        #expect(labels("/", mode: .note) == ["/t", "/n"])
        #expect(labels("Call mom /no") == ["/n"])
        #expect(labels("/task") == ["/t"])
        // Still offered when typed in full, so ↵ can pick it.
        #expect(labels("/n") == ["/n"])
        #expect(labels("/x").isEmpty)
    }

    @Test func onlyTheWordBeingTypedCounts() {
        #expect(labels("/ ").isEmpty)
        #expect(labels("and/or").isEmpty)
        #expect(labels("").isEmpty)
    }

    @Test func bangSuggestsPriorities() {
        #expect(labels("Ship it !") == ["!high", "!medium", "!low"])
        #expect(labels("Ship it !m") == ["!medium"])
        #expect(labels("Ship it !1") == ["!high"])
        #expect(labels("Ship it !high").isEmpty)
        #expect(labels("Ship it !", mode: .note).isEmpty)
    }

    @Test func hashSuggestsLists() {
        #expect(labels("Milk #") == ["#Today", "#Releasev03", "#Groceries", "#Personal"])
        #expect(labels("Milk #gro") == ["#Groceries"])
        #expect(labels("Notes #v0") == ["#Releasev03"])
        #expect(labels("Milk #Groceries").isEmpty)
        #expect(labels("Fix #42").isEmpty)
        #expect(labels("Milk #", mode: .note).isEmpty)
    }

    @Test func aPickedListIsReadBackAsThatList() {
        let token = ListMatcher.token(for: "Release v0.3")
        #expect(ListMatcher.bestMatch(for: token, in: lists) == 1)
        let capture = CaptureParser.parse(
            "Tag build #\(token)", now: Date(), calendar: .current, locale: .current, lists: lists
        )
        #expect(capture.listToken == token)
        #expect(capture.title == "Tag build")
    }

    @Test func pickingReplacesTheWord() throws {
        let text = "Milk #gro"
        let found = try #require(CaptureSuggester.suggestions(for: text, mode: .todo, lists: lists))
        #expect(CaptureSuggester.apply(found.items[0], to: text, at: found.range) == "Milk #Groceries ")

        let command = "Call mom /n"
        let switching = try #require(CaptureSuggester.suggestions(for: command, mode: .todo, lists: lists))
        #expect(switching.items[0].action == .mode(.note))
        #expect(CaptureSuggester.apply(switching.items[0], to: command, at: switching.range) == "Call mom ")
        let alone = try #require(CaptureSuggester.suggestions(for: "/n", mode: .todo, lists: lists))
        #expect(CaptureSuggester.apply(alone.items[0], to: "/n", at: alone.range).isEmpty)
    }

    @Test(arguments: [
        ("/n ", CaptureMode.note, ""),
        ("/t ", .todo, ""),
        ("/note Gift ideas", .note, "Gift ideas"),
        ("Gift ideas /n more", .note, "Gift ideas more"),
    ])
    func typingACommandAndSpaceSwitches(text: String, mode: CaptureMode, left: String) throws {
        let found = try #require(CaptureSuggester.typedCommand(in: text))
        #expect(found.mode == mode)
        var rest = text
        rest.removeSubrange(found.range)
        #expect(rest == left)
    }

    @Test func aCommandStillBeingTypedDoesntSwitch() {
        #expect(CaptureSuggester.typedCommand(in: "/n") == nil)
        #expect(CaptureSuggester.typedCommand(in: "a/n b") == nil)
        #expect(CaptureSuggester.typedCommand(in: "/x ") == nil)
    }

    @Test func rankedListsPutBetterMatchesFirst() {
        #expect(ListMatcher.ranked(for: "", in: ["A", "B"]) == [0, 1])
        #expect(ListMatcher.ranked(for: "p", in: ["Shopping", "Plans", "Big plans"]) == [1, 2])
    }
}
