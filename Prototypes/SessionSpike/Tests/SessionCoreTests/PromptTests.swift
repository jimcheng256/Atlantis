import Foundation
import LineIntake
import RuleEngine
import SessionCore
import SessionJournal
import SessionTypes
import Testing

/// A made-up game with a status prompt, a pager, and a menu whose prompt
/// looks like text that appears elsewhere.
struct GamePrompts: PromptChecking {
    func check(_ candidate: PromptCandidate) throws -> Pending {
        let text = candidate.text.string
        if text.hasPrefix("<") && text.hasSuffix("> ") && text.contains("hp") { return .closeAsPrompt }
        if text.hasPrefix("[More ") && text.hasSuffix("%]") { return .closeAsPrompt }
        if text == "> " {
            return candidate.recent.suffix(5).contains { $0.text.string == "== Menu ==" } ? .closeAsPrompt : .wait
        }
        return .wait
    }
}

private struct Failing: PromptChecking {
    struct Failure: Error {}
    func check(_ candidate: PromptCandidate) throws -> Pending { throw Failure() }
}

/// Checks a candidate with a closure, so a test can see what it was given.
private struct Checking: PromptChecking {
    let body: @Sendable (PromptCandidate) -> Pending
    func check(_ candidate: PromptCandidate) throws -> Pending { body(candidate) }
}

@Suite struct PromptSessionTests {
    @Test("P2: a reply is recorded after the text it answers, and never joined to it", arguments: [true, false])
    func reply(startsWithNewline: Bool) throws {
        var session = try makeSession()
        session.receive("Name: ", at: 1)
        session.submit("Bob", at: at(60))
        session.receive((startsWithNewline ? "\r\n" : "") + "Hello.\n", at: 61)
        #expect(session.journal.summaries == ["received: Name: ", "typedInput: Bob", "typedSend: Bob", "received: Hello."])
        let entries = session.journal.entries
        #expect(entries.map(\.ending) == [.inputSent, nil, nil, .newline])
        #expect(entries.map(\.arrival) == [at(1), at(60), at(60), at(61)])
        #expect(entries[2].causedBy == entries[1].id)
        #expect(session.sentToServer == ["Bob"])
    }

