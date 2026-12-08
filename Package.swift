// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "UniKeyMac",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "VietEngine", path: "Sources/VietEngine"),
        .executableTarget(name: "UniKeyMac", dependencies: ["VietEngine"], path: "Sources/UniKeyMac"),
        .executableTarget(name: "EngineTests", dependencies: ["VietEngine"], path: "Sources/EngineTests"),
    ]
)
