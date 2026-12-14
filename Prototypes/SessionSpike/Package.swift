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
        .target(
            name: "SessionScenarios",
            dependencies: ["SessionTypes", "LineIntake", "RuleEngine", "SessionJournal", "SessionCore"]),
        // Stage 6: two experiments that test whether the shared types are
        // general enough.
        .target(name: "PerSpawnEngine", dependencies: ["SessionTypes"]),
        .target(name: "JournalBlocks", dependencies: ["SessionTypes", "SessionJournal"]),
        .executableTarget(name: "SessionSpike", dependencies: ["SessionScenarios"]),
        .testTarget(name: "SessionTypesTests", dependencies: ["SessionTypes"]),
        .testTarget(name: "LineIntakeTests", dependencies: ["LineIntake", "SessionTypes"]),
        .testTarget(name: "RuleEngineTests", dependencies: ["RuleEngine", "SessionTypes"]),
        .testTarget(name: "SessionJournalTests", dependencies: ["SessionJournal", "SessionTypes"]),
        .testTarget(
            name: "SessionCoreTests",
            dependencies: [
                "SessionCore", "SessionScenarios", "LineIntake", "RuleEngine", "SessionJournal", "SessionTypes",
            ]),
        .testTarget(
            name: "ExperimentTests",
            dependencies: [
                "PerSpawnEngine", "JournalBlocks", "SessionCore", "RuleEngine", "SessionJournal", "SessionTypes",
            ]),
        .testTarget(name: "SessionScenariosTests", dependencies: ["SessionScenarios"]),
    ],
    swiftLanguageModes: [.v6]
)
