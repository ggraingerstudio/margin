import Foundation

/// The five places in the global nav row, left to right.
public enum PanelSection: String, CaseIterable, Sendable {
    case search
    case lists
    case home
    case notes
    case settings

    /// The three that also float under the notch as Quick actions.
    public static let quickActions: [PanelSection] = [.lists, .home, .notes]
}

/// One screen in the panel.
public enum PanelRoute: Hashable, Sendable {
    case search
    case lists
    case list(id: String)
    case home
    case notes
    case note(id: String)
    case settings
    /// Settings → Connections → one AI app (`claude`, `chatgpt`, `other`).
    case connect(client: String)
    /// Settings → Send feedback.
    case feedback

    /// The nav item this screen belongs to.
    public var section: PanelSection {
        switch self {
        case .search: .search
        case .lists, .list: .lists
        case .home: .home
        case .notes, .note: .notes
        case .settings, .connect, .feedback: .settings
        }
    }

    /// The first screen of a section.
    public init(_ section: PanelSection) {
        self = switch section {
        case .search: .search
        case .lists: .lists
        case .home: .home
        case .notes: .notes
        case .settings: .settings
        }
    }

    /// Parses a `margin://` link: `margin://home`, `margin://lists`, `margin://list/<id>`,
    /// `margin://notes`, `margin://note/<id>`, `margin://search` or `margin://settings`.
    /// Returns nil for anything else.
    public init?(link: URL) {
        guard link.scheme?.lowercased() == "margin", let host = link.host?.lowercased() else { return nil }
        let path = link.pathComponents.filter { $0 != "/" }
        switch (host, path.count) {
        case ("list", 1): self = .list(id: path[0])
        case ("note", 1): self = .note(id: path[0])
        case (_, 0):
            guard let section = PanelSection(rawValue: host) else { return nil }
            self.init(section)
        default: return nil
        }
    }
}

/// The panel's screen stack. It outlives closing the panel, so reopening shows the last screen.
public struct PanelRouter: Equatable, Sendable {
    /// Never empty; the last element is showing.
    public private(set) var stack: [PanelRoute]

    public init(_ route: PanelRoute = .home) {
        stack = Self.stack(for: route)
    }

    public var current: PanelRoute {
        stack[stack.count - 1]
    }

    public var canGoBack: Bool {
        stack.count > 1
    }

    /// Jumps to `route`, replacing the stack. Details keep their index underneath, so Back
    /// works even when a link opened them.
    public mutating func go(to route: PanelRoute) {
        stack = Self.stack(for: route)
    }

    /// Opens `route` on top of the current screen (Lists → a list, Search → a note).
    public mutating func push(_ route: PanelRoute) {
        guard route != current else { return }
        stack.append(route)
    }

    public mutating func back() {
        guard canGoBack else { return }
        stack.removeLast()
    }

    private static func stack(for route: PanelRoute) -> [PanelRoute] {
        let root = PanelRoute(route.section)
        return route == root ? [root] : [root, route]
    }
}
