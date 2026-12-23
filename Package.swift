// swift-tools-version: 6.0
import PackageDescription

// The offline tools and command-line filter have no GUI or network dependency.
let package = Package(
    name: "OneclickAI",
    defaultLocalization: "zh-Hans",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "OneclickCore", targets: ["OneclickCore"]),
        .executable(name: "oneclick", targets: ["OneclickCLI"]),
    ],
    targets: [
        .target(name: "OneclickCore"),
        .executableTarget(name: "OneclickCLI", dependencies: ["OneclickCore"]),
        .testTarget(name: "OneclickCoreTests", dependencies: ["OneclickCore"]),
    ]
)

#if os(macOS)
package.products.append(.executable(name: "OneclickAI", targets: ["OneclickAI"]))
package.dependencies.append(.package(path: "Vendor/KeyboardShortcuts"))
package.targets.append(contentsOf: [
    .executableTarget(
        name: "OneclickAI",
        dependencies: [
            "OneclickCore",
            .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
        ],
        resources: [.process("Resources")],
        linkerSettings: [
            .linkedFramework("ApplicationServices"),
            .linkedFramework("Carbon"),
        ]
    ),
    .testTarget(name: "OneclickAITests", dependencies: ["OneclickAI"]),
])
#endif
