// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Abyssward",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "AbysswardCore",
            targets: ["AbysswardCore"]
        ),
        .executable(
            name: "AbysswardApp",
            targets: ["AbysswardApp"]
        )
    ],
    targets: [
        .target(
            name: "AbysswardCore",
            path: "Sources/AbysswardCore"
        ),
        .executableTarget(
            name: "AbysswardApp",
            dependencies: ["AbysswardCore"],
            path: "Sources/AbysswardApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics")
            ]
        ),
        .testTarget(
            name: "AbysswardCoreTests",
            dependencies: ["AbysswardCore"],
            path: "Tests/AbysswardCoreTests"
        )
    ]
)
