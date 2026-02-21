// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "fast-cap",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "FastCapCore", targets: ["FastCapCore"]),
        .executable(name: "fcap", targets: ["fcap"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.3.0"),
    ],
    targets: [
        .target(name: "FastCapCore"),
        .target(name: "fcapLib", dependencies: [
            "FastCapCore",
            .product(name: "ArgumentParser", package: "swift-argument-parser"),
        ]),
        .executableTarget(name: "fcap", dependencies: ["fcapLib"]),
        .testTarget(name: "FastCapCoreTests", dependencies: ["FastCapCore"]),
        .testTarget(name: "fcapLibTests", dependencies: ["fcapLib"]),
        .testTarget(name: "E2ETests"),
    ]
)
