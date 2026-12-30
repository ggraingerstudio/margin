// margin-mcp: for AI apps that only launch commands (Claude Desktop, for one). Reads MCP
// messages from stdin, one per line, hands each to the server inside the running Margin app,
// and writes the replies to stdout. Margin itself does the work; this only carries messages.
//
//     margin-mcp --token <token> [--port 7337]
//
// The token comes from Margin → Settings → Connections. MARGIN_TOKEN works too.

import Foundation

let arguments = CommandLine.arguments
func value(after flag: String) -> String? {
    arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
}

let token = value(after: "--token") ?? ProcessInfo.processInfo.environment["MARGIN_TOKEN"] ?? ""
// The port Margin got, written by the app; 7337 when it can't be read.
let savedPort = (CFPreferencesCopyAppValue("mcp.port" as CFString, "studio.ggrainger.margin" as CFString) as? Int) ?? 0
let port = value(after: "--port").flatMap(Int.init) ?? (savedPort > 0 ? savedPort : 7337)
let endpoint = URL(string: "http://127.0.0.1:\(port)/mcp") ?? URL(fileURLWithPath: "/")

func write(_ data: Data) {
    var line = data
    line.append(0x0A)
    FileHandle.standardOutput.write(line)
}

/// A JSON-RPC error for a message that had an id, so the app isn't left waiting.
func failure(for message: Data, _ text: String) -> Data? {
    guard let object = try? JSONSerialization.jsonObject(with: message) as? [String: Any],
          let id = object["id"]
    else { return nil }
    let reply: [String: Any] = ["jsonrpc": "2.0", "id": id, "error": ["code": -32000, "message": text]]
    return try? JSONSerialization.data(withJSONObject: reply)
}

func forward(_ message: Data) async {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.httpBody = message
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.timeoutInterval = 30
    do {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 200, !data.isEmpty {
            write(data)
        } else if status != 202, let reply = failure(
            for: message,
            String(bytes: data, encoding: .utf8) ?? "Margin said no."
        ) {
            write(reply)
        }
    } catch {
        if let reply = failure(for: message, "Margin isn't running. Open Margin, then try again.") {
            write(reply)
        }
    }
}

if token.isEmpty {
    FileHandle.standardError
        .write(Data("margin-mcp: no token. Copy the setup from Margin → Settings → Connections.\n".utf8))
    exit(64)
}

// One message at a time, in order, like the app sent them.
while let line = readLine(strippingNewline: true) {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { continue }
    await forward(Data(trimmed.utf8))
}
