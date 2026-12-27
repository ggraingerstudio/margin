import Foundation
import MarginStore

/// Margin's local MCP server (GGS-126): the core, its tools, and the HTTP transport. The app
/// starts it at launch; the `margin-mcp` command passes stdio through to it for apps that only
/// launch commands.
public enum MarginMCP {
    /// The server only ever binds to loopback. Nothing leaves the Mac.
    public static let host = "127.0.0.1"
    /// Tried first; the next free port after it otherwise.
    public static let defaultPort: UInt16 = 7337
    /// Where the running server writes the port it got, for `margin-mcp` to find.
    public static let portDefaultsKey = "mcp.port"
}
