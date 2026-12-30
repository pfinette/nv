// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "nv",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/pfinette/textkit", revision: "62bde992663789743b909109518edd43a981a9cb")],
    targets: [
        .executableTarget(name: "nv", dependencies: [.product(name: "TextKit", package: "textkit")], path: "Sources/nv"),
        .testTarget(name: "nvTests", dependencies: ["nv"], path: "Tests"),
    ]
)
