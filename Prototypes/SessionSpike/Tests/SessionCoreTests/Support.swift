import Foundation
import LineIntake
import RuleEngine
import SessionCore
import SessionJournal
import SessionTypes

let start = at(0)

func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }

extension Session {
    mutating func receive(_ text: String, at seconds: TimeInterval = 0) {
        receive([.bytes(Data(text.utf8))], at: SessionCoreTests.at(seconds))
    }
}

extension Session {
    /// The log that every session in these tests opens at the start.
    var worldLog: Log { log("World")! }
}

extension JournalEntry {
    /// The kind and text, such as `received: Bob waves.`
    var summary: String { "\(kind): \(text.string)" }
}

extension Journal {
    var summaries: [String] { entries.map(\.summary) }
}

func makeSession(
    _ rules: [Rule] = [], spawns: [SpawnConfiguration] = [], promptCheck: (any PromptChecking)? = nil,
    showsUnfinishedText: Bool = true, variables: [String: StyledText?] = [:]
) throws -> Session<RuleListEngine> {
    try Session(
        configuration: SessionConfiguration(
            mainSpawn: "Main", spawns: spawns, promptCheck: promptCheck,
            showsUnfinishedText: showsUnfinishedText),
        engine: RuleListEngine(rules: rules, sessionVariables: variables))
}
