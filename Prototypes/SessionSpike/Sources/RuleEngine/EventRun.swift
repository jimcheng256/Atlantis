import Foundation
import SessionTypes

/// One event passing through the rules. Discarded afterwards, except for
/// `state`.
struct EventRun {
    /// The line as received, or nil for an event without one.
    let received: StyledText?
    var deliveries: [Delivery]
    var state: RuleState
    let functions: [String: TextFunction]
    /// The last write to what the line shows, and the rule that made it.
    var output: (rule: String, text: StyledText)?
    var commands: [Command] = []
    var notices: [Notice] = []
    private var variables: [String: StyledText] = [:]

    init(received: StyledText?, deliveries: [Delivery], state: RuleState, functions: [String: TextFunction]) {
        self.received = received
        self.deliveries = deliveries
        self.state = state
        self.functions = functions
    }

    mutating func consider(_ rule: Rule, applies: Bool, conditions: Conditions) -> RuleTrace {
        guard rule.isEnabled else { return skipped(rule, .disabled) }
        guard applies else { return skipped(rule, .otherTrigger) }
        var captures: [String: StyledText] = [:]
        for condition in rule.conditions {
            if let reason = check(condition, captures: &captures) { return skipped(rule, reason) }
        }
        if let failed = rule.onlyIf.first(where: { !$0.holds(in: conditions) }) {
            return skipped(rule, .guardFailed(failed))
        }
        if let limit = rule.limit, let last = state.lastRun[rule.name], conditions.time >= last {
            let end = last.addingTimeInterval(limit)
            if conditions.time < end { return skipped(rule, .coolingDown(until: end)) }
        }
        state.lastRun[rule.name] = conditions.time
        return run(rule, captures: captures)
    }

    private func skipped(_ rule: Rule, _ reason: SkipReason) -> RuleTrace {
        RuleTrace(rule: rule.name, outcome: .skipped(reason), steps: [])
    }

    // MARK: Conditions

    /// Why a condition doesn't hold, or nil if it does.
    private func check(_ condition: Condition, captures: inout [String: StyledText]) -> SkipReason? {
        switch condition {
        case .isSet(let variable):
            return value(of: variable) == nil ? .unset(variable) : nil
        case .isNotSet(let variable):
            return value(of: variable) == nil ? nil : .alreadySet(variable)
        case .matches(let source, let pattern):
            let text: StyledText
            switch source {
            case .line:
                guard let received else { return .noMatch(source) }
                text = received
            case .variable(let variable):
                guard let value = value(of: variable) else { return .unset(variable) }
                text = value
            }
            guard let match = pattern.firstMatch(in: text.string) else { return .noMatch(source) }
            captures.merge(Self.captures(of: pattern, match, in: text)) { _, new in new }
            return nil
        }
    }

    /// A capture that took part in no text is empty.
    private static func captures(
        of pattern: Pattern, _ match: PatternMatch, in text: StyledText
    ) -> [String: StyledText] {
        Dictionary(uniqueKeysWithValues: Set(pattern.captureNames).map { name in
            (name, match.captures[name].map { text[$0] } ?? StyledText())
        })
    }

    private func value(of variable: Variable) -> StyledText? {
        switch variable.lifetime {
        case .event: variables[variable.name]
        case .session: state.variables[variable.name]
        }
    }

    // MARK: Steps

    private mutating func run(_ rule: Rule, captures: [String: StyledText]) -> RuleTrace {
        var steps = rule.steps.map { StepTrace(step: $0) }
        for index in steps.indices {
            do {
                try perform(&steps[index], of: rule, captures: captures)
                steps[index].outcome = .ran
            } catch {
                steps[index].outcome = .failed(error)
                notices.append(Self.notice(for: error, in: rule, step: index + 1))
                return RuleTrace(rule: rule.name, outcome: .stopped(step: index + 1, error), steps: steps)
            }
        }
        return RuleTrace(rule: rule.name, outcome: .ran, steps: steps)
    }

    private static func notice(for problem: StepProblem, in rule: Rule, step: Int) -> Notice {
        let (message, key) = switch problem {
        case .unset(let variable): ("\"\(variable)\" isn't set", variable.description)
        // The parentheses keep a function apart from a variable of that name.
        case .functionFailed(let name, let reason): ("the function \"\(name)\" failed: \(reason)", "\(name)()")
        }
        return Notice(
            text: StyledText("Rule \"\(rule.name)\", step \(step): \(message). The rule was stopped."),
            key: ["stopped", rule.name, key], scope: .connection)
    }

