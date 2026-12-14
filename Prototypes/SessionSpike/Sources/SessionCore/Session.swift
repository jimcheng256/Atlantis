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
    public enum Source: Equatable, Sendable {
        case line(LineID)
        case event(SessionEvent)
    }

    public let source: Source
    public let time: Date
    public let trace: Trace
}

/// Connects intake, the engine, the journal and its readers. Synchronous, so
/// each call has finished its work when it returns.
public struct Session<Engine: SessionEventEngine>: Sendable {
    public let configuration: SessionConfiguration
    public private(set) var journal = Journal()
    public private(set) var engineState: Engine.State
    /// What rules can ask about. The session sets the time and the connection
    /// itself.
    public var conditions = Conditions(time: .distantPast)
    /// Whether the main spawn shows typed lines as they're sent.
    public var localEcho = true
    /// How the engine reached each plan, for a test panel.
    public private(set) var traces: [TraceRecord<Engine.Trace>] = []
    /// Stands in for the connection.
    public private(set) var sentToServer: [String] = []
    /// Stands in for macOS notifications.
    public private(set) var notifications: [String] = []

    private let engine: Engine
    private var assembler = LineAssembler()
    private var spawns: [SpawnPath: SpawnView]
    private var logs: [String: Log]
    /// Finished lines for the prompt check, oldest first.
    private var recentLines: [ReceivedLine] = []
    /// Keys of the notices already shown.
    private var shownNotices: [Notice.Scope: Set<[String]>] = [:]

    private static var recentLineLimit: Int { 20 }
    private static var privateText: StyledText { "[private]" }

    public init(configuration: SessionConfiguration, engine: Engine, state: Engine.State) {
        self.configuration = configuration
        self.engine = engine
        engineState = state
        let paths = [configuration.mainSpawn] + configuration.spawns.map(\.path)
        spawns = Dictionary(paths.map { ($0, SpawnView(path: $0)) }, uniquingKeysWith: { first, _ in first })
        logs = configuration.logs
    }