    @Test("P2, S5: nothing local closes unfinished text, and it's recorded first")
    func localActivity() throws {
        var session = try makeSession()
        session.receive("Na", at: 1)
        session.sendAutomatically("keepalive", at: at(2))
        session.postStatus("Log opened.", at: at(3))
        session.submit("/logs", at: at(4))
        #expect(session.spawn("Main")?.unfinished == "Na")
        session.receive("me\n", at: 5)
        #expect(session.journal.summaries == [
            "automaticSend: keepalive", "status: Log opened.", "localCommand: /logs",
            "status: No logs are open.", "status: Use /log to open one.", "received: Name",
        ])
        // IDs follow the order things finished, so the last has the first time.
        #expect(session.journal.entries.map(\.arrival) == [at(2), at(3), at(4), at(4), at(4), at(1)])
        #expect(session.sentToServer == ["keepalive"])
    }

    @Test("P1, P3: a mark in the same read is used before the check")
    func markInRead() throws {
        var session = try makeSession(promptCheck: Checking { _ in Issue.record("checked"); return .wait })
        session.receive([.bytes(Data("a\nhp> ".utf8)), .promptMark], at: start)
        #expect(session.journal.entries.map(\.ending) == [.newline, .prompt])
    }

    @Test("P3: the check gets the text, recent lines and whether a mark was seen")
    func candidate() throws {
        var session = try makeSession(promptCheck: Checking { candidate in
            #expect(candidate.text == "> ")
            #expect(candidate.recent.map(\.text.string) == (6...25).map(String.init))
            #expect(candidate.sawPromptMark)
            return .closeAsPrompt
        })
        session.receive([.promptMark], at: start)
        for n in 1...25 { session.receive("\(n)\n") }
        session.receive("> ")
        #expect(session.journal.entries.last?.ending == .prompt)
        #expect(session.journal.entries.count == 26)
    }

    @Test("L3: held bytes alone aren't checked", arguments: [Data([0xE2]), Data("\u{1b}[3".utf8)])
    func heldBytesAreNotChecked(_ bytes: Data) throws {
        var session = try makeSession(promptCheck: Checking { _ in Issue.record("checked"); return .wait })
        session.receive([.bytes(bytes)], at: start)
        #expect(session.spawn("Main")?.unfinished == nil)
    }

    /// The same session with each check. Only what closes as a prompt differs.
    @Test("P3, P4: no check, a pattern and a function")
    func comparison() throws {
        func endings(_ check: (any PromptChecking)?) throws -> [String] {
            var session = try makeSession(promptCheck: check)
            session.receive("<50hp 9mv> ")
            session.submit("kill rat", at: start)
            session.receive("You hit.\n<48hp 9mv rat:bad> ")
            session.submit("look", at: start)
            session.receive("A cave.\n> ")
            session.receive("not a prompt\n== Menu ==\n1. Quit\n> ")
            session.submit("1", at: start)
            session.receive("[More 50%]")
            session.submit("", at: start)
            return session.journal.entries.compactMap { entry in
                guard let ending = entry.ending, ending != .newline else { return nil }
                return "\(ending): \(entry.text.string)"
            }
        }
        #expect(try endings(nil) == [
            "inputSent: <50hp 9mv> ", "inputSent: <48hp 9mv rat:bad> ", "inputSent: > ", "inputSent: [More 50%]",
        ])
        #expect(try endings(PatternPromptCheck(try Pattern(template: "<{hp}hp {mv}mv>"))) == [
            "prompt: <50hp 9mv> ", "inputSent: <48hp 9mv rat:bad> ", "inputSent: > ", "inputSent: [More 50%]",
        ])
        #expect(try endings(GamePrompts()) == [
            "prompt: <50hp 9mv> ", "prompt: <48hp 9mv rat:bad> ", "prompt: > ", "prompt: [More 50%]",
        ])
    }

    /// The network split a line where it looked like a prompt. Half of it was
    /// closed, so rules see two pieces and the user sees two lines.
    @Test("P3: a check that accepts half a line splits it for good")
    func wronglyAccepted() throws {
        let whole = try Pattern(template: "{who} says {text}")
        let rule = Rule(
            name: "Says", conditions: [.matches(.line, whole)],
            steps: [.show(.highlighting(.line, whole, capture: nil, Highlight(foreground: .indexed(1))))])
        var session = try makeSession([rule], promptCheck: PatternPromptCheck(try Pattern(template: "{who} says")))
        session.receive("Bob says ")
        session.receive("hello\n")
        #expect(session.spawn("Main")?.plainText == "Bob says \nhello")
        #expect(session.journal.entries.map(\.ending) == [.prompt, .newline])
        #expect(session.journal.entries.allSatisfy { $0.presented == nil })
    }

    @Test("P5: a function is still used after a mark, and a new connection starts again")
    func afterMark() throws {
        func prompts(_ check: any PromptChecking) throws -> [String] {
            var session = try makeSession(promptCheck: check)
            session.receive([.bytes(Data("<1hp> ".utf8)), .promptMark], at: start)
            session.receive("<2hp> ")
            session.receive("\n")
            session.disconnect(at: start)
            session.connect(at: start)
            session.receive("<3hp> ")
            session.receive("\n")
            return session.journal.entries.filter { $0.ending == .prompt }.map(\.text.string)
        }
        #expect(try prompts(PatternPromptCheck(try Pattern(template: "<{hp}hp>"))) == ["<1hp> ", "<3hp> "])
        #expect(try prompts(GamePrompts()) == ["<1hp> ", "<2hp> ", "<3hp> "])
    }

    @Test("P3: recent lines are from this connection only")
    func recentLinesAfterReconnecting() throws {
        var session = try makeSession(promptCheck: GamePrompts())
        session.receive("== Menu ==\n")
        session.disconnect(at: start)
        session.connect(at: start)
        session.receive("> ")
        #expect(session.spawn("Main")?.unfinished == "> ")
    }

    @Test("P8: a check that fails waits, and is reported once per connection")
    func failingCheck() throws {
        var session = try makeSession(promptCheck: Failing())
        session.receive("a")
        session.receive("b")
        #expect(session.journal.entries.count == 1)
        #expect(session.spawn("Main")?.unfinished == "ab")
        session.disconnect(at: start)
        session.connect(at: start)
        session.receive("c")
        #expect(session.journal.entries.map(\.kind) == [.status, .received, .status])
    }

    @Test("L6: bytes dropped by a disconnection are reported")
    func droppedBytes() throws {
        var session = try makeSession()
        session.receive([.bytes(Data("ab".utf8) + [0xE2, 0x82])], at: start)
        session.disconnect(at: at(5))
        #expect(session.journal.summaries == [
            "received: ab", "status: The connection closed in the middle of a character or style. Bytes dropped: 2.",
        ])
        #expect(session.journal.entries.first?.ending == .disconnected)
        session.connect(at: at(6))
        session.disconnect(at: at(7))
        #expect(session.journal.entries.count == 2)
    }
}

