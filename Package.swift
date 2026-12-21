// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "KeyFork",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "Core"),
        .executableTarget(name: "KeyFork", dependencies: ["Core"]),
        .executableTarget(name: "CoreTests", dependencies: ["Core"], path: "Tests/CoreTests")
    ]
)
