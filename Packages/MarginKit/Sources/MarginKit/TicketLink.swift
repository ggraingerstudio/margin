import Foundation

/// A link to a ticket in Linear, GitHub or Jira, read from its address alone.
public struct TicketLink: Hashable, Sendable {
    public enum Provider: String, Codable, Sendable {
        case linear
        case github
        case jira

        public var name: String {
            switch self {
            case .linear: "Linear"
            case .github: "GitHub"
            case .jira: "Jira"
            }
        }
    }

    public var url: URL
    public var provider: Provider
    /// What people call it: `MRG-51`, or `#42` on GitHub.
    public var ticketID: String

    /// Nil unless `text` is the address of one ticket and nothing else. "https://" can be left
    /// off, as browsers do.
    public init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        let address = text.contains("://") ? text : "https://" + text
        guard let parts = URLComponents(string: address), let url = parts.url,
              ["https", "http"].contains(parts.scheme?.lowercased()),
              parts.user == nil, parts.password == nil,
              var host = parts.host?.lowercased()
        else { return nil }
        if host.hasPrefix("www.") {
            host.removeFirst(4)
        }
        let path = parts.path.split(separator: "/").map(String.init)
        guard let found = Self.ticket(host: host, path: path, query: parts.queryItems ?? []) else { return nil }
        self.url = url
        provider = found.provider
        ticketID = found.id
    }

    private static func ticket(
        host: String,
        path: [String],
        query: [URLQueryItem]
    ) -> (provider: Provider, id: String)? {
        switch host {
        case "linear.app":
            // linear.app/team/issue/MRG-51/title-of-the-issue
            guard path.count >= 3, path[1] == "issue" else { return nil }
            return issueKey(path[2]).map { (.linear, $0) }
        case "github.com":
            // github.com/owner/repo/issues/42
            guard path.count >= 4, ["issues", "pull"].contains(path[2]),
                  path[3].wholeMatch(of: /[0-9]+/) != nil
            else { return nil }
            return (.github, "#" + path[3])
        default:
            // Any address ending /browse/MRG-51: companies run Jira on their own domains.
            if path.count >= 2, path[path.count - 2] == "browse", let key = issueKey(path[path.count - 1]) {
                return (.jira, key)
            }
            // A ticket opened over a Jira board.
            guard host.hasSuffix(".atlassian.net"),
                  let selected = query.first(where: { $0.name == "selectedIssue" })?.value
            else { return nil }
            return issueKey(selected).map { (.jira, $0) }
        }
    }

    /// `mrg-51` as `MRG-51`.
    private static func issueKey(_ text: String) -> String? {
        text.wholeMatch(of: /[A-Za-z][A-Za-z0-9_]*-[0-9]+/) == nil ? nil : text.uppercased()
    }
}
