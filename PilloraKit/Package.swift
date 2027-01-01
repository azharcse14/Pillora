// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PilloraKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "Features", targets: ["Features"])
    ],
    targets: [
        .target(name: "Domain"),
        .target(name: "DesignSystem"),
        .target(name: "Features", dependencies: ["DesignSystem"], resources: [.process("Resources")]),
        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
    ]
)
