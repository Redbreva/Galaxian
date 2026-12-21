// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Galaxian",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "GalaxianCore",
            targets: ["GalaxianCore"]
        ),
        .executable(
            name: "GalaxianApp",
            targets: ["GalaxianApp"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/Redbreva/BBCGameKit.git", from: "1.1.1")
    ],
    targets: [
        .target(
            name: "GalaxianCore",
            dependencies: [.product(name: "BBCHighScores", package: "BBCGameKit")],
            path: "Sources/GalaxianCore"
        ),
        .executableTarget(
            name: "GalaxianApp",
            dependencies: [
                "GalaxianCore",
                .product(name: "BBCController", package: "BBCGameKit"),
                .product(name: "BBCFrame", package: "BBCGameKit"),
                .product(name: "BBCAppShell", package: "BBCGameKit")
            ],
            path: "Sources/GalaxianApp",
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
            name: "GalaxianCoreTests",
            dependencies: ["GalaxianCore"],
            path: "Tests/GalaxianCoreTests"
        )
    ]
)
