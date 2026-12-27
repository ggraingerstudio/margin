import Foundation
import Network
import os

/// MCP's Streamable HTTP transport, the simple way: `POST /mcp` with one JSON-RPC message or a
/// batch, answered with JSON. No server-sent events: Margin never starts a conversation.
///
/// Binds to 127.0.0.1 only, so nothing off the Mac can reach it. Each app proves who it is with
/// its token (`Authorization: Bearer …`), and requests from web pages are turned away by their
/// `Origin`, so a site can't reach the server through the browser.
public final class MCPHTTPServer: @unchecked Sendable {
    public enum State: Equatable, Sendable {
        case stopped
        case starting
        case running(port: UInt16)
        case failed(String)
    }

    private let core: MCPCore
    private let clients: MCPClientStore
    private let queue = DispatchQueue(label: "studio.ggrainger.margin.mcp")
    private var listener: NWListener?
    private let log = Logger(subsystem: "studio.ggrainger.margin", category: "mcp")
    /// Called on the main queue.
    public var onStateChange: (@Sendable (State) -> Void)?
    public private(set) var state: State = .stopped {
        didSet {
            let state = state
            if let onStateChange {
                DispatchQueue.main.async { onStateChange(state) }
            }
        }
    }

    static let maxBody = 1 << 20

    public init(core: MCPCore, clients: MCPClientStore) {
        self.core = core
        self.clients = clients
    }

    /// Listens on `port`, or the next free one after it (up to ten tries).
    public func start(port: UInt16) {
        queue.async { self.listen(on: port, triesLeft: 10) }
    }

    public func stop() {
        queue.async {
            self.listener?.cancel()
            self.listener = nil
            self.state = .stopped
        }
    }

    private func listen(on port: UInt16, triesLeft: Int) {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: nwPort)
        parameters.allowLocalEndpointReuse = true
        do {
            let listener = try NWListener(using: parameters)
            listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
            listener.stateUpdateHandler = { [weak self] update in
                guard let self else { return }
                switch update {
                case .ready:
                    state = .running(port: port)
                    log.info("MCP server on 127.0.0.1:\(port)")
                case let .failed(error):
                    listener.cancel()
                    if triesLeft > 1, case .posix(.EADDRINUSE) = error {
                        listen(on: port + 1, triesLeft: triesLeft - 1)
                    } else {
                        state = .failed(error.localizedDescription)
                    }
                default:
                    break
                }
            }
            self.listener = listener
            state = .starting
            listener.start(queue: queue)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    // MARK: Connections

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    private func receive(on connection: NWConnection, buffer: Data) {
        connection
            .receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
                guard let self else { return }
                var buffer = buffer
                if let data {
                    buffer.append(data)
                }
                switch HTTPRequest.parse(buffer, maxBody: Self.maxBody) {
                case let .complete(request):
                    respond(to: request, on: connection)
                case .incomplete where !isComplete && error == nil:
                    receive(on: connection, buffer: buffer)
                case .tooLarge:
                    send(HTTPResponse(status: 413, text: "Too large"), on: connection)
                default:
                    send(HTTPResponse(status: 400, text: "Bad request"), on: connection)
                }
            }
    }

    private func respond(to request: HTTPRequest, on connection: NWConnection) {
        guard request.path == "/mcp" else {
            return send(HTTPResponse(status: 404, text: "Not found"), on: connection)
        }
        if let origin = request.headers["origin"], !Self.isLocal(origin: origin) {
            return send(HTTPResponse(status: 403, text: "Requests from web pages aren't allowed"), on: connection)
        }
        guard request.method == "POST" else {
            var response = HTTPResponse(status: 405, text: "Use POST")
            response.headers["Allow"] = "POST"
            return send(response, on: connection)
        }
        guard let token = request.bearerToken, let client = clients.client(token: token) else {
            return send(
                HTTPResponse(status: 401, text: "Connect this app in Margin → Settings → Connections"),
                on: connection
            )
        }
        clients.touch(client.kind)
        let core = core
        Task {
            let reply = await core.handle(request.body, from: client)
            let response = reply.map { HTTPResponse(status: 200, json: $0) } ?? HTTPResponse(status: 202, text: "")
            self.queue.async { self.send(response, on: connection) }
        }
    }

    private func send(_ response: HTTPResponse, on connection: NWConnection) {
        connection.send(content: response.data, completion: .contentProcessed { _ in connection.cancel() })
    }

    /// Apps send no `Origin`; a browser always does. Only the Mac itself passes.
    static func isLocal(origin: String) -> Bool {
        guard let host = URL(string: origin)?.host?.lowercased() else { return false }
        return host == "localhost" || host == "127.0.0.1" || host == "[::1]" || host == "::1"
    }
}

/// Just enough HTTP/1.1 to read one request.
struct HTTPRequest: Equatable {
    var method: String
    var path: String
    /// Lowercased names.
    var headers: [String: String]
    var body: Data

    enum Parsed: Equatable {
        case complete(HTTPRequest)
        case incomplete
        case invalid
        case tooLarge
    }

    var bearerToken: String? {
        guard let value = headers["authorization"], value.lowercased().hasPrefix("bearer ") else { return nil }
        return String(value.dropFirst("bearer ".count)).trimmingCharacters(in: .whitespaces)
    }

    static func parse(_ data: Data, maxBody: Int) -> Parsed {
        guard let end = data.firstRange(of: Data("\r\n\r\n".utf8)) else {
            return data.count > 16 * 1024 ? .invalid : .incomplete
        }
        guard let head = String(bytes: data[data.startIndex ..< end.lowerBound], encoding: .utf8)
        else { return .invalid }
        var lines = head.components(separatedBy: "\r\n")
        let start = lines.removeFirst().split(separator: " ")
        guard start.count >= 2 else { return .invalid }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            headers[name] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = headers["content-length"].flatMap(Int.init) ?? 0
        guard length <= maxBody else { return .tooLarge }
        let body = data[end.upperBound...]
        guard body.count >= length else { return .incomplete }
        let path = String(start[1]).split(separator: "?").first.map(String.init) ?? "/"
        return .complete(HTTPRequest(
            method: String(start[0]).uppercased(),
            path: path,
            headers: headers,
            body: Data(body.prefix(length))
        ))
    }
}

struct HTTPResponse {
    var status: Int
    var headers: [String: String] = [:]
    var body: Data

    init(status: Int, text: String) {
        self.status = status
        body = Data(text.utf8)
        headers["Content-Type"] = "text/plain; charset=utf-8"
    }

    init(status: Int, json: Data) {
        self.status = status
        body = json
        headers["Content-Type"] = "application/json"
    }

    var data: Data {
        let reason = [
            200: "OK",
            202: "Accepted",
            400: "Bad Request",
            401: "Unauthorized",
            403: "Forbidden",
            404: "Not Found",
            405: "Method Not Allowed",
            413: "Payload Too Large",
        ][status] ?? "Error"
        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        var all = headers
        all["Content-Length"] = String(body.count)
        all["Connection"] = "close"
        for (name, value) in all.sorted(by: { $0.key < $1.key }) {
            head += "\(name): \(value)\r\n"
        }
        return Data((head + "\r\n").utf8) + body
    }
}
