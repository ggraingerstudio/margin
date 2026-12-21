// swift-tools-version: 6.0
// MarginStore: GRDB database, migrations, FTS5 search, observation, undo log.
import PackageDescription

let package = Package(
    name: "MarginStore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MarginStore", targets: ["MarginStore"]),
    ],
    dependencies: [
        .package(path: "../MarginKit"),
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.12.1"),
    ],
    targets: [
        .target(
            name: "MarginStore",
            dependencies: [
                "MarginKit",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .testTarget(name: "MarginStoreTests", dependencies: ["MarginStore"]),
    ]
)
