import Foundation
import RuleEngine
import SessionTypes
import Testing

@Suite struct RuleListTests {
    @Test("R1, R6: every rule is in the trace, in order, with what happened")
    func trace() throws {
        var bench = try Bench(
            Rule(name: "off", isEnabled: false),
            Rule(name: "prompts", when: .text([.prompt])),
            Rule(name: "timer", when: .event(.timer("t"))),
            Rule(name: "other text", conditions: [.matches(.line, regex("zzz"))]),
            Rule(name: "unset", conditions: [.matches(.variable("a"), regex("x"))]),
            Rule(name: "needs a", conditions: [.isSet("a")]),
            Rule(name: "guarded", onlyIf: [.focused("Pages")]),
            Rule(name: "ran", steps: [.set("a", .template("x"))]),
            Rule(name: "needs no a", conditions: [.isNotSet("a")]))
        #expect(bench.run("hi").trace.map(\.outcome) == [
            .skipped(.disabled), .skipped(.otherTrigger), .skipped(.otherTrigger), .skipped(.noMatch(.line)),
            .skipped(.unset("a")), .skipped(.unset("a")), .skipped(.guardFailed(.focused("Pages"))), .ran,
            .skipped(.alreadySet("a")),
        ])
    }

    @Test("R2: a rule matches the received line, whatever earlier rules show")
    func matchesReceivedLine() throws {
        var bench = try Bench(
            Rule(name: "rewrite", steps: [.show(.template("changed"))]),
            Rule(name: "original", conditions: [.matches(.line, whole("hi"))]),
            Rule(name: "rewritten", conditions: [.matches(.line, whole("changed"))]))
        #expect(bench.run("hi").trace.map(\.outcome) == [.ran, .ran, .skipped(.noMatch(.line))])
    }

    @Test("R3: a capture is visible only in its own rule")
    func capturesStayInTheirRule() throws {
        var bench = try Bench(
            Rule(name: "first", conditions: [.matches(.line, whole("{who} waves"))], steps: [.set("x", .template("{who}"))]),
            Rule(name: "second", steps: [.show(.template("{who}"))]))
        let result = bench.run("Bob waves")
        #expect(result.trace[0].steps[0].produced == "Bob")
        #expect(result.trace[1].outcome == .stopped(step: 1, .unset("who")))
    }

    @Test("R4: the same inputs on copies of the state give the same results")
    func deterministic() throws {
        var bench = try Bench(
            Rule(name: "a", limit: 5, steps: [.set("session.n", .template("{session.n}x")), .show(.copy(.variable("session.n")))]),
            variables: ["n": "1"])
        _ = bench.run("one")
        bench.conditions.time = at(9)
        var first = bench, second = bench
        let left = first.run("two"), right = second.run("two")
        #expect(left.plan == right.plan && left.trace == right.trace && first.state == second.state)
        #expect(left.plan.presented == "1xx")
        #expect(bench.state != first.state)
    }

    @Test("R5: a cooldown starts when a rule runs, not when a guard stops it")
    func cooldown() throws {
        var bench = try Bench(Rule(name: "a", onlyIf: [.appIsActive(false)], limit: 60))
        func outcome(_ seconds: TimeInterval, active: Bool) -> RuleOutcome {
            bench.conditions.time = at(seconds)
            bench.conditions.isAppActive = active
            return bench.run("x").trace[0].outcome
        }
        #expect(outcome(0, active: true) == .skipped(.guardFailed(.appIsActive(false))))
        #expect(outcome(1, active: false) == .ran)
        #expect(outcome(60.5, active: false) == .skipped(.coolingDown(until: at(61))))
        #expect(outcome(61, active: false) == .ran)
        // A clock set back doesn't stop the rule for longer than its limit.
        #expect(outcome(-1000, active: false) == .ran)
    }

    @Test("Guards read the conditions they're given")
    func guards() throws {
        func holds(_ check: Guard, _ conditions: Conditions) throws -> Bool {
            var bench = try Bench(Rule(name: "a", onlyIf: [check]))
            bench.conditions = conditions
            return bench.run("x").trace[0].outcome == .ran
        }
        let away = Conditions(time: at(0), focusedSpawn: "Chat", isAppActive: false, idleTime: 300, isConnected: false)
        let here = Conditions(time: at(0), focusedSpawn: "Pages", idleTime: 299)
        for (check, isHere) in [
            (Guard.focused("Pages"), true), (.notFocused("Pages"), false), (.appIsActive(true), true),
            (.idleAtLeast(300), false), (.connected(true), true),
        ] {
            #expect(try holds(check, here) == isHere)
            #expect(try holds(check, away) != isHere)
        }
    }

    @Test("R7: a rule runs only for the kinds of text it asks for", arguments: [
        (Ending.newline, TextKind.line), (.prompt, .prompt), (.inputSent, .partial), (.disconnected, .partial),
    ])
    func textKinds(ending: Ending, kind: TextKind) throws {
        var bench = try Bench(
            Rule(name: "line"), Rule(name: "prompt", when: .text([.prompt])),
            Rule(name: "partial", when: .text([.partial])), Rule(name: "all", when: .text([.line, .prompt, .partial])))
        let ran = bench.run("hp>", ending).trace.filter { $0.outcome == .ran }.map(\.rule)
        #expect(ran == [kind.rawValue, "all"])
    }

    @Test("A timer runs its own rules, which can set variables")
    func timer() throws {
        var bench = try Bench(
            Rule(name: "tick", when: .event(.timer("minute")), steps: [.set("session.n", .template("{session.n}i"))]),
            Rule(name: "tock", when: .event(.timer("hour"))),
            Rule(name: "line"),
            variables: ["n": ""])
        #expect(bench.raise(.timer("minute")).trace.map(\.outcome) == [.ran, .skipped(.otherTrigger), .skipped(.otherTrigger)])
        #expect(bench.state.variables["n"] == "i")
    }

    @Test("S2: commands are returned in order, from rules for lines and for timers")
    func commands() throws {
        let steps: [Step] = [
            .send(.template("say {session.n}")), .write(.copy(.variable("session.n")), to: "Log"),
            .notify(.template("done")),
        ]
        let expected: [Command] = [.send("say 1"), .write("1", to: "Log"), .notify("done")]
        var bench = try Bench(
            Rule(name: "a", steps: steps), Rule(name: "b", when: .event(.timer("t")), steps: steps),
            variables: ["n": "1"])
        #expect(bench.run("x").plan.commands == expected)
        #expect(bench.raise(.timer("t")).plan.commands == expected)
    }

    @Test("V5: mistakes in the rule list are found before any line")
    func problems() {
        func problems(_ rules: Rule..., variables: [String: StyledText?] = [:]) -> [RuleProblem.Reason] {
            do {
                _ = try RuleListEngine(rules: rules, sessionVariables: variables)
                return []
            } catch {
                return error.problems.map(\.reason)
            }
        }
        #expect(problems(Rule(name: "a", steps: [.set("session.hq", .template("1"))]), variables: ["hp": nil])
            == [.undeclaredVariable("session.hq")])
        #expect(problems(Rule(name: "a", isEnabled: false, conditions: [.isSet("session.hq")]), variables: ["hp": nil])
            == [.undeclaredVariable("session.hq")])
        #expect(problems(Rule(name: "a", steps: [.show(.template("{session.hq}"))])) == [.undeclaredVariable("session.hq")])
        #expect(problems(Rule(name: "a", steps: [.set("session.hp", .template("1"))]), variables: ["hp": nil]) == [])
        #expect(problems(Rule(name: "a", steps: [.show(.function("tidy", .line))])) == [.unknownFunction("tidy")])
        // A capture hides a variable of the same name.
        #expect(problems(Rule(name: "a", steps: [
            .show(.replacing(.line, part("<{session.x}>"), with: "{session.x}")),
        ])) == [])
        #expect(problems(Rule(name: "a"), Rule(name: "a")) == [.duplicateName])
        #expect(problems(Rule(name: "a", conditions: [.matches(.line, whole("{x}")), .matches(.line, regex("(?<x>.)"))]))
            == [.duplicateCapture("x")])
        #expect(problems(Rule(name: "a", steps: [.show(.highlighting(.line, whole("{x}"), capture: "y", ink(1)))]))
            == [.unknownCapture("y")])
        #expect(problems(
            Rule(name: "a", when: .event(.connected), conditions: [.matches(.line, regex("x"))],
                steps: [.show(.template("x")), .set("a", .copy(.line)), .gag]))
            == [.needsLine, .needsLine, .needsLine, .needsLine])
    }
}
