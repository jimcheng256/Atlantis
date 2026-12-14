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
    private var position: LineID?

    public init(path: SpawnPath) {
        self.path = path
    }

    /// Everything on screen. Unfinished text is always last.
    public var plainText: String {
        (lines.map(\.text) + [unfinished].compactMap(\.self)).map(\.string).joined(separator: "\n")
    }

    public mutating func update(from journal: Journal) {
        for entry in journal.entries(after: position) {
            position = entry.id
            guard let delivery = entry.deliveries.first(where: { $0.spawn == path }), delivery.options.show
            else { continue }
            let text = delivery.text ?? entry.presented ?? entry.text
            lines.append(ReaderLine(id: entry.id, time: entry.arrival, text: text))
        }
    }
}

/// What a world log has written, read from the journal.
public struct Log: Sendable {
    public private(set) var lines: [ReaderLine] = []
    private var position: LineID?

    public init() {}

    public var plainText: String { lines.map(\.text.string).joined(separator: "\n") }

    public mutating func update(from journal: Journal) {
        for entry in journal.entries(after: position) {
            position = entry.id
            guard entry.kind == .received else { continue }
            lines.append(ReaderLine(id: entry.id, time: entry.arrival, text: entry.text))
        }
    }
}
