// swift-tools-version: 6.0
// MarginKit: models, capture parser, dot ranking, template stamping, outline ops.
// Foundation only. No AppKit, SwiftUI or GRDB, so it builds and tests on Linux.
import PackageDescription

let package = Package(
    name: "MarginKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MarginKit", targets: ["MarginKit"]),
    ],
    targets: [
        .target(name: "MarginKit"),
        .testTarget(name: "MarginKitTests", dependencies: ["MarginKit"]),
    ]
)
