import Foundation
import SessionTypes

/// A line as a reader shows or writes it.
public struct ReaderLine: Equatable, Sendable {
    public let id: LineID
    public let time: Date
    public let text: StyledText
}

/// What a spawn shows, read from the journal.
public struct SpawnView: Sendable {
    public let path: SpawnPath
    public private(set) var lines: [ReaderLine] = []
    /// Text from the server that has no ending yet. It isn't in the journal.
    public var unfinished: StyledText?
    private var reader: JournalReader

    public init(path: SpawnPath) {
        self.path = path
        reader = JournalReader(filter: JournalFilter(spawn: path, requires: .show))
    }

    /// Everything on screen. Unfinished text is always last.
    public var plainText: String {
        (lines.map(\.text) + [unfinished].compactMap(\.self)).map(\.string).joined(separator: "\n")
    }

    public mutating func update(from journal: Journal) {
        lines += reader.next(from: journal).map { entry in
            ReaderLine(id: entry.id, time: entry.arrival, text: entry.presentedText(in: path))
        }
    }
}

public enum TypedSendSetting: Equatable, Sendable {
    /// Written if the main spawn showed the line when it was sent.
    case followsLocalEcho
    case on, off
}

/// The kinds of entry a log writes.
public struct LogSettings: Equatable, Sendable {
    public var received: Bool
    public var typedSends: TypedSendSetting
    public var automaticSends: Bool
    public var localCommands: Bool
    /// The output of local commands, and other status messages.
    public var status: Bool
    /// Text written by rules.
    public var written: Bool

    public init(
        received: Bool = true, typedSends: TypedSendSetting = .followsLocalEcho, automaticSends: Bool = false,
        localCommands: Bool = false, status: Bool = false, written: Bool = false
    ) {
        self.received = received
        self.typedSends = typedSends
        self.automaticSends = automaticSends
        self.localCommands = localCommands
        self.status = status
        self.written = written
    }

    func includes(_ entry: JournalEntry) -> Bool {
        switch entry.kind {
        case .received: received
        // The send has the same text, so the input would be a second copy.
        case .typedInput: false
        case .typedSend:
            switch typedSends {
            case .followsLocalEcho: entry.deliveries.contains { $0.options.show }
            case .on: true
            case .off: false
            }
        case .automaticSend: automaticSends
        case .localCommand: localCommands
        case .status: status
        case .written: written
        }
    }
}

public enum LogScope: Hashable, Sendable {
    /// Every entry, wherever it was delivered.
    case world
    /// Entries delivered to one spawn with logging on.
    case spawn(SpawnPath)
}

public enum LogText: Sendable {
    case received, presented
}

/// What a log has written, read from the journal.
public struct Log: Sendable {
    public let scope: LogScope
    public let text: LogText
    /// A change applies to what is read from then on.
    public var settings: LogSettings
    public private(set) var lines: [ReaderLine] = []
    private var reader: JournalReader

    /// - Parameter position: The log writes the entries after this one.
    public init(
        of scope: LogScope = .world, settings: LogSettings = .init(), text: LogText = .received,
        after position: LineID? = nil
    ) {
        self.scope = scope
        self.settings = settings
        self.text = text
        let filter = switch scope {
        case .world: JournalFilter()
        case .spawn(let path): JournalFilter(spawn: path, requires: .log)
        }
        reader = JournalReader(filter: filter, after: position)
    }

    public var plainText: String { lines.map(\.text.string).joined(separator: "\n") }

    public mutating func update(from journal: Journal) {
        lines += reader.next(from: journal).filter(settings.includes).map { entry in
            let text = switch (text, scope) {
            case (.received, _): entry.text
            case (.presented, .world): entry.presented ?? entry.text
            case (.presented, .spawn(let path)): entry.presentedText(in: path)
            }
            return ReaderLine(id: entry.id, time: entry.arrival, text: text)
        }
    }
}

extension JournalEntry {
    /// What the entry shows in one spawn.
    fileprivate func presentedText(in path: SpawnPath) -> StyledText {
        deliveries.first { $0.spawn == path }?.text ?? presented ?? text
    }
}
