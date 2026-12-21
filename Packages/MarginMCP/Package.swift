// swift-tools-version: 6.0
// MarginMCP: local MCP server, tool definitions, per-app permissions.
// The MCP Swift SDK is added in GGS-126, not before.
import PackageDescription

let package = Package(
    name: "MarginMCP",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MarginMCP", targets: ["MarginMCP"]),
    ],
    dependencies: [
        .package(path: "../MarginStore"),
    ],
    targets: [
        .target(name: "MarginMCP", dependencies: ["MarginStore"]),
        .testTarget(name: "MarginMCPTests", dependencies: ["MarginMCP"]),
    ]
)
