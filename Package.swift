// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Wormhole",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", .upToNextMajor(from: "2.0.0")),
    ],
    targets: [
        .target(name: "WormholeCore"),
        .executableTarget(
            name: "Wormhole",
            dependencies: [
                "WormholeCore",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
            ]
        ),
        .testTarget(name: "WormholeCoreTests", dependencies: ["WormholeCore"]),
    ]
)
