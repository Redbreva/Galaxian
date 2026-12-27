// swift-tools-version: 5.10
import PackageDescription

// The web build of Galaxian. Everything under Sources/Generated is copied from the Mac game (..) and
// BBCGameKit by sync.sh, with only the Apple imports changed; AppleShims stands in for those frameworks.
let ext: [SwiftSetting] = [.enableExperimentalFeature("Extern")]

let package = Package(
    name: "GalaxianWeb",
    targets: [
        .target(name: "AppleShims", swiftSettings: ext),
        .target(name: "BBCFrame", dependencies: ["AppleShims"], path: "Sources/Generated/BBCFrame"),
        .target(name: "BBCController", dependencies: ["AppleShims"], path: "Sources/Generated/BBCController"),
        .target(name: "BBCHighScores", dependencies: ["AppleShims"], path: "Sources/Generated/BBCHighScores"),
        .target(name: "GalaxianCore", dependencies: ["AppleShims", "BBCHighScores"], path: "Sources/Generated/GalaxianCore"),
        .executableTarget(
            name: "GalaxianWeb",
            dependencies: ["AppleShims", "BBCFrame", "BBCController", "BBCHighScores", "GalaxianCore"],
            path: "Sources",
            exclude: ["AppleShims", "Generated/BBCFrame", "Generated/BBCController", "Generated/BBCHighScores", "Generated/GalaxianCore"],
            sources: ["GalaxianWeb", "Generated/GalaxianApp"],
            swiftSettings: ext,
            linkerSettings: [.unsafeFlags(["-Xclang-linker", "-mexec-model=reactor", "-Xlinker", "--strip-debug"])]
        ),
    ]
)
