// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "nv",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/pfinette/textkit", revision: "200d5dafad8b50a09871061a4092a19a279fd9bc")],
    targets: [
        .executableTarget(name: "nv", dependencies: [.product(name: "TextKit", package: "textkit")], path: "Sources/nv"),
        .testTarget(name: "nvTests", dependencies: ["nv"], path: "Tests"),
    ]
)
