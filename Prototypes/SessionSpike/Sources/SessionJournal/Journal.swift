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
        ending: Ending? = nil, causedBy: LineID? = nil, isPrivate: Bool = false
    ) -> JournalEntry {
        let entry = JournalEntry(
            id: nextID, kind: kind, arrival: arrival, text: text,
            presented: presented == text ? nil : presented, deliveries: deliveries, ending: ending, causedBy: causedBy,
            isPrivate: isPrivate)
        entries.append(entry)
        return entry
    }

    /// Reads entries after a position, in order.
    public func read(_ filter: JournalFilter, after position: LineID?, limit: Int = .max) -> JournalPage {
        var found: [JournalEntry] = []
        for entry in entries.dropFirst(Int(clamping: position?.rawValue ?? 0)) where filter.matches(entry) {
            found.append(entry)
            if found.count == limit { return JournalPage(entries: found, through: entry.id) }
        }
        let end = entries.last?.id
        return JournalPage(entries: found, through: [position, end].compactMap(\.self).max())
    }
}
