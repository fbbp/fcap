// swift-tools-version: 6.2

import PackageDescription

let commonSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
]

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
        .target(name: "FastCapCore", swiftSettings: commonSwiftSettings),
        .target(name: "CaptureKit", dependencies: [
            "FastCapCore",
        ], swiftSettings: commonSwiftSettings),
        .target(name: "OCRKit", dependencies: [
            "FastCapCore",
        ], swiftSettings: commonSwiftSettings),
        .target(name: "fcapLib", dependencies: [
            "FastCapCore",
            "CaptureKit",
            "OCRKit",
            .product(name: "ArgumentParser", package: "swift-argument-parser"),
        ], swiftSettings: commonSwiftSettings),
        .executableTarget(name: "fcap", dependencies: ["fcapLib"], swiftSettings: commonSwiftSettings),
        .testTarget(name: "FastCapCoreTests", dependencies: ["FastCapCore"], swiftSettings: commonSwiftSettings),
        .testTarget(name: "CaptureKitTests", dependencies: ["CaptureKit"], swiftSettings: commonSwiftSettings),
        .testTarget(name: "OCRKitTests", dependencies: ["OCRKit"], swiftSettings: commonSwiftSettings),
        .testTarget(name: "fcapLibTests", dependencies: ["fcapLib"], swiftSettings: commonSwiftSettings),
        // NB: commonSwiftSettings intentionally omitted — NonisolatedNonsendingByDefault
        // breaks Process+Pipe+DispatchGroup subprocess capture in Swift Testing runtime.
        .testTarget(name: "E2ETests"),
    ]
)
