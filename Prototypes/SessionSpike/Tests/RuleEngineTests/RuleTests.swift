import Foundation
import RuleEngine
import SessionTypes
import Testing

private let start = Date(timeIntervalSinceReferenceDate: 0)
private let red = Highlight(foreground: .indexed(1))
private let green = Highlight(foreground: .indexed(2))

func line(_ text: StyledText, ending: Ending = .newline, id: UInt64 = 1) -> ReceivedLine {
    ReceivedLine(id: LineID(rawValue: id), arrival: start, text: text, ending: ending)
}

@Suite struct HighlightRuleTests {
    private func plan(_ rules: [Rule], _ text: StyledText) -> LinePlan {
        let engine = RuleListEngine(rules: rules)
        var state = engine.initialState
        return engine.process(line(text), destinations: ["Pages"], context: Conditions(time: start), state: &state)
    }

    @Test("R1, D1: a matching rule colors the line, and destinations pass through")
    func highlight() throws {
        let pages = try Pattern(template: "{who} pages: {message}")
        let rule = Rule(
            name: "Pages", conditions: [.matches(.line, pages)],
            steps: [.show(.highlighting(.line, pages, capture: "who", red))])
        let result = plan([rule], "Bob pages: hi")
        #expect(result.presented?.segments == [
            .init("Bob", TextStyle(foreground: .indexed(1))), .init(" pages: hi", .plain),
        ])
        #expect(result.deliveries == [Delivery(spawn: "Pages")])
        #expect(plan([rule], "Bob waves.").presented == nil)
    }

    @Test("R1: a disabled rule doesn't run")
    func disabled() throws {
        let all = try Pattern(template: "{all}")
        let rule = Rule(
            name: "All", isEnabled: false, conditions: [.matches(.line, all)],
            steps: [.show(.highlighting(.line, all, capture: nil, red))])
        #expect(plan([rule], "x").presented == nil)
    }

    @Test("R1, R2, D6: each rule reads the received line, in order, and the last write wins")
    func order() throws {
        let bob = try Pattern(regularExpression: "Bob")
        let hi = try Pattern(regularExpression: "hi")
        let first = Rule(
            name: "Bob", conditions: [.matches(.line, bob)],
            steps: [.show(.highlighting(.line, bob, capture: nil, red))])
        let second = Rule(
            name: "hi", conditions: [.matches(.line, hi)],
            steps: [.show(.highlighting(.line, hi, capture: nil, green))])
        #expect(plan([first, second], "Bob: hi").presented?.segments == [
            .init("Bob: ", .plain), .init("hi", TextStyle(foreground: .indexed(2))),
        ])
        #expect(plan([second, first], "Bob: hi").presented?.segments == [
            .init("Bob", TextStyle(foreground: .indexed(1))), .init(": hi", .plain),
        ])
    }
}