@Suite struct UnfinishedTextTests {
    /// Hides every line.
    private struct Gag: SessionEventEngine {
        func process(
            _ line: ReceivedLine, destinations: [SpawnPath], context: Conditions, state: inout Bool
        ) -> (plan: LinePlan, trace: Void) {
            (LinePlan(deliveries: destinations.map { Delivery(spawn: $0, options: .init(show: false)) }), ())
        }
        func handle(
            _ event: SessionEvent, context: Conditions, state: inout Bool
        ) -> (plan: EventPlan, trace: Void) { (EventPlan(), ()) }
    }

    @Test("S6: unfinished text is last in the main spawn until the line is finished")
    func shownLast() throws {
        var session = try makeSession(spawns: [SpawnConfiguration(path: "Chat")])
        session.receive("a\nb")
        #expect(session.spawn("Main")?.plainText == "a\nb")
        session.postStatus("hello", at: start)
        #expect(session.spawn("Main")?.plainText == "a\nhello\nb")
        #expect(session.spawn("Chat")?.plainText == "")
        #expect(session.worldLog.plainText == "a")
        session.receive("c\n")
        #expect(session.spawn("Main")?.plainText == "a\nhello\nbc")
    }

    @Test("S6: a hidden line can flash, unless unfinished text is hidden", arguments: [true, false])
    func gaggedLine(shown: Bool) {
        var session = Session(
            configuration: SessionConfiguration(mainSpawn: "Main", showsUnfinishedText: shown),
            engine: Gag(), state: false)
        session.receive("sec")
        #expect(session.spawn("Main")?.plainText == (shown ? "sec" : ""))
        session.receive("ret\n")
        #expect(session.spawn("Main")?.plainText == "")
    }

    @Test("S6: hiding unfinished text changes nothing but the main spawn")
    func sameRecord() throws {
        func run(shown: Bool) throws -> Session<RuleListEngine> {
            var session = try makeSession(promptCheck: GamePrompts(), showsUnfinishedText: shown)
            for text in ["a\nb", "c\n<5hp> ", "Password: "] { session.receive(text) }
            #expect(session.spawn("Main")?.plainText == "a\nbc\n<5hp> " + (shown ? "\nPassword: " : ""))
            session.submit("x", at: start)
            return session
        }
        let shown = try run(shown: true), hidden = try run(shown: false)
        #expect(shown.journal.entries == hidden.journal.entries)
        #expect(shown.worldLog.lines == hidden.worldLog.lines)
        #expect(shown.spawn("Main")?.plainText == hidden.spawn("Main")?.plainText)
        #expect(hidden.spawn("Main")?.plainText.hasSuffix("\nPassword: \nx") == true)
    }
}
