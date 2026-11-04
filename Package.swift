// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WeaWM",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "WeaWMCore", targets: ["WeaWMCore"]),
        .executable(name: "WeaWM", targets: ["WeaWM"]),
        .executable(name: "WeaWMPlacementTestApp", targets: ["WeaWMPlacementTestApp"])
    ],
    targets: [
        .target(name: "WeaWMCore"),
        .executableTarget(name: "WeaWM", dependencies: ["WeaWMCore"]),
        .executableTarget(name: "WeaWMPlacementTestApp", dependencies: ["WeaWMCore"]),
        .testTarget(name: "WeaWMCoreTests", dependencies: ["WeaWMCore"]),
        .testTarget(name: "WeaWMPresentationTests", dependencies: ["WeaWM", "WeaWMCore"])
    ]
)
