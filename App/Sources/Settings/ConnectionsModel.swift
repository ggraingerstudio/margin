import AppKit
import MarginMCP
import MarginStore
import Observation

typealias AIClient = MCPClient.Kind

/// The AI apps the user connected, and the local MCP server they talk to (GGS-126, GGS-127).
/// The server starts with Margin and stops when it quits.
@MainActor
@Observable
final class ConnectionsModel {
    private(set) var clients: [AIClient: MCPClient] = [:]
    private(set) var serverState: MCPHTTPServer.State = .stopped
    /// Apps set up on the Connect screen that's showing, not yet kept with Done.
    private var drafts: Set<AIClient> = []

    @ObservationIgnored private let store: MCPClientStore
    @ObservationIgnored private let server: MCPHTTPServer

    init(database: MarginDatabase, commands: CommandLog, defaults: UserDefaults = .standard) {
        let store = MCPClientStore(defaults: defaults)
        let core = MCPCore(toolbox: MarginTools(database: database, commands: commands), serverVersion: AppInfo.version)
        self.store = store
        server = MCPHTTPServer(core: core, clients: store)
        store.onChange = { [weak self] in
            MainActor.assumeIsolated { self?.reload() }
        }
        server.onStateChange = { [weak self] state in
            MainActor.assumeIsolated { self?.serverChanged(state) }
        }
        reload()
        let saved = UInt16(clamping: defaults.integer(forKey: MarginMCP.portDefaultsKey))
        server.start(port: saved > 0 ? saved : MarginMCP.defaultPort)
    }

    var port: UInt16? {
        if case let .running(port) = serverState {
            return port
        }
        return nil
    }

    var isRunning: Bool {
        port != nil
    }

    /// "Connected", "Not used yet", or nil when the app isn't set up.
    func status(_ kind: AIClient) -> String? {
        guard let client = clients[kind], !drafts.contains(kind) else { return nil }
        guard let lastUsed = client.lastUsed else { return "Set up · not used yet" }
        return "Connected · used \(lastUsed.formatted(.relative(presentation: .named)))"
    }

    /// The Connect screen opened: makes the app a token if it has none.
    func begin(_ kind: AIClient) {
        guard clients[kind] == nil else { return }
        drafts.insert(kind)
        store.save(MCPClient(kind: kind))
        reload()
    }

    /// Cancel: an app set up just now is forgotten again.
    func cancel(_ kind: AIClient) {
        if drafts.remove(kind) != nil {
            store.remove(kind)
            reload()
        }
    }

    func done(_ kind: AIClient) {
        drafts.remove(kind)
    }

    func disconnect(_ kind: AIClient) {
        drafts.remove(kind)
        store.remove(kind)
        reload()
    }

    func setPermission(_ permission: MCPPermission, to isOn: Bool, for kind: AIClient) {
        guard var client = clients[kind] else { return }
        switch permission {
        case .addTodos: client.permissions.addTodos = isOn
        case .read: client.permissions.read = isOn
        case .completeOrDelete: client.permissions.completeOrDelete = isOn
        }
        store.save(client)
        reload()
    }

    /// What to paste into the app's MCP settings. Claude launches a command; the others
    /// talk to the server's address.
    func setup(for kind: AIClient) -> String {
        let token = clients[kind]?.token ?? "…"
        switch kind {
        case .claude:
            return """
            "margin": {
              "command": "\(Self.bridgePath)",
              "args": [\(Self.bridgeArguments(token: token, port: port))]
            }
            """
        case .chatgpt, .other:
            return """
            "margin": {
              "url": "\(address)",
              "headers": { "Authorization": "Bearer \(token)" }
            }
            """
        }
    }

    var address: String {
        "http://\(MarginMCP.host):\(port ?? MarginMCP.defaultPort)/mcp"
    }

    func stop() {
        server.stop()
    }

    /// The bridge's arguments, quoted. In the App Sandbox it can't read Margin's settings to
    /// find the port, so the port goes in the setup; otherwise it reads the port Margin got.
    static func bridgeArguments(token: String, port: UInt16?) -> String {
        #if APPSTORE
            "\"--token\", \"\(token)\", \"--port\", \"\(port ?? MarginMCP.defaultPort)\""
        #else
            "\"--token\", \"\(token)\""
        #endif
    }

    /// `margin-mcp`, inside the app.
    static var bridgePath: String {
        Bundle.main.bundleURL.appending(path: "Contents/MacOS/margin-mcp").path
    }

    private func reload() {
        clients = Dictionary(store.clients.map { ($0.kind, $0) }) { _, last in last }
    }

    private func serverChanged(_ state: MCPHTTPServer.State) {
        serverState = state
        if case let .running(port) = state {
            UserDefaults.standard.set(Int(port), forKey: MarginMCP.portDefaultsKey)
        }
    }
}
