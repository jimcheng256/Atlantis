import Foundation
import LineIntake
import RuleEngine
import SessionJournal
import SessionTypes

/// Part of one read from the server.
public enum ServerInput: Equatable, Sendable {
    case bytes(Data)
    /// A GA or EOR.
    case promptMark
}

public struct TraceRecord<Trace: Sendable>: Sendable {
    /// Nil for an event without a line.
    public let line: LineID?
    public let trace: Trace
}

/// Connects intake, the engine, the journal and its readers. Synchronous, so
/// each call has finished its work when it returns.
public struct Session<Engine: SessionEventEngine>: Sendable {
    public let configuration: SessionConfiguration
    public private(set) var journal = Journal()
    public private(set) var worldLog = Log()
    public private(set) var engineState: Engine.State
    /// Stands in for the connection.
    public private(set) var sentToServer: [String] = []
    /// What rules can ask about. The session sets the time and the connection
    /// itself.
    public var conditions = Conditions(time: .distantPast)
    /// How the engine reached each plan, for a test panel.
    public private(set) var traces: [TraceRecord<Engine.Trace>] = []

    private let engine: Engine
    private var assembler = LineAssembler()
    private var spawns: [SpawnPath: SpawnView]
    /// Finished lines for the prompt check, oldest first.
    private var recentLines: [ReceivedLine] = []
    /// Keys of the notices already shown.
    private var shownNotices: [Notice.Scope: Set<[String]>] = [:]

    private static var recentLineLimit: Int { 20 }

    public init(configuration: SessionConfiguration, engine: Engine, state: Engine.State) {
        self.configuration = configuration
        self.engine = engine
        engineState = state
        let paths = [configuration.mainSpawn] + configuration.spawns.map(\.path)
        spawns = Dictionary(paths.map { ($0, SpawnView(path: $0)) }, uniquingKeysWith: { first, _ in first })
    }

    public func spawn(_ path: SpawnPath) -> SpawnView? { spawns[path] }

    // MARK: Input

    /// Handles one read from the server.
    public mutating func receive(_ read: [ServerInput], at time: Date) {
        for input in read {
            switch input {
            case .bytes(let data): take(.bytes(data), at: time)
            case .promptMark: take(.promptMark, at: time)
            }
        }
        checkForPrompt(at: time)
        showUnfinishedText()
    }

    /// Handles a line the user typed.
    public mutating func submit(_ text: String, at time: Date) {
        if LocalCommand.isCommand(text) {
            let command = record(.localCommand, StyledText(text), at: time)
            for message in LocalCommand.run(text) {
                recordStatus(message, causedBy: command.id, at: time)
            }
        } else {
            take(.inputSent, at: time)
            showUnfinishedText()
            let input = record(.typedInput, StyledText(text), at: time)
            send(StyledText(text), as: .typedSend, causedBy: input.id, at: time)
        }
    }

    /// Sends something the user didn't type, such as a keepalive.
    public mutating func sendAutomatically(_ text: String, at time: Date) {
        send(StyledText(text), as: .automaticSend, causedBy: nil, at: time)
    }

    public mutating func postStatus(_ text: StyledText, at time: Date) {
        recordStatus(text, causedBy: nil, at: time)
    }

    public mutating func connect(at time: Date) {
        conditions.isConnected = true
        shownNotices[.connection] = nil
        recentLines = []
        raise(.connected, at: time)
    }

    public mutating func disconnect(at time: Date) {
        conditions.isConnected = false
        let dropped = assembler.heldByteCount
        take(.disconnected, at: time)
        showUnfinishedText()
        if dropped > 0 {
            recordStatus(
                StyledText("The connection closed in the middle of a character or style. Bytes dropped: \(dropped)."),
                causedBy: nil, at: time)
        }
        raise(.disconnected, at: time)
    }

    public mutating func raise(_ event: SessionEvent, at time: Date) {
        conditions.time = time
        let (plan, trace) = engine.handle(event, context: conditions, state: &engineState)
        traces.append(TraceRecord(line: nil, trace: trace))
        plan.notices.forEach { show($0, causedBy: nil, at: time) }
    }

