import LineIntake
import RuleEngine
import SessionJournal
import SessionTypes

public struct SpawnConfiguration: Sendable {
    public var path: SpawnPath

    public init(path: SpawnPath) {
        self.path = path
    }
}
