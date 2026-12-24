// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Glup",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", .upToNextMajor(from: "2.0.0")),
    ],
    targets: [
        .target(name: "GlupCore"),
        .executableTarget(
            name: "Glup",
            dependencies: [
                "GlupCore",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
            ]
        ),
        .testTarget(name: "GlupCoreTests", dependencies: ["GlupCore"]),
    ]
)
