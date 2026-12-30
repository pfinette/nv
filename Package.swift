// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "nv",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/pfinette/textkit", revision: "a937b94b2c613c774bcf1f16079888bea6dfeda2")],
    targets: [
        .executableTarget(name: "nv", dependencies: [.product(name: "TextKit", package: "textkit")], path: "Sources/nv"),
        .testTarget(name: "nvTests", dependencies: ["nv"], path: "Tests"),
    ]
)
