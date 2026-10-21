// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Wormhole",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "WormholeCore"),
        .executableTarget(
            name: "Wormhole",
            dependencies: ["WormholeCore"]
        ),
        .testTarget(name: "WormholeCoreTests", dependencies: ["WormholeCore"]),
    ]
)
