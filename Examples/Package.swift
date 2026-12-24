// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OfflineDemo",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(name: "OneclickAI", path: "..")
    ],
    targets: [
        .executableTarget(
            name: "OfflineDemo",
            dependencies: [
                .product(name: "OneclickCore", package: "OneclickAI"),
                .product(name: "OneclickReview", package: "OneclickAI")
            ],
            path: ".",
            sources: ["OfflineDemo.swift"]
        )
    ]
)
