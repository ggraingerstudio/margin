import Foundation
import MarginKit
import Testing

struct TicketLinkTests {
    @Test(arguments: [
        ("https://linear.app/margin/issue/MRG-51/windows-installer", TicketLink.Provider.linear, "MRG-51"),
        ("linear.app/margin/issue/mrg-51", .linear, "MRG-51"),
        ("https://github.com/owner/repo/issues/42", .github, "#42"),
        ("https://www.github.com/owner/repo/pull/7/files#diff-1", .github, "#7"),
        ("https://acme.atlassian.net/browse/OPS-9?focusedId=1", .jira, "OPS-9"),
        ("https://acme.atlassian.net/jira/software/projects/OPS/boards/1?selectedIssue=OPS-9", .jira, "OPS-9"),
        ("https://jira.acme.com/browse/OPS-9", .jira, "OPS-9"),
        ("  https://linear.app/margin/issue/MRG-51\n", .linear, "MRG-51"),
    ])
    func readsTheTicketID(text: String, provider: TicketLink.Provider, id: String) throws {
        let link = try #require(TicketLink(text))
        #expect(link.provider == provider)
        #expect(link.ticketID == id)
        #expect(link.url.scheme == "https")
    }

    @Test(arguments: [
        "", "MRG-51", "call mom", "https://example.com", "https://linear.app/margin/projects",
        "https://github.com/owner/repo", "https://github.com/owner/repo/issues", "https://github.com/a/b/issues/new",
        "see https://linear.app/margin/issue/MRG-51", "https://acme.com/browse/shoes",
        "https://linear.app.evil.com/margin/issue/MRG-51", "https://linear.app@evil.com/margin/issue/MRG-51",
        "file:///browse/MRG-51", "javascript://linear.app/margin/issue/MRG-51",
    ])
    func leavesEverythingElseAlone(text: String) {
        #expect(TicketLink(text) == nil)
    }
}