    // MARK: From the server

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
                at: time)
        }
        raise(.disconnected, at: time)
    }

    // MARK: Local

    /// Handles a line the user typed.
    /// - Parameter isPrivate: Whether it holds a password or the like. Its text
    ///   is then never recorded.
    public mutating func submit(_ text: String, isPrivate: Bool = false, at time: Date) {
        if LocalCommand.isCommand(text) {
            let command = record(
                .localCommand, StyledText(text), deliveries: [inputDelivery(show: false)], isPrivate: isPrivate, at: time)
            // What it prints can repeat what was typed.
            for message in LocalCommand.run(text) {
                recordStatus(message, causedBy: command.id, isPrivate: isPrivate, at: time)
            }
        } else {
            take(.inputSent, at: time)
            showUnfinishedText()
            let input = record(.typedInput, StyledText(text), isPrivate: isPrivate, at: time)
            send(
                StyledText(text), as: .typedSend, show: localEcho, causedBy: input.id, isPrivate: isPrivate, at: time)
        }
    }

    /// Sends something the user didn't type, such as login details.
    public mutating func sendAutomatically(_ text: String, isPrivate: Bool = false, at time: Date) {
        send(StyledText(text), as: .automaticSend, show: false, causedBy: nil, isPrivate: isPrivate, at: time)
    }

    public mutating func postStatus(_ text: StyledText, at time: Date) {
        recordStatus(text, at: time)
    }

    /// Runs rules for something that has no line, such as a timer.
    public mutating func raise(_ event: SessionEvent, at time: Date) {
        conditions.time = time
        let (plan, trace) = engine.handle(event, context: conditions, state: &engineState)
        traces.append(TraceRecord(source: .event(event), time: time, trace: trace))
        carryOut(plan.notices, plan.commands, causedBy: nil, at: time)
    }

    // MARK: Spawns and logs

    public func spawn(_ path: SpawnPath) -> SpawnView? { spawns[path] }

    public var openSpawns: [SpawnView] { Array(spawns.values) }

    public var openLogs: [String: Log] { logs }

    /// Opens a spawn, filled in from the journal.
    public mutating func openSpawn(_ path: SpawnPath) {
        guard spawns[path] == nil else { return }
        var view = SpawnView(path: path)
        view.update(from: journal)
        spawns[path] = view
        showUnfinishedText()
    }

    public mutating func closeSpawn(_ path: SpawnPath) {
        spawns[path] = nil
    }

    public enum LogStart: Sendable {
        case now, beginning
        case after(LineID)
    }

    public func log(_ name: String) -> Log? { logs[name] }

    public mutating func openLog(
        _ name: String, of scope: LogScope = .world, settings: LogSettings = .init(), text: LogText = .received,
        from start: LogStart = .now
    ) {
        let position = switch start {
        case .now: journal.entries.last?.id
        case .beginning: LineID?.none
        case .after(let id): id
        }
        var log = Log(of: scope, settings: settings, text: text, after: position)
        log.update(from: journal)
        logs[name] = log
    }

    /// Changes what a log writes from now on.
    public mutating func changeLog(_ name: String, _ change: (inout LogSettings) -> Void) {
        guard var log = logs[name] else { return }
        change(&log.settings)
        logs[name] = log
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
        traces.append(TraceRecord(source: .line(line.id), time: time, trace: trace))
        let entry = journal.append(
            .received, arrival: line.arrival, text: line.text, presented: plan.presented?.singleLine,
            deliveries: plan.deliveries, ending: line.ending)
        assert(entry.id == line.id)
        recentLines = (recentLines + [line]).suffix(Self.recentLineLimit)
        updateReaders()
        carryOut(plan.notices, plan.commands, causedBy: line.id, at: time)
    }

    private func destinations(for line: ReceivedLine) -> [SpawnPath] {
        let matching = configuration.spawns.filter { spawn in
            spawn.patterns.contains { $0.firstMatch(in: line.text.string) != nil }
        }
        return matching.isEmpty ? [configuration.mainSpawn] : matching.map(\.path)
    }

    private mutating func carryOut(_ notices: [Notice], _ commands: [Command], causedBy: LineID?, at time: Date) {
        notices.forEach { show($0, causedBy: causedBy, at: time) }
        for command in commands {
            switch command {
            case .send(let text):
                send(text, as: .automaticSend, show: false, causedBy: causedBy, at: time)
            case .write(let text, let spawn):
                record(.written, text, deliveries: [Delivery(spawn: spawn)], causedBy: causedBy, at: time)
            case .notify(let text):
                notifications.append(text.string)
            }
        }
    }

    // MARK: Recording

    @discardableResult
    private mutating func record(
        _ kind: EntryKind, _ text: StyledText, deliveries: [Delivery] = [], causedBy: LineID? = nil,
        isPrivate: Bool = false, at time: Date
    ) -> JournalEntry {
        let entry = journal.append(
            kind, arrival: time, text: isPrivate ? Self.privateText : text.singleLine, deliveries: deliveries,
            causedBy: causedBy, isPrivate: isPrivate)
        updateReaders()
        return entry
    }

    /// Input belongs to the main spawn, whether or not it shows there.
    private func inputDelivery(show: Bool) -> Delivery {
        Delivery(spawn: configuration.mainSpawn, options: DeliveryOptions(show: show))
    }

    private mutating func send(
        _ text: StyledText, as kind: EntryKind, show: Bool, causedBy: LineID?, isPrivate: Bool = false, at time: Date
    ) {
        guard conditions.isConnected else {
            recordStatus("Not connected, so nothing was sent.", causedBy: causedBy, at: time)
            return
        }
        record(
            kind, text, deliveries: [inputDelivery(show: show)], causedBy: causedBy, isPrivate: isPrivate, at: time)
        sentToServer.append(text.singleLine.string)
    }

    private mutating func recordStatus(
        _ text: StyledText, causedBy: LineID? = nil, isPrivate: Bool = false, at time: Date
    ) {
        record(
            .status, text, deliveries: [Delivery(spawn: configuration.mainSpawn)], causedBy: causedBy,
            isPrivate: isPrivate, at: time)
    }

    private mutating func show(_ notice: Notice, causedBy: LineID?, at time: Date) {
        guard shownNotices[notice.scope, default: []].insert(notice.key).inserted else { return }
        recordStatus(notice.text, causedBy: causedBy, at: time)
    }

    // MARK: Readers

    private mutating func updateReaders() {
        // Copies of the keys. Looping over `keys` itself shares the dictionary's
        // storage, so the first change would copy every line of every spawn.
        for path in Array(spawns.keys) { spawns[path]?.update(from: journal) }
        for name in Array(logs.keys) { logs[name]?.update(from: journal) }
        // An entry that shows in a spawn opens it.
        for delivery in journal.entries.last?.deliveries ?? [] where delivery.options.show {
            openSpawn(delivery.spawn)
        }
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
