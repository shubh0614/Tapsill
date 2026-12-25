// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Tapsill",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TrackpadCore"),
        .executableTarget(name: "Tapsill", dependencies: ["TrackpadCore"]),
        .testTarget(name: "TrackpadCoreTests", dependencies: ["TrackpadCore"]),
    ]
)
