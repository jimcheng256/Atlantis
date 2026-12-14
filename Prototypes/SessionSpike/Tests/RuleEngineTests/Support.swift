import Foundation
import RuleEngine
import SessionTypes

func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }

func color(_ index: UInt8) -> TextStyle { TextStyle(foreground: .indexed(index)) }
func ink(_ index: UInt8) -> Highlight { Highlight(foreground: .indexed(index)) }

func line(_ text: StyledText, _ ending: Ending = .newline, id: UInt64 = 1) -> ReceivedLine {
    ReceivedLine(id: LineID(rawValue: id), arrival: at(0), text: text, ending: ending)
}

/// The whole text has to match.
func whole(_ source: String) -> Pattern { try! Pattern(template: source) }
/// Any part of the text can match.
func part(_ source: String) -> Pattern { try! Pattern(template: source, extent: .part) }
func regex(_ source: String) -> Pattern { try! Pattern(regularExpression: source) }

/// An engine with the state it keeps between events.
struct Bench {
    let engine: RuleListEngine
    var state: RuleState
    var conditions = Conditions(time: at(0))

    init(_ rules: Rule..., variables: [String: StyledText?] = [:], functions: [String: TextFunction] = [:]) throws {
        engine = try RuleListEngine(rules: rules, sessionVariables: variables, functions: functions)
        state = engine.initialState
    }

    mutating func run(
        _ text: StyledText, _ ending: Ending = .newline, to spawns: [SpawnPath] = ["Main"]
    ) -> (plan: LinePlan, trace: [RuleTrace]) {
        engine.process(line(text, ending), destinations: spawns, context: conditions, state: &state)
    }

    mutating func raise(_ event: SessionEvent) -> (plan: EventPlan, trace: [RuleTrace]) {
        engine.handle(event, context: conditions, state: &state)
    }
}
