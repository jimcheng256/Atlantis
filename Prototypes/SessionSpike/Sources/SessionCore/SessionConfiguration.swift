import LineIntake
import SessionJournal
import SessionTypes

public struct SpawnConfiguration: Equatable, Sendable {
    public var path: SpawnPath
    /// Received lines that match any of these go to the spawn.
    public var patterns: [Pattern]

    public init(path: SpawnPath, patterns: [Pattern] = []) {
        self.path = path
        self.patterns = patterns
    }
}

public struct SessionConfiguration: Sendable {
    /// Gets lines that no pattern matches.
    public var mainSpawn: SpawnPath
    public var spawns: [SpawnConfiguration]
    public var promptCheck: (any PromptChecking)?
    /// Whether the main spawn shows text before its line is finished.
    public var showsUnfinishedText: Bool
    /// The logs open from the start.
    public var logs: [String: Log]

    public init(
        mainSpawn: SpawnPath, spawns: [SpawnConfiguration] = [], promptCheck: (any PromptChecking)? = nil,
        showsUnfinishedText: Bool = true, logs: [String: Log] = ["World": Log()]
    ) {
        self.mainSpawn = mainSpawn
        self.spawns = spawns
        self.promptCheck = promptCheck
        self.showsUnfinishedText = showsUnfinishedText
        self.logs = logs
    }
}
