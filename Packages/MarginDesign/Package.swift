// swift-tools-version: 6.0
// MarginDesign: tokens generated from Figma variables, fonts, button styles, motion curves.
import PackageDescription

let package = Package(
    name: "MarginDesign",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MarginDesign", targets: ["MarginDesign"]),
    ],
    targets: [
        .target(name: "MarginDesign"),
        .testTarget(name: "MarginDesignTests", dependencies: ["MarginDesign"]),
    ]
)
