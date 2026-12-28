// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BassBoostCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "BassBoostCore", targets: ["BassBoostCore"])
    ],
    targets: [
        .target(
            name: "BassBoostCore",
            path: "Sources/BassBoostCore"
        ),
        .testTarget(
            name: "BassBoostCoreTests",
            dependencies: ["BassBoostCore"],
            path: "Tests/BassBoostCoreTests"
        )
    ],
    swiftLanguageVersions: [.v5]
)