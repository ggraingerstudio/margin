// swift-tools-version: 6.0
// MarginMCP: local MCP server, tool definitions, per-app permissions.
// No outside dependencies: MCP over JSON-RPC is small enough to speak directly (GGS-126).
import PackageDescription

let package = Package(
    name: "MarginMCP",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MarginMCP", targets: ["MarginMCP"]),
        .executable(name: "margin-mcp", targets: ["margin-mcp"]),
    ],
    dependencies: [
        .package(path: "../MarginKit"),
        .package(path: "../MarginStore"),
    ],
    targets: [
        .target(name: "MarginMCP", dependencies: ["MarginKit", "MarginStore"]),
        // Passes stdio through to the app's server, for apps that only launch commands.
        .executableTarget(name: "margin-mcp"),
        .testTarget(name: "MarginMCPTests", dependencies: ["MarginMCP", "MarginKit", "MarginStore"]),
    ]
)
