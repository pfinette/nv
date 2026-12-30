// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "nv",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/pfinette/textkit", revision: "1a213ac6ef867e909d687bda4e51b26d91782227")],
    targets: [
        .executableTarget(name: "nv", dependencies: [.product(name: "TextKit", package: "textkit")], path: "Sources/nv"),
        .testTarget(name: "nvTests", dependencies: ["nv"], path: "Tests"),
    ]
)
