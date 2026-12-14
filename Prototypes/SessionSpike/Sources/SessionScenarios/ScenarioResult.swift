import Foundation
import RuleEngine
import SessionCore
import SessionJournal
import SessionTypes

/// What a scenario produced, and how it differs from what was expected.
public struct ScenarioResult: Sendable {
    public let output: ScenarioOutput
    public let expected: ScenarioOutput
    private let session: Session<RuleListEngine>

    init(session: Session<RuleListEngine>, expected: ScenarioOutput) {
        self.session = session
        self.expected = expected
        output = ScenarioOutput(
            spawns: Dictionary(uniqueKeysWithValues: session.openSpawns.map { view in
                (view.path.rawValue, view.lines.map(\.text.string) + [view.unfinished?.string].compactMap(\.self))
            }).filter { !$0.value.isEmpty },
            logs: session.openLogs.mapValues { $0.lines.map(\.text.string) }.filter { !$0.value.isEmpty },
            sent: session.sentToServer, notifications: session.notifications)
    }

    /// One line for each part that isn't as expected.
    public var differences: [String] {
        func compare(_ name: String, _ expected: [String]?, _ actual: [String]?) -> String? {
            let (expected, actual) = (expected ?? [], actual ?? [])
            return expected == actual ? nil : "\(name): expected \(expected), got \(actual)"
        }
        func compare(
            _ name: String, _ expected: [String: [String]], _ actual: [String: [String]]
        ) -> [String] {
            Set(expected.keys).union(actual.keys).sorted().compactMap { compare("\(name) \($0)", expected[$0], actual[$0]) }
        }
        return compare("spawn", expected.spawns, output.spawns) + compare("log", expected.logs, output.logs)
            + [compare("sent", expected.sent, output.sent),
                compare("notifications", expected.notifications, output.notifications)].compactMap(\.self)
    }

    public var outputText: String {
        func section(_ name: String, _ lines: [String]) -> String {
            lines.isEmpty ? "" : "\(name)\n" + lines.map { "  \($0)\n" }.joined()
        }
        return output.spawns.sorted { $0.key < $1.key }.map { section("Spawn \($0.key)", $0.value) }.joined()
            + output.logs.sorted { $0.key < $1.key }.map { section("Log \($0.key)", $0.value) }.joined()
            + section("Sent", output.sent) + section("Notifications", output.notifications)
    }

    /// Every rule's steps in order, with the text each one read and produced.
    public var traceText: String {
        session.traces.map { record in
            let title = switch record.source {
            case .line(let id):
                "\(id.rawValue). \(session.journal.entry(id).map { "\(Self.kind($0)): \(Self.quoted($0.text))" } ?? "")"
            case .event(.timer(let name)): "timer \(name)"
            case .event(.connected): "connected"
            case .event(.disconnected): "disconnected"
            }
            return title + "\n" + record.trace.map { Self.describe($0, at: record.time) }.joined()
        }.joined()
    }

    private static func kind(_ entry: JournalEntry) -> String {
        switch entry.ending {
        case .newline, nil: "line"
        case .prompt: "prompt"
        case .inputSent, .disconnected: "partial line"
        }
    }

    private static func quoted(_ text: StyledText) -> String { "\"\(text.string)\"" }

    private static func describe(_ trace: RuleTrace, at time: Date) -> String {
        let outcome = switch trace.outcome {
        case .ran: "ran"
        case .stopped(let step, _): "stopped at step \(step)"
        case .skipped(let reason): describe(reason, at: time)
        }
        let steps = trace.steps.enumerated().map { index, step in
            var lines = ["\(index + 1). \(describe(step.step))"]
            lines += step.read.map { "   \($0.name): \(quoted($0.text))" }
            switch step.outcome {
            case .ran: lines += step.produced.map { ["   -> \(quoted($0))"] } ?? []
            case .failed(.unset(let variable)): lines.append("   failed: \(variable) isn't set")
            case .failed(.functionFailed(let name, let reason)): lines.append("   failed: \(name): \(reason)")
            case .notRun: lines.append("   not run")
            }
            lines += step.overwrote.map { ["   replaced what \($0) wrote"] } ?? []
            return lines.map { "    \($0)\n" }.joined()
        }
        return "  \(trace.rule): \(outcome)\n" + steps.joined()
    }

    private static func describe(_ reason: SkipReason, at time: Date) -> String {
        switch reason {
        case .disabled: "turned off"
        case .otherTrigger: "for something else"
        case .noMatch(let source): "no match in \(source)"
        case .unset(let variable): "\(variable) isn't set"
        case .alreadySet(let variable): "\(variable) is set"
        case .guardFailed(let check): "stopped by a condition: \(check)"
        case .coolingDown(let end): "cooling down for \(Int(end.timeIntervalSince(time).rounded(.up))) more seconds"
        }
    }

    private static func describe(_ step: Step) -> String {
        switch step {
        case .set(let variable, _): "set \(variable)"
        case .show: "show"
        case .send: "send"
        case .write(_, let spawn): "write to \(spawn.rawValue)"
        case .notify: "notify"
        case .addDestination(let spawn): "add \(spawn.rawValue)"
        case .removeDestination(let spawn): "remove \(spawn.rawValue)"
        case .setOptions(.all, _): "options for every destination"
        case .setOptions(.spawn(let spawn), _): "options for \(spawn.rawValue)"
        }
    }
}
