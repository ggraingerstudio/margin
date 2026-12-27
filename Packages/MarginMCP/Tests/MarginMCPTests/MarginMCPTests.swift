import Foundation
import MarginKit
import MarginStore
import Testing
@testable import MarginMCP

struct MarginMCPTests {
    @Test func bindsToLoopbackOnly() {
        #expect(MarginMCP.host == "127.0.0.1")
    }
}

/// The protocol: handshake, listing tools, calling them, and turning away what isn't allowed.
struct MCPCoreTests {
    private struct Echo: MCPToolbox {
        var tools: [MCPTool] {
            [
                MCPTool(name: "echo", description: "", inputSchema: [:], needs: .read),
                MCPTool(name: "wipe", description: "", inputSchema: [:], needs: .completeOrDelete),
                MCPTool(name: "fail", description: "", inputSchema: [:], needs: .read),
            ]
        }

        func call(_ name: String, arguments: JSONValue, by _: MCPClient) async throws -> String {
            if name == "fail" {
                throw MCPToolError("Nope")
            }
            return arguments["text"]?.stringValue ?? ""
        }
    }

    private let core = MCPCore(toolbox: Echo(), serverVersion: "1.0")
    private let client = MCPClient(kind: .claude)

    private func send(_ message: JSONValue) async throws -> JSONValue? {
        let body = try JSONEncoder().encode(message)
        return try await core.handle(body, from: client).map { try JSONDecoder().decode(JSONValue.self, from: $0) }
    }

    @Test func initializeAnswersWithToolsCapability() async throws {
        let reply = try #require(try await send([
            "jsonrpc": "2.0", "id": 1, "method": "initialize",
            "params": [
                "protocolVersion": "2025-03-26",
                "capabilities": [:],
                "clientInfo": ["name": "t", "version": "1"],
            ],
        ]))
        #expect(reply["id"] == 1)
        #expect(reply["result"]?["protocolVersion"] == "2025-03-26")
        #expect(reply["result"]?["capabilities"]?["tools"] != nil)
        #expect(reply["result"]?["serverInfo"]?["name"] == "margin")
    }

    @Test func unknownVersionGetsOurs() async throws {
        let reply = try await send([
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": ["protocolVersion": "1999"],
        ])
        #expect(reply?["result"]?["protocolVersion"] == .string(MCPCore.protocolVersion))
    }

    @Test func notificationsGetNoReply() async throws {
        #expect(try await send(["jsonrpc": "2.0", "method": "notifications/initialized"]) == nil)
    }

    @Test func listsTools() async throws {
        let reply = try await send(["jsonrpc": "2.0", "id": "a", "method": "tools/list"])
        guard case let .array(tools) = reply?["result"]?["tools"] else {
            Issue.record("no tools")
            return
        }
        #expect(tools.map { $0["name"] } == ["echo", "wipe", "fail"])
    }

    @Test func callsATool() async throws {
        let reply = try await send([
            "jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": ["name": "echo", "arguments": ["text": "hi"]],
        ])
        #expect(reply?["result"]?["isError"] == false)
        #expect(reply?["result"]?["content"] == [["type": "text", "text": "hi"]])
    }

    @Test func refusesWhatTheSwitchesDontAllow() async throws {
        let reply = try await send(["jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": ["name": "wipe"]])
        #expect(reply?["result"]?["isError"] == true)
        #expect(reply?["result"]?["content"]?[0]?["text"]?.stringValue?.contains("Settings") == true)
    }

    @Test func toolErrorsComeBackAsResults() async throws {
        let reply = try await send(["jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": ["name": "fail"]])
        #expect(reply?["result"]?["isError"] == true)
    }

    @Test func unknownMethodIsAnError() async throws {
        let reply = try await send(["jsonrpc": "2.0", "id": 5, "method": "resources/list"])
        #expect(reply?["error"]?["code"] == -32601)
    }

    @Test func badJSONIsAParseError() async throws {
        let data = try #require(await core.handle(Data("{nope".utf8), from: client))
        let reply = try JSONDecoder().decode(JSONValue.self, from: data)
        #expect(reply["error"]?["code"] == -32700)
    }

    @Test func batchesGetOneReplyEach() async throws {
        let reply = try await send([
            ["jsonrpc": "2.0", "id": 1, "method": "ping"],
            ["jsonrpc": "2.0", "method": "notifications/initialized"],
            ["jsonrpc": "2.0", "id": 2, "method": "ping"],
        ])
        guard case let .array(replies) = reply else {
            Issue.record("not a batch")
            return
        }
        #expect(replies.map { $0["id"] } == [1, 2])
    }
}

struct HTTPRequestTests {
    @Test func readsARequest() {
        let raw = "POST /mcp?x=1 HTTP/1.1\r\nHost: 127.0.0.1\r\nAuthorization: Bearer abc\r\n"
            + "Content-Length: 2\r\n\r\n{}"
        guard case let .complete(request) = HTTPRequest.parse(Data(raw.utf8), maxBody: 100) else {
            Issue.record("not parsed")
            return
        }
        #expect(request.method == "POST")
        #expect(request.path == "/mcp")
        #expect(request.bearerToken == "abc")
        #expect(request.body == Data("{}".utf8))
    }

    @Test func waitsForTheWholeBody() {
        let raw = "POST /mcp HTTP/1.1\r\nContent-Length: 10\r\n\r\n{}"
        #expect(HTTPRequest.parse(Data(raw.utf8), maxBody: 100) == .incomplete)
        #expect(HTTPRequest.parse(Data("POST /mcp HTTP/1.1\r\nHost".utf8), maxBody: 100) == .incomplete)
    }

