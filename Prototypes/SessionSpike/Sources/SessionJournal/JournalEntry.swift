import Foundation
import SessionTypes

/// One finished thing that happened in a session. Never changes once recorded.
public struct JournalEntry: Equatable, Sendable {
    public let id: LineID
    public let arrival: Date
    public let text: StyledText
    /// The text as rules changed it, if that differs.
    public let presented: StyledText?
    public let deliveries: [Delivery]
    public let ending: Ending?
    public let causedBy: LineID?
}
