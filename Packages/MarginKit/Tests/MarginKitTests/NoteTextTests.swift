import Foundation
import MarginKit
import Testing

struct NoteTextTests {
    @Test(arguments: [
        ("Standup #team and #Team again", ["team"]),
        ("#margin first, then #v2-plans and #a_b.", ["margin", "v2-plans", "a_b"]),
        ("## Heading is not a tag", []),
        ("# Title\nbody #ok", ["ok"]),
        ("site.com/#anchor and a#b and &#123; and #1", []),
        ("(#café)", ["café"]),
    ])
    func findsTags(text: String, tags: [String]) {
        #expect(NoteText.tags(in: text) == tags)
    }

    @Test func findsLinks() {
        #expect(NoteText.links(in: "See [[Standup — Dec 1]] and [[ standup — dec 1 ]], [[]] [[Gift list]]")
            == ["Standup — Dec 1", "Gift list"])
        #expect(NoteText.links(in: "[[not\nclosed]]").isEmpty)
    }

    @Test(arguments: [
        ("## Yesterday\nNotarized the build.", "Notarized the build."),
        ("- [ ] Ask IT for the cert", "Ask IT for the cert"),
        ("\n\n* Chargers, passport", "Chargers, passport"),
        ("## Only a heading", "Only a heading"),
        ("Read [[Shape Up]] ch. 4", "Read Shape Up ch. 4"),
        ("", ""),
    ])
    func previewsTheFirstLine(body: String, preview: String) {
        #expect(NoteText.preview(of: body) == preview)
    }

    @Test func stylesEachKindOfLine() {
        let text = "## Ideas\n- one #tag\n- [x] done\n  * nested\nplain [[Link]]"
        let spans = NoteText.spans(in: text)
        func covered(_ kind: NoteSpan.Kind) -> [String] {
            spans.filter { $0.kind == kind }.map { (text as NSString).substring(with: $0.range) }
        }
        #expect(covered(.marker) == ["## ", "- ", "- [x] ", "  * "])
        #expect(covered(.heading(level: 2)) == ["Ideas"])
        #expect(covered(.bullet) == ["one #tag", "nested"])
        #expect(covered(.checkbox(isChecked: true)) == ["done"])
        #expect(covered(.tag) == ["#tag"])
        #expect(covered(.link(name: "Link")) == ["[[Link]]"])
    }

    @Test func aHeadingMarkerAloneIsPlainText() {
        #expect(NoteText.spans(in: "##\n#\n-").isEmpty)
    }

    @Test func aNewItemShowsItsBullet() {
        #expect(NoteText.spans(in: "  - ") == [
            NoteSpan(.marker, NSRange(location: 0, length: 4)),
            NoteSpan(.bullet, NSRange(location: 4, length: 0)),
        ])
    }

    @Test func findsTheLinkBeingTyped() throws {
        let text = "Ask [[Sta"
        let open = try #require(NoteText.openLink(in: text, caret: 9))
        #expect(open.query == "Sta")
        #expect(open.start == 4)
        #expect(NoteText.openLink(in: "Ask [[", caret: 6)?.query == "")
        #expect(NoteText.openLink(in: "[[Done]] after", caret: 14) == nil)
        #expect(NoteText.openLink(in: "[[a\nb", caret: 5) == nil)
        #expect(NoteText.openLink(in: "x", caret: 1) == nil)
    }
}
