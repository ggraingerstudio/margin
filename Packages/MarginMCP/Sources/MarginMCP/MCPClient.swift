import Foundation

/// The three switches each AI app gets (Figma H3.2 52:8215). `addTodos` covers adding and
/// changing anything; `completeOrDelete` covers checking off, skipping and deleting.
public enum MCPPermission: String, Codable, CaseIterable, Sendable {
    case addTodos
    case read
    case completeOrDelete

    /// "add to-dos", to finish "hasn't let ChatGPT …".
    var phrase: String {
        switch self {
        case .addTodos: "add or change to-dos, notes and lists"
        case .read: "read lists and notes"
        case .completeOrDelete: "check off, skip or delete things"
        }
    }
}

public struct MCPPermissions: Codable, Hashable, Sendable {
    /// On out of the box. What it adds says "from <app>".
    public var addTodos = true
    public var read = true
    /// Off out of the box.
    public var completeOrDelete = false

    public init(addTodos: Bool = true, read: Bool = true, completeOrDelete: Bool = false) {
        self.addTodos = addTodos
        self.read = read
        self.completeOrDelete = completeOrDelete
    }

    public func allows(_ permission: MCPPermission) -> Bool {
        switch permission {
        case .addTodos: addTodos
        case .read: read
        case .completeOrDelete: completeOrDelete
        }
    }
}

/// An AI app the user connected. Its token is how the server knows which app is asking.
public struct MCPClient: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case claude
        case chatgpt
        case other

        public var name: String {
            switch self {
            case .claude: "Claude"
            case .chatgpt: "ChatGPT"
            case .other: "Another app"
            }
        }

        /// What goes after `mcp:` in `Item.Source`.
        public var sourceName: String {
            switch self {
            case .claude: "Claude"
            case .chatgpt: "ChatGPT"
            case .other: "AI app"
            }
        }
    }

    public var kind: Kind
    public var token: String
    public var permissions: MCPPermissions
    public var lastUsed: Date?

    public var id: Kind {
        kind
    }

    public var name: String {
        kind.name
    }

    public init(kind: Kind, token: String = MCPClient.newToken(), permissions: MCPPermissions = MCPPermissions()) {
        self.kind = kind
        self.token = token
        self.permissions = permissions
    }

    /// 32 random bytes as hex.
    public static func newToken() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0 ..< 32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &generator)) }
            .joined()
    }
}

/// The connected apps, kept in UserDefaults. Safe from any thread: the server reads it on its
/// own queue while Settings changes it.
public final class MCPClientStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let lock = NSLock()
    private static let key = "mcp.clients.v1"
    /// Called on the main queue after any change, including a client being used.
    public var onChange: (@Sendable () -> Void)?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var clients: [MCPClient] {
        lock.withLock { load() }
    }

    public func client(_ kind: MCPClient.Kind) -> MCPClient? {
        clients.first { $0.kind == kind }
    }

    /// The client `token` belongs to. Compared in constant time.
    public func client(token: String) -> MCPClient? {
        clients.first { Self.same($0.token, token) }
    }

    public func save(_ client: MCPClient) {
        lock.withLock {
            var all = load().filter { $0.kind != client.kind }
            all.append(client)
            store(all)
        }
        notify()
    }

    public func remove(_ kind: MCPClient.Kind) {
        lock.withLock { store(load().filter { $0.kind != kind }) }
        notify()
    }

    /// Marks the app as having just asked something, for "Connected" in Settings.
    public func touch(_ kind: MCPClient.Kind, at date: Date = Date()) {
        let changed = lock.withLock {
            var all = load()
            guard let index = all.firstIndex(where: { $0.kind == kind }) else { return false }
            // Once a minute is plenty for a status line.
            if let last = all[index].lastUsed, date.timeIntervalSince(last) < 60 {
                return false
            }
            all[index].lastUsed = date
            store(all)
            return true
        }
        if changed {
            notify()
        }
    }

    private func load() -> [MCPClient] {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([MCPClient].self, from: $0) } ?? []
    }

    private func store(_ clients: [MCPClient]) {
        defaults.set(try? JSONEncoder().encode(clients), forKey: Self.key)
    }

    private func notify() {
        guard let onChange else { return }
        DispatchQueue.main.async(execute: onChange)
    }

    private static func same(_ lhs: String, _ rhs: String) -> Bool {
        let left = Array(lhs.utf8)
        let right = Array(rhs.utf8)
        guard left.count == right.count else { return false }
        return zip(left, right).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }
}
