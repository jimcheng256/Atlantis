import Foundation
import LineIntake
import RuleEngine
import SessionJournal
import SessionTypes

/// Part of one read from the server.
public enum ServerInput: Equatable, Sendable {
    case bytes(Data)
}

/// Connects intake, the engine, the journal and its readers. Synchronous, so
/// each call has finished its work when it returns.
public struct Session<Engine: SessionEventEngine>: Sendable {
    public let configuration: SessionConfiguration
    public private(set) var journal = Journal()
    public private(set) var worldLog = Log()
    public private(set) var engineState: Engine.State
    private let engine: Engine
    private var assembler = LineAssembler()
    private var spawns: [SpawnPath: SpawnView]

    public init(configuration: SessionConfiguration, engine: Engine, state: Engine.State) {
        self.configuration = configuration
        self.engine = engine
        engineState = state
        let paths = [configuration.mainSpawn] + configuration.spawns.map(\.path)
        spawns = Dictionary(paths.map { ($0, SpawnView(path: $0)) }, uniquingKeysWith: { first, _ in first })
    }

    public func spawn(_ path: SpawnPath) -> SpawnView? { spawns[path] }

    public mutating func receive(_ read: [ServerInput], at time: Date) {
        for case .bytes(let data) in read {
            for finished in assembler.receive(.bytes(data), at: time) {
                process(finished, at: time)
            }
        }
    }

    private mutating func process(_ finished: FinishedText, at time: Date) {
        let line = ReceivedLine(
            id: journal.nextID, arrival: finished.arrival, text: finished.text, ending: finished.ending)
        let plan = engine.process(
            line, destinations: destinations(for: line), context: Conditions(time: time), state: &engineState)
        let entry = journal.append(
            arrival: line.arrival, text: line.text, presented: plan.presented, deliveries: plan.deliveries,
            ending: line.ending)
        assert(entry.id == line.id)
        updateReaders()
    }

    private func destinations(for line: ReceivedLine) -> [SpawnPath] {
        let matching = configuration.spawns.filter { spawn in
            spawn.patterns.contains { $0.firstMatch(in: line.text.string) != nil }
        }
        return matching.isEmpty ? [configuration.mainSpawn] : matching.map(\.path)
    }

    private mutating func updateReaders() {
        for path in spawns.keys { spawns[path]?.update(from: journal) }
        worldLog.update(from: journal)
    }
}

extension Session where Engine == RuleListEngine {
    public init(configuration: SessionConfiguration, engine: RuleListEngine) {
        self.init(configuration: configuration, engine: engine, state: engine.initialState)
    }
}
