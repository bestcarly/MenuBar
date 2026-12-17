// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MenuBar",
    platforms: [
        .macOS("27.0")
    ],
    targets: [
        .executableTarget(
            name: "MenuBar",
            path: "Sources/MenuBar",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "MenuBarTests",
            dependencies: ["MenuBar"],
            path: "Tests/MenuBarTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
