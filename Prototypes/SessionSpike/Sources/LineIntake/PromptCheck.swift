import SessionTypes

/// Decides whether unfinished text is a prompt. It can do nothing else, and
/// keeps nothing between calls.
public protocol PromptChecking: Sendable {
    func check(_ candidate: PromptCandidate) throws -> Pending
}

public struct PromptCandidate: Equatable, Sendable {
    public let text: StyledText
    /// The last few finished lines, oldest first.
    public let recent: [ReceivedLine]
    /// Whether a GA or EOR has arrived on this connection.
    public let sawPromptMark: Bool

    public init(text: StyledText, recent: [ReceivedLine], sawPromptMark: Bool) {
        self.text = text
        self.recent = recent
        self.sawPromptMark = sawPromptMark
    }
}

public enum Pending: Equatable, Sendable {
    case wait, closeAsPrompt
}
