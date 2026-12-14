import SessionJournal
import SessionTypes

/// How to recognize lines that belong together.
public struct BlockRule: Sendable {
    public let kind: String
    public let first: Pattern
    /// Lines between the first and last that don't match this are left out.
    public let member: Pattern
    public let last: Pattern
    /// How many received lines to wait for the last one.
    public let limit: Int

    public init(kind: String, first: Pattern, member: Pattern, last: Pattern, limit: Int) {
        self.kind = kind
        self.first = first
        self.member = member
        self.last = last
        self.limit = limit
    }
}

/// Lines that belong together. Not a range, because unrelated lines can
/// arrive in the middle. Its kind and first line identify it.
public struct Block: Equatable, Sendable {
    public enum State: Sendable {
        case open, complete
        /// Closed without its last line.
        case incomplete
    }

    public let kind: String
    public internal(set) var lines: [LineID]
    public internal(set) var state: State

    public init(kind: String, lines: [LineID], state: State) {
        self.kind = kind
        self.lines = lines
        self.state = state
    }
}

/// Groups finished lines from the journal. Building from the start gives the
/// same blocks as following along.
public struct BlockReader: Sendable {
    /// In the order of their first lines.
    public private(set) var blocks: [Block] = []
    private let rules: [BlockRule]
    private var reader = JournalReader(filter: JournalFilter(kinds: [.received]))
    /// By rule, the open block and how many more lines it can wait for.
    private var open: [Int: (block: Int, remaining: Int)] = [:]

    public init(rules: [BlockRule]) {
        self.rules = rules
    }

    public mutating func update(from journal: Journal) {
        for entry in reader.next(from: journal) {
            for (index, rule) in rules.enumerated() { add(entry, to: rule, at: index) }
        }
    }

    private mutating func add(_ entry: JournalEntry, to rule: BlockRule, at index: Int) {
        let text = entry.text.string
        if rule.first.firstMatch(in: text) != nil {
            close(index, as: .incomplete)
            blocks.append(Block(kind: rule.kind, lines: [entry.id], state: .open))
            open[index] = (blocks.count - 1, rule.limit)
        } else if let current = open[index] {
            let isLast = rule.last.firstMatch(in: text) != nil
            if isLast || rule.member.firstMatch(in: text) != nil { blocks[current.block].lines.append(entry.id) }
            open[index]?.remaining -= 1
            if isLast {
                close(index, as: .complete)
            } else if current.remaining == 1 {
                close(index, as: .incomplete)
            }
        }
        if entry.ending == .disconnected { close(index, as: .incomplete) }
    }

    private mutating func close(_ index: Int, as state: Block.State) {
        guard let current = open.removeValue(forKey: index) else { return }
        blocks[current.block].state = state
    }
}
