// swift-tools-version: 6.0

import PackageDescription

// LineIntake, RuleEngine and SessionJournal depend on SessionTypes and on
// nothing else here. Whether that holds is what the prototype tests.
let package = Package(
    name: "SessionSpike",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "SessionTypes"),
        .target(name: "LineIntake", dependencies: ["SessionTypes"]),
        .target(name: "RuleEngine", dependencies: ["SessionTypes"]),
        .target(name: "SessionJournal", dependencies: ["SessionTypes"]),
        .target(
            name: "SessionCore",
            dependencies: ["SessionTypes", "LineIntake", "RuleEngine", "SessionJournal"]),
        .executableTarget(name: "SessionSpike", dependencies: ["SessionCore"]),
        .testTarget(name: "SessionTypesTests", dependencies: ["SessionTypes"]),
        .testTarget(name: "LineIntakeTests", dependencies: ["LineIntake", "SessionTypes"]),
        .testTarget(name: "RuleEngineTests", dependencies: ["RuleEngine", "SessionTypes"]),
        .testTarget(name: "SessionJournalTests", dependencies: ["SessionJournal", "SessionTypes"]),
        .testTarget(
            name: "SessionCoreTests",
            dependencies: ["SessionCore", "LineIntake", "RuleEngine", "SessionJournal", "SessionTypes"]),
    ],
    swiftLanguageModes: [.v6]
)
