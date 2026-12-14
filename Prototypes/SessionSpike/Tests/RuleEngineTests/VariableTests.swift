import Foundation
import RuleEngine
import SessionTypes
import Testing

private struct Broken: Error {}

@Suite struct VariableTests {
    private static let cleanUp = Rule(
        name: "Clean up pages", conditions: [.matches(.line, whole("[{time}] {who} pages: {message}"))],
        steps: [.set("cleaned", .template("{who}: {message}"))])
    private static let urgent = Rule(
        name: "Urgent pages", conditions: [.isSet("cleaned"), .matches(.variable("cleaned"), whole("{who}: URGENT {rest}"))],
        steps: [.set("session.last", .template("{who}"))])

    @Test("V1, V3: a value reaches later rules, and is gone on the next line")
    func eventVariable() throws {
        var bench = try Bench(Self.cleanUp, Self.urgent, variables: ["last": nil])
        #expect(bench.run("[9:14] Bob pages: URGENT fire").trace.map(\.outcome) == [.ran, .ran])
        #expect(bench.state.variables["last"] == "Bob")
        #expect(bench.run("It rains.").trace.map(\.outcome) == [.skipped(.noMatch(.line)), .skipped(.unset("cleaned"))])
    }

    @Test("V1: a session variable lasts, and can start with a value")
    func sessionVariable() throws {
        var bench = try Bench(
            Rule(name: "a", steps: [.set("session.n", .template("{session.n}x")), .show(.copy(.variable("session.n")))]),
            variables: ["n": "-"])
        #expect(bench.run("1").plan.presented == "-x")
        #expect(bench.run("2").plan.presented == "-xx")
    }

    @Test("V2, V11: a step that reads an unset variable stops its rule there")
    func unsetInAStep() throws {
        for (steps, failing) in [
            ([Step.show(.copy(.variable("a"))), .set("b", .template("1"))], 1),
            ([.set("b", .template("1")), .show(.template("<{a}>")), .set("c", .template("2"))], 2),
        ] {
            var bench = try Bench(
                Rule(name: "first", steps: steps),
                Rule(name: "next", steps: [.set("session.b", .copy(.variable("b")))]),
                variables: ["b": nil])
            let (plan, trace) = bench.run("x")
            #expect(trace[0].outcome == .stopped(step: failing, .unset("a")))
            #expect(trace[0].steps.map(\.outcome)
                == steps.indices.map { $0 + 1 < failing ? .ran : $0 + 1 == failing ? .failed(.unset("a")) : .notRun })
            #expect(plan.presented == nil)
            // Steps before it keep their effect, and the next rule runs.
            #expect(bench.state.variables["b"] == (failing == 2 ? "1" : nil))
            #expect(trace[1].outcome == (failing == 2 ? .ran : .stopped(step: 1, .unset("b"))))
            #expect(plan.notices.first == Notice(
                text: StyledText("Rule \"first\", step \(failing): \"a\" isn't set. The rule was stopped."),
                key: ["stopped", "first", "a"], scope: .connection))
        }
    }

    @Test("V4, V9: a variable is a copy that keeps its styles")
    func copies() throws {
        var bench = try Bench(
            Rule(name: "a", steps: [
                .set("a", .copy(.line)),
                .set("b", .copy(.variable("a"))),
                .set("a", .highlighting(.variable("a"), regex("B"), capture: nil, ink(2))),
                .show(.highlighting(.line, regex("B"), capture: nil, ink(3))),
                .set("session.a", .copy(.variable("a"))),
                .set("session.b", .copy(.variable("b"))),
            ]),
            variables: ["a": nil, "b": nil])
        let text = StyledText("A", style: color(1)) + "B"
        _ = bench.run(text)
        #expect(bench.state.variables["b"] == text)
        #expect(bench.state.variables["a"] == StyledText("A", style: color(1)) + StyledText("B", style: color(2)))
    }

    @Test("V4: a template keeps the styles of its captures")
    func templateStyles() throws {
        var bench = try Bench(
            Rule(name: "a", conditions: [.matches(.line, whole("{who} says {what}"))],
                steps: [.show(.template("{who}: {what}"))]))
        #expect(bench.run(StyledText("Bob", style: color(1)) + " says hi").plan.presented
            == StyledText("Bob", style: color(1)) + ": hi")
    }

    @Test("A capture that took part in no text is empty, and doesn't stop the rule")
    func optionalCapture() throws {
        var bench = try Bench(
            Rule(name: "a", conditions: [.matches(.line, regex("^(?<title>Sir )?(?<who>\\w+)$"))],
                steps: [.show(.template("[{title}{who}]"))]))
        #expect(bench.run("Bob").plan.presented == "[Bob]")
        #expect(bench.run("Sir Bob").plan.presented == "[Sir Bob]")
    }

    @Test("V10, V11: a function that fails stops the rule, and names itself")
    func failingFunction() throws {
        var bench = try Bench(
            Rule(name: "a", steps: [
                .set("b", .replacing(.line, part("{word}"), with: "***")),
                .show(.copy(.variable("b"))),
                .set("c", .function("tidy", .variable("b"))),
                .show(.copy(.variable("c"))),
            ]),
            functions: ["tidy": { _ in throw Broken() }])
        let (plan, trace) = bench.run("two words")
        #expect(trace[0].outcome == .stopped(step: 3, .functionFailed("tidy", "Broken()")))
        #expect(trace[0].steps.map(\.outcome) == [.ran, .ran, .failed(.functionFailed("tidy", "Broken()")), .notRun])
        #expect(plan.presented == "*** ***")
        #expect(plan.notices == [Notice(
            text: "Rule \"a\", step 3: the function \"tidy\" failed: Broken(). The rule was stopped.",
            key: ["stopped", "a", "tidy()"], scope: .connection)])
    }
}

