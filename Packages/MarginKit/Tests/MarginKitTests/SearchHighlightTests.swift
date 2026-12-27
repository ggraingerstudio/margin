import Testing
@testable import MarginKit

struct SearchHighlightTests {
    private func marked(_ query: String, _ text: String) -> [String] {
        SearchHighlight.ranges(of: query, in: text).map { String(text[$0]) }
    }

    @Test func findsWordStarts() {
        #expect(marked("cert", "Code-signing certificate renewed") == ["cert"])
        #expect(marked("cert", "concert") == [])
    }

    @Test func ignoresCaseAndAccents() {
        #expect(marked("cafe", "Café Noir and CAFE") == ["Café", "CAFE"])
    }

    @Test func everyWordAndTags() {
        #expect(marked("sign cert", "signing cert") == ["sign", "cert"])
        #expect(marked("#work", "a #work note") == ["work"])
        #expect(marked("", "anything").isEmpty)
    }

    @Test func overlapsMerge() {
        #expect(marked("ce cert", "certain") == ["cert"])
    }
}
