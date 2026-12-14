import SessionTypes

/// What the engine keeps between events.
public struct RuleState: Equatable, Sendable {}

/// Considers each rule once per event, in order. Reads only its arguments.
public struct RuleListEngine: SessionEventEngine {
    public let rules: [Rule]

    public init(rules: [Rule]) {
        self.rules = rules
    }

    public var initialState: RuleState { RuleState() }

    public func process(
        _ line: ReceivedLine, destinations: [SpawnPath], context: Conditions, state: inout RuleState
    ) -> LinePlan {
        var presented = line.text
        for rule in rules where rule.isEnabled {
            guard rule.conditions.allSatisfy({ holds($0, line) }) else { continue }
            for case .show(let expression) in rule.steps {
                presented = evaluate(expression, line)
            }
        }
        return LinePlan(
            presented: presented == line.text ? nil : presented,
            deliveries: destinations.map { Delivery(spawn: $0) })
    }

    public func handle(_ event: SessionEvent, context: Conditions, state: inout RuleState) -> EventPlan {
        EventPlan()
    }

    private func holds(_ condition: Condition, _ line: ReceivedLine) -> Bool {
        switch condition {
        case .matches(.line, let pattern): pattern.firstMatch(in: line.text.string) != nil
        }
    }

    private func evaluate(_ expression: TextExpression, _ line: ReceivedLine) -> StyledText {
        switch expression {
        case .highlighting(.line, let pattern, let capture, let highlight):
            guard let match = pattern.firstMatch(in: line.text.string) else { return line.text }
            guard let range = capture.map({ match.captures[$0] }) ?? match.range else { return line.text }
            return line.text.coloring(range, highlight)
        }
    }
}
