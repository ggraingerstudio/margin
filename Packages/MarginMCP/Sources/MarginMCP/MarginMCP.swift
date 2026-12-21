import Foundation
import MarginStore

/// Margin's local MCP server. Implemented in GGS-126.
public enum MarginMCP {
    /// The server only ever binds to loopback. Nothing leaves the Mac.
    public static let host = "127.0.0.1"
}
