import Foundation
import Testing
@testable import MarginKit

struct NoteLinkTests {
    @Test func webAddressesAreLinksWithoutTheirFullStop() {
        let text = "See https://margin.app/docs. And www.example.com, too"
        let links = NoteText.spans(in: text).compactMap { span -> String? in
            if case let .webLink(url) = span.kind {
                url
            } else {
                nil
            }
        }
        #expect(links == ["https://margin.app/docs", "www.example.com"])
        #expect(NoteText.url(forWebLink: "www.example.com")?.absoluteString == "https://www.example.com")
    }

    @Test func markdownLinksShowTheirWordsAndAreNotAlsoWebLinks() {
        let text = "Read [the spec](https://example.com/spec) first"
        let spans = NoteText.spans(in: text)
        let markdown = spans.compactMap { span -> (String, String)? in
            if case let .markdownLink(url, words) = span.kind {
                (url, (text as NSString).substring(with: words))
            } else {
                nil
            }
        }
        #expect(markdown.count == 1)
        #expect(markdown.first?.0 == "https://example.com/spec")
        #expect(markdown.first?.1 == "the spec")
        #expect(!spans.contains {
            if case .webLink = $0.kind {
                true
            } else {
                false
            }
        })
    }

    @Test func noteTitlesAreNotMarkdownLinks() {
        let spans = NoteText.spans(in: "See [[Groceries]] and [x](not a url)")
        #expect(!spans.contains {
            if case .markdownLink = $0.kind {
                true
            } else {
                false
            }
        })
    }

    #if canImport(AppKit)
        @Test func pastedHTMLKeepsHeadingsListsAndLinks() throws {
            let html = """
            <h1>Trip</h1><p>Plan the <a href="https://example.com/map">route</a>.</p>
            <ul><li>Tickets</li><li>Hotel</li></ul><ol><li>Pack</li><li>Go</li></ol>
            """
            let text = try #require(NSAttributedString(html: Data(html.utf8), documentAttributes: nil))
            let markdown = RichPaste.markdown(from: text)
            #expect(markdown.contains("# Trip"))
            #expect(markdown.contains("Plan the [route](https://example.com/map)."))
            #expect(markdown.contains("- Tickets\n- Hotel"))
            #expect(markdown.contains("1. Pack\n2. Go"))
        }
    #endif
}
