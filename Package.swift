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
    targets: [
        .target(
            name: "GalaxianCore",
            path: "Sources/GalaxianCore"
        ),
        .executableTarget(
            name: "GalaxianApp",
            dependencies: ["GalaxianCore"],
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
