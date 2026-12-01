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
        // Stage 8: Objective-C stand-ins for Atlantis, and the Swift bridge
        // they call. The only Objective-C and @objc code in the package.
        .target(name: "AtlantisStandIn"),
        .target(name: "LayoutBridge", dependencies: ["LayoutModel", "LayoutUI", "AtlantisStandIn"]),
        .testTarget(name: "LayoutModelTests", dependencies: ["LayoutModel"]),
        .testTarget(name: "LayoutUITests", dependencies: ["LayoutUI", "LayoutSpike", "LayoutBridge", "AtlantisStandIn"]),
    ],
    swiftLanguageModes: [.v6]
)
