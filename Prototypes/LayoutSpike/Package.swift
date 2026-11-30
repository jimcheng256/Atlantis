// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "LayoutSpike",
    platforms: [.macOS(.v13)],
    targets: [
        // Foundation only. No AppKit or SwiftUI imports.
        .target(name: "LayoutModel"),
        .target(name: "LayoutUI", dependencies: ["LayoutModel"]),
        .executableTarget(name: "LayoutSpike", dependencies: ["LayoutModel", "LayoutUI"]),
        .testTarget(name: "LayoutModelTests", dependencies: ["LayoutModel"]),
        .testTarget(name: "LayoutUITests", dependencies: ["LayoutUI", "LayoutSpike"]),
    ],
    swiftLanguageModes: [.v6]
)