    private mutating func perform(
        _ trace: inout StepTrace, of rule: Rule, captures: [String: StyledText]
    ) throws(StepProblem) {
        switch trace.step {
        case .set(let variable, let expression):
            let text = try evaluate(expression, captures, &trace)
            switch variable.lifetime {
            case .event: variables[variable.name] = text
            case .session: state.variables[variable.name] = text
            }
        case .show(let expression):
            let text = try evaluate(expression, captures, &trace)
            if let output, output.text != received {
                trace.overwrote = output.rule
                notices.append(Notice(
                    text: StyledText("Rule \"\(rule.name)\" replaced what rule \"\(output.rule)\" wrote for a line."),
                    key: ["overwrote", output.rule, rule.name], scope: .session))
            }
            output = (rule.name, text)
        case .addDestination(let spawn):
            if !deliveries.contains(where: { $0.spawn == spawn }) { deliveries.append(Delivery(spawn: spawn)) }
        case .removeDestination(let spawn):
            deliveries.removeAll { $0.spawn == spawn }
        case .setOptions(let scope, let change):
            for index in deliveries.indices where scope == .all || scope == .spawn(deliveries[index].spawn) {
                deliveries[index].options.apply(change)
            }
        case .send(let expression):
            commands.append(.send(try evaluate(expression, captures, &trace)))
        case .write(let expression, let spawn):
            commands.append(.write(try evaluate(expression, captures, &trace), to: spawn))
        case .notify(let expression):
            commands.append(.notify(try evaluate(expression, captures, &trace)))
        }
    }

    private func evaluate(
        _ expression: TextExpression, _ captures: [String: StyledText], _ trace: inout StepTrace
    ) throws(StepProblem) -> StyledText {
        let result: StyledText
        switch expression {
        case .copy(let source):
            result = try read(source, &trace)
        case .template(let template):
            result = try fill(template, captures, style: .plain, &trace)
        case .replacing(let source, let pattern, let template):
            let text = try read(source, &trace)
            var replaced = StyledText()
            var position = text.string.startIndex
            for match in pattern.matches(in: text.string) {
                replaced.append(text[position..<match.range.lowerBound])
                let own = Self.captures(of: pattern, match, in: text)
                let style = text.style(at: match.range.lowerBound) ?? .plain
                replaced.append(try fill(template, captures, match: own, style: style, &trace))
                position = match.range.upperBound
            }
            replaced.append(text[position..<text.string.endIndex])
            result = replaced
        case .highlighting(let source, let pattern, let capture, let highlight):
            let text = try read(source, &trace)
            // Coloring doesn't change the string, so the ranges stay valid.
            result = pattern.matches(in: text.string).reduce(text) { colored, match in
                let range = if let capture { match.captures[capture] } else { match.range }
                return range.map { colored.coloring($0, highlight) } ?? colored
            }
        case .function(let name, let source):
            let text = try read(source, &trace)
            guard let function = functions[name] else { throw .functionFailed(name, "it doesn't exist") }
            do {
                result = try function(text)
            } catch {
                throw .functionFailed(name, "\(error)")
            }
        }
        trace.produced = result
        return result
    }

    private func read(_ source: TextSource, _ trace: inout StepTrace) throws(StepProblem) -> StyledText {
        let text: StyledText
        switch source {
        case .line:
            // The rule list is checked for this when the engine is created.
            text = received ?? StyledText()
        case .variable(let variable):
            guard let value = value(of: variable) else { throw .unset(variable) }
            text = value
        }
        trace.note(source.description, text)
        return text
    }

    private func fill(
        _ template: TextTemplate, _ captures: [String: StyledText], match: [String: StyledText] = [:],
        style: TextStyle, _ trace: inout StepTrace
    ) throws(StepProblem) -> StyledText {
        var result = StyledText()
        for part in template.parts {
            switch part {
            case .fixed(let text):
                result.append(text, style: style)
            case .placeholder(let name):
                // Not in the trace, because there can be one for every match.
                if let capture = match[name] {
                    result.append(capture)
                } else if let capture = captures[name] {
                    trace.note(name, capture)
                    result.append(capture)
                } else {
                    result.append(try read(.variable(Variable(name)), &trace))
                }
            }
        }
        return result
    }
}

extension StepTrace {
    fileprivate mutating func note(_ name: String, _ text: StyledText) {
        let item = ReadText(name: name, text: text)
        if !read.contains(item) { read.append(item) }
    }
}

extension DeliveryOptions {
    fileprivate mutating func apply(_ change: OptionsChange) {
        show = change.show ?? show
        log = change.log ?? log
        activity = change.activity ?? activity
    }
}
