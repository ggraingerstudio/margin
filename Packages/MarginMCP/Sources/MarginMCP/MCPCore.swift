import Foundation

/// A tool an AI app can call.
public struct MCPTool: Sendable {
    public var name: String
    public var description: String
    /// JSON Schema for the arguments.
    public var inputSchema: JSONValue
    /// The switch it needs on, for that app.
    public var needs: MCPPermission

    public init(name: String, description: String, inputSchema: JSONValue, needs: MCPPermission) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
        self.needs = needs
    }
}

/// Something a tool couldn't do, in words the AI app shows its user.
public struct MCPToolError: Error, Equatable, Sendable {
    public var message: String

    public init(_ message: String) {
        self.message = message
    }
}

/// Runs tools. `MarginTools` is the real one; tests use their own.
public protocol MCPToolbox: Sendable {
    var tools: [MCPTool] { get }
    /// The result, as text the AI reads (usually JSON).
    func call(_ name: String, arguments: JSONValue, by client: MCPClient) async throws -> String
}

/// The Model Context Protocol over JSON-RPC 2.0: what any transport hands a message to.
/// Answers `initialize`, `ping`, `tools/list` and `tools/call`; ignores notifications.
public struct MCPCore: Sendable {
    public static let protocolVersion = "2025-06-18"
    /// Versions Margin answers in, newest first.
    static let supportedVersions = ["2025-06-18", "2025-03-26", "2024-11-05"]

    let toolbox: any MCPToolbox
    let serverVersion: String

    public init(toolbox: any MCPToolbox, serverVersion: String) {
        self.toolbox = toolbox
        self.serverVersion = serverVersion
    }

    /// The reply to one message, or nil when it needs none (a notification). `body` may be
    /// one message or a batch.
    public func handle(_ body: Data, from client: MCPClient) async -> Data? {
        guard let message = try? JSONDecoder().decode(JSONValue.self, from: body) else {
            return Self.encode(Self.error(id: .null, code: -32700, "Parse error"))
        }
        if case let .array(batch) = message {
            var replies: [JSONValue] = []
            for one in batch {
                if let reply = await reply(to: one, from: client) {
                    replies.append(reply)
                }
            }
            return replies.isEmpty ? nil : Self.encode(.array(replies))
        }
        return await reply(to: message, from: client).map(Self.encode)
    }

    func reply(to message: JSONValue, from client: MCPClient) async -> JSONValue? {
        guard let method = message["method"]?.stringValue else {
            // A response to something we never ask; nothing to say.
            return message["id"] == nil ? nil : Self.error(id: message["id"] ?? .null, code: -32600, "Invalid request")
        }
        guard let id = message["id"] else { return nil }
        let params = message["params"] ?? .object([:])
        switch method {
        case "initialize":
            return Self.result(id: id, initialize(params))
        case "ping":
            return Self.result(id: id, .object([:]))
        case "tools/list":
            return Self.result(id: id, ["tools": .array(toolbox.tools.map(Self.describe))])
        case "tools/call":
            return await callTool(id: id, params, from: client)
        default:
            return Self.error(id: id, code: -32601, "Method not found: \(method)")
        }
    }

    private func initialize(_ params: JSONValue) -> JSONValue {
        let asked = params["protocolVersion"]?.stringValue ?? Self.protocolVersion
        let version = Self.supportedVersions.contains(asked) ? asked : Self.protocolVersion
        return [
            "protocolVersion": .string(version),
            "capabilities": ["tools": ["listChanged": false]],
            "serverInfo": ["name": "margin", "title": "Margin", "version": .string(serverVersion)],
            "instructions": """
            Margin is the user's to-do and notes app on their Mac. Add to-dos in plain words: dates \
            ("fri", "tomorrow 3pm"), "!high" for urgent and "#list" work as they do when the user types. \
            Lists and to-dos have ids; pass them back to get_list and complete_todo.
            """,
        ]
    }

    private func callTool(id: JSONValue, _ params: JSONValue, from client: MCPClient) async -> JSONValue {
        guard let name = params["name"]?.stringValue else {
            return Self.error(id: id, code: -32602, "Missing tool name")
        }
        guard let tool = toolbox.tools.first(where: { $0.name == name }) else {
            return Self.error(id: id, code: -32602, "Unknown tool: \(name)")
        }
        guard client.permissions.allows(tool.needs) else {
            return Self.result(id: id, Self.toolResult(
                "Margin's user hasn't let \(client.name) \(tool.needs.phrase). They can turn it on in "
                    + "Margin → Settings → Connections → \(client.name).",
                isError: true
            ))
        }
        do {
            let text = try await toolbox.call(name, arguments: params["arguments"] ?? .object([:]), by: client)
            return Self.result(id: id, Self.toolResult(text, isError: false))
        } catch let error as MCPToolError {
            return Self.result(id: id, Self.toolResult(error.message, isError: true))
        } catch {
            return Self.result(
                id: id,
                Self.toolResult("Margin couldn't do that: \(error.localizedDescription)", isError: true)
            )
        }
    }

    // MARK: JSON-RPC

    static func describe(_ tool: MCPTool) -> JSONValue {
        ["name": .string(tool.name), "description": .string(tool.description), "inputSchema": tool.inputSchema]
    }

    static func toolResult(_ text: String, isError: Bool) -> JSONValue {
        ["content": [["type": "text", "text": .string(text)]], "isError": .bool(isError)]
    }

    static func result(id: JSONValue, _ result: JSONValue) -> JSONValue {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    static func error(id: JSONValue, code: Int, _ message: String) -> JSONValue {
        ["jsonrpc": "2.0", "id": id, "error": ["code": .number(Double(code)), "message": .string(message)]]
    }

    static func encode(_ value: JSONValue) -> Data {
        (try? JSONEncoder.mcp.encode(value)) ?? Data("null".utf8)
    }
}
