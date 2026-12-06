// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "nv",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "nv", path: "Sources/nv"),
        .testTarget(name: "nvTests", dependencies: ["nv"], path: "Tests"),
    ]
)
