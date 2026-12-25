// swift-tools-version: 6.0
import PackageDescription

// The offline tools and command-line filter have no GUI or network dependency.
let package = Package(
    name: "OneclickAI",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "OneclickCore", targets: ["OneclickCore"]),
        .library(name: "OneclickReview", targets: ["OneclickReview"]),
        .executable(name: "oneclick", targets: ["OneclickCLI"]),
    ],
    targets: [
        .target(name: "OneclickCore"),
        .target(name: "OneclickReview"),
        .executableTarget(name: "OneclickCLI", dependencies: ["OneclickCore", "OneclickReview"]),
        .testTarget(name: "OneclickCoreTests", dependencies: ["OneclickCore"]),
        .testTarget(name: "OneclickReviewTests", dependencies: ["OneclickReview"]),
    ]
)

#if os(macOS)
package.products.append(.executable(name: "OneclickAI", targets: ["OneclickAI"]))
// A versioned SwiftPM dependency cannot itself depend on a path package.
// Keep the vendored sources in a separate target used only by the app.
package.targets.append(contentsOf: [
    .target(
        name: "KeyboardShortcuts",
        path: "Vendor/KeyboardShortcuts/Sources/KeyboardShortcuts",
        resources: [.process("Localization")],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ),
    .executableTarget(
        name: "OneclickAI",
        dependencies: [
            "OneclickCore",
            "OneclickReview",
            "KeyboardShortcuts",
        ],
        resources: [.process("Resources")],
        linkerSettings: [
            .linkedFramework("ApplicationServices"),
            .linkedFramework("Carbon"),
        ]
    ),
    .testTarget(name: "OneclickAITests", dependencies: ["OneclickAI", "OneclickCore", "OneclickReview"]),
])
#endif
