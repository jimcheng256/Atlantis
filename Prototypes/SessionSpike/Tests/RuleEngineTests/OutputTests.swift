import Foundation
import RuleEngine
import SessionTypes
import Testing

@Suite struct OutputTests {
    private static func template(_ name: String, _ text: TextTemplate) -> Rule {
        Rule(name: name, steps: [.show(.template(text))])
    }
    private static func highlight(_ name: String, _ word: String, _ index: UInt8) -> Rule {
        Rule(name: name, steps: [.show(.highlighting(.line, regex(word), capture: nil, ink(index)))])
    }

    private static let pairs: [(Rule, Rule)] = [
        (template("A", "one"), template("B", "two")),
        (highlight("A", "Bob", 1), highlight("B", "hi", 2)),
        (template("A", "one"), highlight("B", "hi", 2)),
        (highlight("A", "Bob", 1), template("B", "two")),
    ]

    @Test("D6: the last write wins, and a discarded change is reported", arguments: pairs)
    func lastWriteWins(first: Rule, second: Rule) throws {
        for (earlier, later) in [(first, second), (second, first)] {
            var bench = try Bench(earlier, later)
            var alone = try Bench(later)
            for _ in 1...2 {
                let (plan, trace) = bench.run("Bob: hi")
                #expect(plan.presented == alone.run("Bob: hi").plan.presented)
                #expect(trace.map { $0.steps[0].overwrote } == [nil, earlier.name])
                #expect(plan.notices == [Notice(
                    text: StyledText("Rule \"\(later.name)\" replaced what rule \"\(earlier.name)\" wrote for a line."),
                    key: ["overwrote", earlier.name, later.name], scope: .session)])
            }
        }
    }

    @Test("D6: an earlier write that changed nothing isn't reported")
    func unchangedWrite() throws {
        var bench = try Bench(Self.highlight("A", "zzz", 1), Self.template("B", "two"))
        let (plan, trace) = bench.run("Bob: hi")
        #expect(plan.presented == "two" && plan.notices.isEmpty && trace[1].steps[0].overwrote == nil)
    }

    @Test("D6: each write is compared with the one before it")
    func threeWrites() throws {
        var bench = try Bench(Self.template("A", "one"), Self.highlight("B", "zzz", 1), Self.template("C", "three"))
        #expect(bench.run("Bob: hi").plan.notices.map(\.key) == [["overwrote", "A", "B"]])
        // The last write puts the received text back.
        #expect(try { var bench = try Bench(Self.template("A", "one"), Self.highlight("B", "zzz", 1))
            return bench.run("Bob: hi").plan.presented }() == nil)
    }

    private static let bob = StyledText("Bob", style: color(1))
    private static let hi = StyledText("hi", style: color(2))
    private static let combinations: [(StyledText, StyledText?)] = [
        ("Bob: hi", bob + ": " + hi), ("Bob: no", bob + ": no"), ("Ann: hi", "Ann: " + hi), ("Ann: no", nil),
    ]

    @Test("D7: highlights are combined through a variable", arguments: combinations)
    func combined(text: StyledText, expected: StyledText?) throws {
        var bench = try Bench(
            Rule(name: "A", steps: [.set("a", .highlighting(.line, regex("Bob"), capture: nil, ink(1)))]),
            Rule(name: "B", steps: [.show(.highlighting(.variable("a"), regex("hi"), capture: nil, ink(2)))]))
        let plan = bench.run(text).plan
        #expect(plan.presented == expected && plan.notices.isEmpty)
    }

    @Test("D7: every match is highlighted, or one capture of each")
    func everyMatch() throws {
        var bench = try Bench(
            Rule(name: "A", steps: [.show(.highlighting(.line, regex("<(?<name>\\w+)>"), capture: "name", ink(1)))]))
        #expect(bench.run("<a> <b>").plan.presented
            == "<" + StyledText("a", style: color(1)) + "> <" + StyledText("b", style: color(1)) + ">")
    }

    @Test("D5: a capture doesn't carry a highlight from another rule")
    func captureAfterHighlight() throws {
        var bench = try Bench(
            Self.highlight("A", "Bob", 1),
            Rule(name: "B", conditions: [.matches(.line, whole("{who}: {what}"))], steps: [.show(.template("{who}"))]))
        #expect(bench.run("Bob: hi").plan.presented == "Bob")
    }
}

@Suite struct DestinationTests {
    private func deliveries(_ steps: [Step], to spawns: [SpawnPath] = ["A", "B"]) throws -> [Delivery] {
        var bench = try Bench(Rule(name: "a", steps: steps))
        return bench.run("x", to: spawns).plan.deliveries
    }

    @Test("D1, D2: destinations keep their order, and one can't be added twice")
    func adding() throws {
        #expect(try deliveries([]).map(\.spawn) == ["A", "B"])
        #expect(try deliveries([
            .setOptions(.spawn("A"), OptionsChange(show: false)), .addDestination("A"), .addDestination("C"),
        ]) == [Delivery(spawn: "A", options: .init(show: false)), Delivery(spawn: "B"), Delivery(spawn: "C")])
    }

    @Test("D3: options are set for one destination or all")
    func options() throws {
        #expect(try deliveries([.setOptions(.spawn("B"), OptionsChange(log: false, activity: false))])
            == [Delivery(spawn: "A"), Delivery(spawn: "B", options: .init(log: false, activity: false))])
        #expect(try deliveries([.setOptions(.all, OptionsChange(activity: false))]).map(\.options.activity) == [false, false])
        #expect(try deliveries([.setOptions(.spawn("Z"), OptionsChange(show: false))]) == [Delivery(spawn: "A"), Delivery(spawn: "B")])
    }

    @Test("D4: a gag only turns off show, and removing turns off everything")
    func gag() throws {
        #expect(try deliveries([.gag]).map(\.options) == Array(repeating: .init(show: false), count: 2))
        #expect(try deliveries([.removeDestination("A")]) == [Delivery(spawn: "B")])
        #expect(try deliveries([.removeDestination("A"), .removeDestination("B")]) == [])
    }
}