@Suite struct ReplacementTests {
    private func replace(_ text: StyledText, _ pattern: Pattern, _ replacement: TextTemplate) throws -> StyledText? {
        var bench = try Bench(
            Rule(name: "a", steps: [.set("session.a", .replacing(.line, pattern, with: replacement))]),
            variables: ["a": nil])
        _ = bench.run(text)
        return bench.state.variables["a"]
    }

    @Test("V7: every match is replaced, in one pass")
    func everyMatch() throws {
        #expect(try replace("xyz", regex("a"), "b") == "xyz")
        #expect(try replace("xaz", regex("a"), "b") == "xbz")
        #expect(try replace("aXaa", regex("a"), "aa") == "aaXaaaa")
        #expect(try replace("aaa", regex("aa"), "b") == "ba")
        #expect(try replace("a", regex("a"), "") == "")
        #expect(try replace("", regex("a"), "b") == "")
    }

    @Test("V7: empty matches are skipped")
    func emptyMatches() throws {
        #expect(try replace("baac", regex("a*"), "-") == "b-c")
        #expect(try replace("bc", regex("x*"), "-") == "bc")
    }

    @Test("V8: captures belong to each match")
    func captures() throws {
        #expect(try replace("<Bob> hits <Ann>", part("<{name}>"), "{name}") == "Bob hits Ann")
        #expect(try replace("a=1 b=2", regex(#"(?<k>\w)=(?<v>\w)"#), "{v}={k}") == "1=a 2=b")
        #expect(try replace("two words", part("{word}"), "({word})") == "(two) (words)")
    }

    @Test("V8: fixed text takes the style at the start of the match, and other text keeps its own")
    func styles() throws {
        let text = "x" + StyledText("a", style: color(1)) + StyledText("bc", style: color(2)) + "y"
        #expect(try replace(text, regex("a(?<b>b)"), "[{b}]")
            == "x" + StyledText("[", style: color(1)) + StyledText("b", style: color(2))
            + StyledText("]", style: color(1)) + StyledText("c", style: color(2)) + "y")
    }

    @Test("V8: a replacement can also use the rule's own captures and variables")
    func outerNames() throws {
        var bench = try Bench(
            Rule(name: "a", conditions: [.matches(.line, whole("{who}: {what}"))], steps: [
                .set("v", .template("!")),
                .show(.replacing(.line, part("x{what}"), with: "{who}{what}{v}")),
            ]))
        let (plan, trace) = bench.run("Bob: x1 x2")
        #expect(plan.presented == "Bob: Bob1! Bob2!")
        #expect(trace[0].steps[1].read.map(\.name) == ["line", "who", "v"])
    }

    @Test("V7: a match can't split a character")
    func characters() throws {
        #expect(try replace("👩‍🚀 👩 e\u{301}e", regex("👩|e"), "x") == "👩‍🚀 x e\u{301}x")
        #expect(try replace("🚀a🚀", regex("a"), "é") == "🚀é🚀")
    }
}

@Suite struct ChainTests {
    private static let steps: [Step] = [
        .set("a", .replacing(.line, regex("damn"), with: "***")),
        .set("b", .replacing(.variable("a"), part("<{name}>"), with: "{name}")),
        .set("c", .function("shout", .variable("b"))),
        .show(.highlighting(.variable("c"), regex("BOB"), capture: nil, ink(1))),
    ]

    @Test("R6, V10: each step reads the variable before it, and the trace shows the text")
    func chain() throws {
        var bench = try Bench(
            Rule(name: "a", steps: Self.steps),
            functions: ["shout": { StyledText($0.string.uppercased()) }])
        let (plan, trace) = bench.run("damn <Bob>")
        #expect(trace[0].steps.map { $0.read.map(\.text) } == [["damn <Bob>"], ["*** <Bob>"], ["*** Bob"], ["*** BOB"]])
        #expect(trace[0].steps.map { $0.read.map(\.name) } == [["line"], ["a"], ["b"], ["c"]])
        #expect(trace[0].steps.map(\.produced) == [
            "*** <Bob>", "*** Bob", "*** BOB", "*** " + StyledText("BOB", style: color(1)),
        ])
        #expect(plan.presented == "*** " + StyledText("BOB", style: color(1)))
        #expect(plan.notices.isEmpty)
    }

    @Test("V3: two rules each change a word by passing a variable")
    func acrossRules() throws {
        var bench = try Bench(
            Rule(name: "first", steps: [.set("text", .replacing(.line, regex("cat"), with: "dog"))]),
            Rule(name: "second", steps: [.show(.replacing(.variable("text"), regex("red"), with: "blue"))]))
        #expect(bench.run("a red cat").plan.presented == "a blue dog")
    }
}
