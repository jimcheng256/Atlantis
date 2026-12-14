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

/// Accepts text that a pattern matches from start to end. Not used once the
/// world has marked a prompt itself.
public struct PatternPromptCheck: PromptChecking {
    public let pattern: Pattern

    public init(_ pattern: Pattern) {
        self.pattern = pattern
    }

    public func check(_ candidate: PromptCandidate) -> Pending {
        !candidate.sawPromptMark && pattern.matchesAll(of: candidate.text.string) ? .closeAsPrompt : .wait
    }
}
