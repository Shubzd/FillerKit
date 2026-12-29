// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FillerKit",
    platforms: [.iOS(.v16), .macOS(.v13), .visionOS(.v1)],
    products: [
        .library(name: "FillerKit", targets: ["FillerKit"])
    ],
    targets: [
        .target(name: "FillerKit"),
        .testTarget(name: "FillerKitTests", dependencies: ["FillerKit"]),
        // `swift run count-fillers talk.m4a`. Needs macOS 26 or later.
        .executableTarget(name: "count-fillers", dependencies: ["FillerKit"], path: "Examples/CountFillers"),
    ]
)
