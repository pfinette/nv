// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "nv",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/pfinette/textkit", revision: "f95a804f5579ebb82042d86abdf20fe0506b484a")],
    targets: [
        .executableTarget(name: "nv", dependencies: [.product(name: "TextKit", package: "textkit")], path: "Sources/nv"),
        .testTarget(name: "nvTests", dependencies: ["nv"], path: "Tests"),
    ]
)