    @Test func refusesHugeBodies() {
        let raw = "POST /mcp HTTP/1.1\r\nContent-Length: 999\r\n\r\n"
        #expect(HTTPRequest.parse(Data(raw.utf8), maxBody: 100) == .tooLarge)
    }

    @Test func onlyLocalOriginsPass() {
        #expect(MCPHTTPServer.isLocal(origin: "http://localhost:3000"))
        #expect(MCPHTTPServer.isLocal(origin: "http://127.0.0.1"))
        #expect(!MCPHTTPServer.isLocal(origin: "https://evil.example"))
        #expect(!MCPHTTPServer.isLocal(origin: "null"))
    }
}

struct MCPClientStoreTests {
    private func store() -> MCPClientStore {
        MCPClientStore(defaults: UserDefaults(suiteName: "mcp-tests-\(UUID().uuidString)") ?? .standard)
    }

    @Test func findsClientsByToken() {
        let clients = store()
        let claude = MCPClient(kind: .claude)
        clients.save(claude)
        #expect(clients.client(token: claude.token)?.kind == .claude)
        #expect(clients.client(token: "wrong") == nil)
        clients.remove(.claude)
        #expect(clients.client(token: claude.token) == nil)
    }

    @Test func tokensAreLongAndDifferent() {
        let one = MCPClient.newToken()
        #expect(one.count == 64)
        #expect(one != MCPClient.newToken())
    }

    @Test func defaultPermissions() {
        let permissions = MCPPermissions()
        #expect(permissions.allows(.addTodos))
        #expect(permissions.allows(.read))
        #expect(!permissions.allows(.completeOrDelete))
    }
}

/// The real tools, against a database in memory.
struct MarginToolsTests {
    private let database: MarginDatabase
    private let tools: MarginTools
    private let core: MCPCore
    private let client = MCPClient(kind: .chatgpt, permissions: MCPPermissions(completeOrDelete: true))

    init() throws {
        database = try MarginDatabase.inMemory()
        tools = MarginTools(database: database, commands: CommandLog(database))
        core = MCPCore(toolbox: tools, serverVersion: "test")
    }

    private func call(_ name: String, _ arguments: JSONValue = [:]) async throws -> JSONValue {
        let text = try await tools.call(name, arguments: arguments, by: client)
        return try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }

    @Test func addsATodoToTodayMarkedAsFromTheApp() async throws {
        let added = try await call("add_todo", ["text": "Call Dana !high"])
        #expect(added["added"]?["list"] == "Today")
        #expect(added["added"]?["urgent"] == true)
        let today = try #require(try await database.listNow(TaskList.todayID))
        let item = try #require(today.rows.first?.item)
        #expect(item.text == "Call Dana")
        #expect(item.source == .mcp(app: "ChatGPT"))
    }

    @Test func addsToANamedList() async throws {
        let id = UUID()
        try await CommandLog(database).perform(.addList(id: id, title: "Groceries"))
        let added = try await call("add_todo", ["text": "Milk", "list": "groceries"])
        #expect(added["added"]?["list"] == "Groceries")
        let list = try await call("get_list", ["list": .string(id.uuidString)])
        #expect(list["lines"]?[0]?["text"] == "Milk")
        #expect(list["lines"]?[0]?["addedBy"] == "ChatGPT")
    }

    @Test func listsListsAndFindsThings() async throws {
        _ = try await call("add_todo", ["text": "Renew passport"])
        _ = try await call("add_note", ["title": "Passport photos", "body": "Booth on 5th"])
        let lists = try await call("list_lists")
        #expect((lists["lists"]?.arrayCount ?? 0) >= 1)
        let found = try await call("search", ["query": "passp"])
        #expect(found["notes"]?.arrayCount == 1)
        #expect(found["todos"]?.arrayCount == 1)
        let upNext = try await call("get_up_next")
        #expect(upNext["upNext"]?.arrayCount == 1)
    }

    @Test func completesAndDeletes() async throws {
        let added = try await call("add_todo", ["text": "Ship it"])
        let id = try #require(added["added"]?["id"])
        let done = try await call("complete_todo", ["id": id])
        #expect(done["completed"]?["text"] == "Ship it")
        let again = try await call("complete_todo", ["id": id])
        #expect(again["alreadyDone"] != nil)
        _ = try await call("delete_todo", ["id": id])
        let uuid = try #require(UUID(uuidString: id.stringValue ?? ""))
        #expect(try await database.itemNow(uuid) == nil)
    }

    @Test func unknownThingsSayWhat() async throws {
        await #expect(throws: MCPToolError.self) { try await call("get_list", ["list": "Nope nope"]) }
        await #expect(throws: MCPToolError.self) { try await call("complete_todo", ["id": "not-an-id"]) }
        await #expect(throws: MCPToolError.self) { try await call("add_todo", [:]) }
    }

    @Test func readOffMeansNoReading() async throws {
        var limited = client
        limited.permissions.read = false
        let message: JSONValue = ["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": ["name": "list_lists"]]
        let data = try #require(try await core.handle(JSONEncoder().encode(message), from: limited))
        let reply = try JSONDecoder().decode(JSONValue.self, from: data)
        #expect(reply["result"]?["isError"] == true)
    }
}

private extension JSONValue {
    var arrayCount: Int? {
        if case let .array(array) = self {
            return array.count
        }
        return nil
    }

    subscript(index: Int) -> JSONValue? {
        if case let .array(array) = self, array.indices.contains(index) {
            return array[index]
        }
        return nil
    }
}
