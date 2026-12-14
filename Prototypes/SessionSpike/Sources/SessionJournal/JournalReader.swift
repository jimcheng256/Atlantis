import SessionTypes

/// Which entries a reader wants. Fields combine with AND, and an empty filter
/// matches everything.
public struct JournalFilter: Equatable, Sendable {
    public enum Option: Sendable {
        case show, log
    }

    public var kinds: Set<EntryKind>?
    /// Entries delivered to this spawn.
    public var spawn: SpawnPath?
    /// An option that has to be on for `spawn`.
    public var requires: Option?

    public init(kinds: Set<EntryKind>? = nil, spawn: SpawnPath? = nil, requires: Option? = nil) {
        self.kinds = kinds
        self.spawn = spawn
        self.requires = requires
    }

    func matches(_ entry: JournalEntry) -> Bool {
        if let kinds, !kinds.contains(entry.kind) { return false }
        guard let spawn else { return true }
        return entry.deliveries.contains { delivery in
            guard delivery.spawn == spawn else { return false }
            return switch requires {
            case .show: delivery.options.show
            case .log: delivery.options.log
            case nil: true
            }
        }
    }
}

public struct JournalPage: Equatable, Sendable {
    public let entries: [JournalEntry]
    /// Everything that matches up to here has been read, even if nothing did.
    public let through: LineID?
}

/// A filter and how far it has read.
public struct JournalReader: Sendable {
    public let filter: JournalFilter
    public private(set) var position: LineID?

    public init(filter: JournalFilter, after position: LineID? = nil) {
        self.filter = filter
        self.position = position
    }

    public mutating func next(from journal: Journal, limit: Int = .max) -> [JournalEntry] {
        let page = journal.read(filter, after: position, limit: limit)
        position = page.through
        return page.entries
    }
}