    // MARK: Lines

    private mutating func take(_ input: IntakeInput, at time: Date) {
        for finished in assembler.receive(input, at: time) {
            process(finished, at: time)
        }
    }

    private mutating func checkForPrompt(at time: Date) {
        guard let check = configuration.promptCheck, !assembler.unfinished.isEmpty else { return }
        let candidate = PromptCandidate(
            text: assembler.unfinished, recent: recentLines, sawPromptMark: assembler.sawPromptMark)
        do {
            if try check.check(candidate) == .closeAsPrompt { take(.promptAccepted, at: time) }
        } catch {
            let notice = Notice(
                text: StyledText("The prompt check failed: \(error)"), key: ["prompt check"], scope: .connection)
            show(notice, causedBy: nil, at: time)
        }
    }

    private mutating func process(_ finished: FinishedText, at time: Date) {
        let line = ReceivedLine(
            id: journal.nextID, arrival: finished.arrival, text: finished.text, ending: finished.ending)
        conditions.time = time
        let (plan, trace) = engine.process(
            line, destinations: destinations(for: line), context: conditions, state: &engineState)
        traces.append(TraceRecord(line: line.id, trace: trace))
        let entry = journal.append(
            .received, arrival: line.arrival, text: line.text, presented: plan.presented,
            deliveries: plan.deliveries, ending: line.ending)
        assert(entry.id == line.id)
        recentLines = (recentLines + [line]).suffix(Self.recentLineLimit)
        updateReaders()
        plan.notices.forEach { show($0, causedBy: line.id, at: time) }
    }

    private func destinations(for line: ReceivedLine) -> [SpawnPath] {
        let matching = configuration.spawns.filter { spawn in
            spawn.patterns.contains { $0.firstMatch(in: line.text.string) != nil }
        }
        return matching.isEmpty ? [configuration.mainSpawn] : matching.map(\.path)
    }

    // MARK: Recording

    @discardableResult
    private mutating func record(
        _ kind: EntryKind, _ text: StyledText, deliveries: [Delivery] = [], causedBy: LineID? = nil, at time: Date
    ) -> JournalEntry {
        let entry = journal.append(kind, arrival: time, text: text, deliveries: deliveries, causedBy: causedBy)
        updateReaders()
        return entry
    }

    private mutating func send(_ text: StyledText, as kind: EntryKind, causedBy: LineID?, at time: Date) {
        let line = text.singleLine
        record(kind, line, causedBy: causedBy, at: time)
        sentToServer.append(line.string)
    }

    private mutating func recordStatus(_ text: StyledText, causedBy: LineID?, at time: Date) {
        record(
            .status, text.singleLine, deliveries: [Delivery(spawn: configuration.mainSpawn)], causedBy: causedBy,
            at: time)
    }

    private mutating func show(_ notice: Notice, causedBy: LineID?, at time: Date) {
        guard shownNotices[notice.scope, default: []].insert(notice.key).inserted else { return }
        recordStatus(notice.text, causedBy: causedBy, at: time)
    }

    private mutating func updateReaders() {
        // A line that shows in a spawn opens it.
        for delivery in journal.entries.last?.deliveries ?? [] where delivery.options.show {
            if spawns[delivery.spawn] == nil { spawns[delivery.spawn] = SpawnView(path: delivery.spawn) }
        }
        for path in spawns.keys { spawns[path]?.update(from: journal) }
        worldLog.update(from: journal)
    }

    private mutating func showUnfinishedText() {
        let isShown = configuration.showsUnfinishedText && !assembler.unfinished.isEmpty
        spawns[configuration.mainSpawn]?.unfinished = isShown ? assembler.unfinished : nil
    }
}

extension Session where Engine == RuleListEngine {
    public init(configuration: SessionConfiguration, engine: RuleListEngine) {
        self.init(configuration: configuration, engine: engine, state: engine.initialState)
    }
}
