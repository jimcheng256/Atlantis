import Foundation
import SessionScenarios
import Testing

private let folder = URL(filePath: #filePath).deletingLastPathComponent()
    .appending(path: "../../Scenarios").standardizedFileURL

private let scenarioNames: [String] = try! FileManager.default
    .contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".json") }.sorted()

private func load(_ name: String) throws -> Data {
    try Data(contentsOf: folder.appending(path: name))
}

@Suite struct ScenarioFileTests {
    @Test func everyFileIsFound() {
        #expect(scenarioNames == [
            "hidden-in-one-spawn.json", "local-commands.json", "pages.json", "prompts.json", "write-to-spawn.json",
        ])
    }

    @Test("Each scenario file gives what it expects", arguments: scenarioNames)
    func scenario(name: String) throws {
        let result = try Scenario(json: load(name)).run()
        #expect(result.differences == [])
    }

    /// Changes, removes and repeats each expected value in turn.
    @Test("A wrong expected value is noticed", arguments: scenarioNames)
    func changedExpectation(name: String) throws {
        let scenario = try Scenario(json: load(name))
        var changed = 0
        func check(_ path: WritableKeyPath<ScenarioOutput, [String]>) throws {
            for index in scenario.expected[keyPath: path].indices {
                for replacement in [["wrong"], []] {
                    var copy = scenario
                    copy.expected[keyPath: path].replaceSubrange(index...index, with: replacement)
                    #expect(try copy.run().differences != [])
                    changed += 1
                }
            }
        }
        for spawn in scenario.expected.spawns.keys { try check(\.spawns[spawn]!) }
        for log in scenario.expected.logs.keys { try check(\.logs[log]!) }
        try check(\.sent)
        try check(\.notifications)
        #expect(changed > 10)
        var missing = scenario
        missing.expected.spawns.removeAll()
        #expect(try missing.run().differences.count == scenario.expected.spawns.count)
    }

    @Test("The trace shows what each step read and produced")
    func trace() throws {
        let result = try Scenario(json: load("pages.json")).run()
        let text = result.traceText
        #expect(text.hasPrefix(#"""
            1. line: "[9:14] Bob pages: URGENT the ship is leaving"
              Clean up pages: ran
                1. set cleaned
                   who: "Bob"
                   message: "URGENT the ship is leaving"
                   -> "Bob: URGENT the ship is leaving"
                2. show
                   cleaned: "Bob: URGENT the ship is leaving"
                   -> "Bob: URGENT the ship is leaving"
              Urgent pages: ran
                1. notify
                   who: "Bob"
                   -> "Bob needs you"
            2. line: "[9:14] Ann pages: hi"
            """#))
        #expect(text.contains(#"""
            4. line: "It rains."
              Clean up pages: no match in line
              Urgent pages: cleaned isn't set

            """#))
        #expect(text.contains("  Urgent pages: cooling down for 55 more seconds\n"))
    }
}

@Suite struct ScenarioFormatTests {
    private func run(_ body: String) throws -> ScenarioResult {
        try Scenario(json: Data("{\(body)}".utf8)).run()
    }
    private func message(_ body: String) -> String? {
        do {
            _ = try run(body)
            return nil
        } catch {
            return "\(error)"
        }
    }

    @Test("A stopped rule's trace says which steps didn't run")
    func stoppedTrace() throws {
        let result = try run(#"""
            "rules": [{"name": "a", "then": [{"set": "b", "to": "1"}, {"show": "{c}"}, {"gag": true}]}],
            "inputs": [{"read": ["x\n"]}]
            """#)
        #expect(result.traceText == #"""
            1. line: "x"
              a: stopped at step 2
                1. set b
                   -> "1"
                2. show
                   failed: c isn't set
                3. options for every destination
                   not run

            """#)
    }

    @Test("Every kind of step, condition and input can be written")
    func everything() throws {
        let result = try run(#"""
            "mainSpawn": "Out", "localEcho": false, "showsUnfinishedText": true,
            "variables": {"v": null, "w": "w"},
            "promptCheck": {"pattern": "{x}>"},
            "logs": {"L": {"spawn": "Out", "text": "presented", "write": {"typedSends": "off", "received": true}}},
            "rules": [
              {"name": "off", "enabled": false, "then": [{"gag": true}]},
              {"name": "timer", "when": {"timer": "t"}, "then": [{"send": "tick"}]},
              {"name": "up", "when": "connected", "then": [{"send": "hello"}]},
              {"name": "down", "when": "disconnected", "then": [{"notify": "bye"}]},
              {"name": "all", "when": ["line", "prompt", "partial"],
               "if": [{"notSet": "session.v"}, {"isSet": "session.w"},
                      {"matches": {"template": "A", "part": true, "ignoreCase": true}}],
               "onlyIf": [{"focused": "X"}, {"notFocused": "Y"}, {"appIsActive": false}, {"idleAtLeast": 5}, {"connected": true}],
               "then": [
                 {"set": "a", "to": {"replace": {"regex": "a"}, "with": "b"}},
                 {"set": "b", "to": {"call": "uppercase", "of": "a"}},
                 {"show": {"copy": "b"}},
                 {"addDestination": "New"}, {"removeDestination": "New"}
               ]}
            ],
            "inputs": [
              {"read": ["a\n"]},
              {"conditions": {"focusedSpawn": "X", "appIsActive": false, "idleTime": 5}},
              {"read": ["a\nA>"]}, {"timer": "t"}, {"status": "s"}, {"disconnect": true}, {"connect": true}, {"type": "q"}, {"read": ["un"]}
            ],
            "expect": {
              "spawns": {"Out": ["a", "B", "A>", "s", "un"]}, "logs": {"L": ["a", "B", "A>"]},
              "sent": ["tick", "hello", "q"], "notifications": ["bye"]
            }
            """#)
        #expect(result.differences == [])
    }

    @Test("Mistakes are errors that say where they are", arguments: [
        (#""rulez": []"#, "rulez: unknown key"),
        (#""rules": [{"name": "a", "then": [{"shwo": "x"}]}]"#, "rules[0].then[0]: expected one of"),
        (#""rules": [{"name": "a", "then": [{"show": "x", "to": "y"}]}]"#, "rules[0].then[0].to: unknown key"),
        (#""rules": [{"then": []}]"#, "rules[0].name: missing"),
        (#""rules": [{"name": "a", "if": [{"matches": {"regex": "("}}]}]"#, "rules[0].if[0].matches: "),
        (#""rules": [{"name": "a", "when": ["lines"]}]"#, "rules[0].when[0]: \"lines\" isn't one of"),
        (#""rules": [{"name": "a", "then": [{"set": "line", "to": "x"}]}]"#, "rules[0].then[0].set: \"line\" always means"),
        (#""rules": [{"name": "a", "then": [{"set": "session.x", "to": "x"}]}]"#, "session.x"),
        (#""inputs": [{"read": [{"bytes": "ZZ"}]}]"#, "inputs[0].read[0].bytes: "),
        (#""inputs": [{"at": 5, "status": "a"}, {"at": 4, "status": "b"}]"#, "inputs[1].at: "),
        (#""promptCheck": {"function": "nope"}"#, "promptCheck.function: "),
        (#""inputs": {}"#, "inputs: expected a list"),
        (#""inputs": ["#, "NSCocoaErrorDomain"),
    ])
    func mistakes(body: String, expected: String) throws {
        let found = try #require(message(body))
        #expect(found.contains(expected))
    }

    @Test("Output that isn't expected is a difference")
    func unexpectedOutput() throws {
        let result = try run(#""inputs": [{"read": ["x\n"]}], "expect": {"spawns": {"Main": ["x"]}}"#)
        #expect(result.differences == [#"log World: expected [], got ["x"]"#])
    }
}
