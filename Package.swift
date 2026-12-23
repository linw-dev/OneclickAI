// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OneclickAI",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .executable(name: "OneclickAI", targets: ["OneclickAI"]),
    ],
    dependencies: [
        .package(path: "Vendor/KeyboardShortcuts"),
    ],
    targets: [
        .executableTarget(
            name: "OneclickAI",
            dependencies: [
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
            ],
            path: "Sources/OneclickAI",
            resources: [
                .process("Resources"),
            ],
            linkerSettings: [
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
            ]
        ),
        .testTarget(name: "OneclickAITests", dependencies: ["OneclickAI"]),
    ]
)
