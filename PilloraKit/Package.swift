// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PilloraKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "Features", targets: ["Features"]),
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
        .library(name: "Domain", targets: ["Domain"]),
        .library(name: "Persistence", targets: ["Persistence"]),
        .library(name: "Reminders", targets: ["Reminders"]),
    ],
    targets: [
        .target(name: "Domain"),
        .target(name: "Persistence", dependencies: ["Domain"]),
        .target(
            name: "Reminders", dependencies: ["Domain", "Persistence"], resources: [.process("Resources")]),
        .target(name: "DesignSystem"),
        .target(
            name: "Features", dependencies: ["DesignSystem", "Domain", "Persistence", "Reminders"],
            resources: [.process("Resources")]),
        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
        .testTarget(name: "PersistenceTests", dependencies: ["Domain", "Persistence"]),
        .testTarget(name: "RemindersTests", dependencies: ["Domain", "Persistence", "Reminders"]),
    ]
)
