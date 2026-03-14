// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Whispr",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        // NOTE: Verify package URL and product name match the actual qwen3-asr-swift repository
        .package(url: "https://github.com/ivan-digital/qwen3-asr-swift.git", branch: "main"),
        .package(url: "https://github.com/soffes/HotKey.git", from: "0.2.1"),
    ],
    targets: [
        .executableTarget(
            name: "Whispr",
            dependencies: [
                // NOTE: Product name may differ — check qwen3-asr-swift Package.swift for actual product name
                .product(name: "Qwen3ASR", package: "qwen3-asr-swift"),
                "HotKey",
            ],
            path: "Whispr",
            exclude: ["Resources/Info.plist", "Resources/Whispr.entitlements", "Resources/AppIcon.iconset"],
            resources: [
                .copy("Resources/AppIcon.icns"),
            ]
        ),
        .testTarget(
            name: "WhisprTests",
            dependencies: ["Whispr"],
            path: "Tests"
        ),
    ]
)
