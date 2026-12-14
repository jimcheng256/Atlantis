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

public struct SessionConfiguration: Equatable, Sendable {
    /// Gets lines that no pattern matches.
    public var mainSpawn: SpawnPath
    public var spawns: [SpawnConfiguration]

    public init(mainSpawn: SpawnPath, spawns: [SpawnConfiguration] = []) {
        self.mainSpawn = mainSpawn
        self.spawns = spawns
    }
}
