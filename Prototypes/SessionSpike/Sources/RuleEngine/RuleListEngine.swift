import Foundation
import SessionTypes

/// What the engine keeps between events.
public struct RuleState: Equatable, Sendable {
    /// Session variables that are set.
    public internal(set) var variables: [String: StyledText]
    var lastRun: [String: Date] = [:]
}

/// A step written in code. It has no other effect, and gives equal results for
/// equal text.
public typealias TextFunction = @Sendable (StyledText) throws -> StyledText

/// Considers each rule once per event, in order. Reads only its arguments.
public struct RuleListEngine: SessionEventEngine {
    public let rules: [Rule]
    public let initialState: RuleState
    private let functions: [String: TextFunction]

    /// - Parameter sessionVariables: Every session variable, with its starting
    ///   value if it has one.
    public init(
        rules: [Rule], sessionVariables: [String: StyledText?] = [:], functions: [String: TextFunction] = [:]
    ) throws(RuleListError) {
        var problems: [RuleProblem] = []
        var names: Set<String> = []
        for rule in rules {
            if !names.insert(rule.name).inserted { problems.append(RuleProblem(rule: rule.name, reason: .duplicateName)) }
            problems += rule.problems(sessionVariables: Set(sessionVariables.keys), functions: Set(functions.keys))
                .map { RuleProblem(rule: rule.name, reason: $0) }
        }
        guard problems.isEmpty else { throw RuleListError(problems: problems) }
        self.rules = rules
        self.functions = functions
        initialState = RuleState(variables: sessionVariables.compactMapValues(\.self))
    }

    public func process(
        _ line: ReceivedLine, destinations: [SpawnPath], context: Conditions, state: inout RuleState
    ) -> (plan: LinePlan, trace: [RuleTrace]) {
        var run = EventRun(
            received: line.text, deliveries: destinations.map { Delivery(spawn: $0) }, state: state, functions: functions)
        let trace = rules.map { rule in
            let applies = if case .text(let kinds) = rule.when { kinds.contains(TextKind(line.ending)) } else { false }
            return run.consider(rule, applies: applies, conditions: context)
        }
        state = run.state
        let presented = run.output?.text
        return (
            LinePlan(
                presented: presented == line.text ? nil : presented, deliveries: run.deliveries,
                commands: run.commands, notices: run.notices),
            trace
        )
    }

    public func handle(
        _ event: SessionEvent, context: Conditions, state: inout RuleState
    ) -> (plan: EventPlan, trace: [RuleTrace]) {
        var run = EventRun(received: nil, deliveries: [], state: state, functions: functions)
        let trace = rules.map { run.consider($0, applies: $0.when == .event(event), conditions: context) }
        state = run.state
        return (EventPlan(commands: run.commands, notices: run.notices), trace)
    }
}
