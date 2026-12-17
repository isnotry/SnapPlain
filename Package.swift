// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SnapPlain",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "SnapPlain", targets: ["SnapPlain"])
    ],
    targets: [
        .target(
            name: "SnapPlainCore",
            path: "Sources/SnapPlainCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "SnapPlain",
            dependencies: ["SnapPlainCore"],
            path: "Sources/SnapPlain",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // 命令行工具链（CLT）不带 XCTest，用可执行目标跑自检：swift run SnapPlainCoreTests
        .executableTarget(
            name: "SnapPlainCoreTests",
            dependencies: ["SnapPlainCore"],
            path: "Tests/SnapPlainCoreTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)