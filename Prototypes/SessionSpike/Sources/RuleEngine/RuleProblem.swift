import SessionTypes

/// A mistake in the rule list itself.
public struct RuleProblem: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case duplicateName
        case undeclaredVariable(Variable)
        case unknownFunction(String)
        case duplicateCapture(String)
        /// A highlight names a capture that its pattern doesn't have.
        case unknownCapture(String)
        /// A condition or step uses the line, in a rule for an event that has
        /// none.
        case needsLine
    }

    public let rule: String
    public let reason: Reason
}

public struct RuleListError: Error, Equatable {
    public let problems: [RuleProblem]
}

extension Rule {
    func problems(sessionVariables: Set<String>, functions: Set<String>) -> [RuleProblem.Reason] {
        var reasons: [RuleProblem.Reason] = []
        let hasLine = if case .text = when { true } else { false }
        var captures: Set<String> = []

        func check(_ variable: Variable) {
            if variable.lifetime == .session, !sessionVariables.contains(variable.name) {
                reasons.append(.undeclaredVariable(variable))
            }
        }
        func check(_ source: TextSource) {
            switch source {
            case .line: if !hasLine { reasons.append(.needsLine) }
            case .variable(let variable): check(variable)
            }
        }
        func check(_ template: TextTemplate, captures: Set<String>) {
            for name in template.names where !captures.contains(name) { check(Variable(name)) }
        }
        func check(_ expression: TextExpression) {
            switch expression {
            case .copy(let source): check(source)
            case .template(let template): check(template, captures: captures)
            case .replacing(let source, let pattern, let template):
                check(source)
                check(template, captures: captures.union(pattern.captureNames))
            case .highlighting(let source, let pattern, let capture, _):
                check(source)
                if let capture, !pattern.captureNames.contains(capture) { reasons.append(.unknownCapture(capture)) }
            case .function(let name, let source):
                if !functions.contains(name) { reasons.append(.unknownFunction(name)) }
                check(source)
            }
        }

        for condition in conditions {
            switch condition {
            case .matches(let source, let pattern):
                check(source)
                for name in pattern.captureNames where !captures.insert(name).inserted {
                    reasons.append(.duplicateCapture(name))
                }
            case .isSet(let variable), .isNotSet(let variable): check(variable)
            }
        }
        for step in steps {
            switch step {
            case .set(let variable, let expression):
                check(variable)
                check(expression)
            case .show(let expression):
                if !hasLine { reasons.append(.needsLine) }
                check(expression)
            case .send(let expression), .write(let expression, _), .notify(let expression):
                check(expression)
            case .addDestination, .removeDestination, .setOptions:
                if !hasLine { reasons.append(.needsLine) }
            }
        }
        return reasons
    }
}
