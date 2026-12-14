import Foundation
import SessionTypes

/// The session's record, in order. Only appends.
public struct Journal: Sendable {
    public private(set) var entries: [JournalEntry] = []

    public init() {}

    public var nextID: LineID { LineID(rawValue: UInt64(entries.count) + 1) }

    public func entry(_ id: LineID) -> JournalEntry? {
        guard id.rawValue >= 1, id < nextID else { return nil }
        return entries[Int(id.rawValue) - 1]
    }

    @discardableResult
    public mutating func append(
        _ kind: EntryKind, arrival: Date, text: StyledText, presented: StyledText? = nil, deliveries: [Delivery] = [],
        ending: Ending? = nil, causedBy: LineID? = nil
    ) -> JournalEntry {
        let entry = JournalEntry(
            id: nextID, kind: kind, arrival: arrival, text: text,
            presented: presented == text ? nil : presented, deliveries: deliveries, ending: ending, causedBy: causedBy)
        entries.append(entry)
        return entry
    }

    /// The entries after a position, or all of them.
    public func entries(after id: LineID?) -> ArraySlice<JournalEntry> {
        entries.dropFirst(Int(id?.rawValue ?? 0))
    }
}
