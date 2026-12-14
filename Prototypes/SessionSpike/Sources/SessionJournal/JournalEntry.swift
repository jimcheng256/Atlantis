import Foundation
import SessionTypes

public enum EntryKind: String, CaseIterable, Sendable {
    /// Text from the server, however it ended.
    case received
    /// A line the user typed for the server. The send it becomes is separate.
    case typedInput
    /// A line the user typed for Atlantis.
    case localCommand
    case typedSend
    case automaticSend
    /// A status message or the output of a local command.
    case status
    /// Text a rule wrote to a spawn.
    case written
}

/// One finished thing that happened in a session. Never changes once recorded.
public struct JournalEntry: Equatable, Sendable {
    public let id: LineID
    public let kind: EntryKind
    public let arrival: Date
    public let text: StyledText
    /// The text as rules changed it, if that differs.
    public let presented: StyledText?
    public let deliveries: [Delivery]
    public let ending: Ending?
    public let causedBy: LineID?
    /// Whether the text was replaced, because it held a password or the like.
    public let isPrivate: Bool
}
