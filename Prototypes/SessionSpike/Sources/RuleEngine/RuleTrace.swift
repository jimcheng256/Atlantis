import Foundation
import SessionTypes

/// What happened to one rule for one event.
public struct RuleTrace: Equatable, Sendable {
    public let rule: String
    public let outcome: RuleOutcome
    /// Empty for a rule that didn't run.
    public let steps: [StepTrace]
}

public enum RuleOutcome: Equatable, Sendable {
    case ran
    /// Steps are numbered from 1.
    case stopped(step: Int, StepProblem)
    case skipped(SkipReason)
}

/// The first reason a rule didn't run.
public enum SkipReason: Equatable, Sendable {
    case disabled
    case otherTrigger
    case noMatch(TextSource)
    case unset(Variable)
    case alreadySet(Variable)
    case guardFailed(Guard)
    case coolingDown(until: Date)
}

public enum StepProblem: Error, Equatable, Sendable {
    case unset(Variable)
    case functionFailed(String, String)
}

public struct StepTrace: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        case ran
        case failed(StepProblem)
        case notRun
    }

    public struct ReadText: Equatable, Sendable {
        public let name: String
        public let text: StyledText
    }

    public let step: Step
    public internal(set) var outcome = Outcome.notRun
    public internal(set) var read: [ReadText] = []
    public internal(set) var produced: StyledText?
    /// The rule whose change to the line this step discarded.
    public internal(set) var overwrote: String?
}
