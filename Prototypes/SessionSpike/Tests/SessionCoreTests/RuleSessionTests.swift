import Foundation
import RuleEngine
import SessionCore
import SessionJournal
import SessionTypes
import Testing

@Suite struct RuleSessionTests {
    private let chat = SpawnConfiguration(path: "Chat", patterns: [try! Pattern(regularExpression: "chats")])
    private let bob = SpawnConfiguration(path: "Bob", patterns: [try! Pattern(regularExpression: "Bob")])

    @Test("Awkward case 1: a line hidden in one spawn and shown in another")
    func hiddenInOneSpawn() throws {
        var session = try makeSession(
            [Rule(name: "a", steps: [.setOptions(.spawn("Chat"), OptionsChange(show: false))])], spawns: [chat, bob])
        session.receive("Bob chats: hi\n")
        #expect(session.spawn("Chat")?.plainText == "")
        #expect(session.spawn("Bob")?.plainText == "Bob chats: hi")
        #expect(session.worldLog.plainText == "Bob chats: hi")
    }

    @Test("A spawn is opened by the first line that shows in it")
    func openingSpawns() throws {
        var session = try makeSession([
            Rule(
                name: "a", conditions: [.matches(.line, Pattern(template: "hidden"))],
                steps: [.addDestination("New"), .setOptions(.spawn("New"), OptionsChange(show: false))]),
            Rule(name: "b", conditions: [.matches(.line, Pattern(template: "shown"))], steps: [.addDestination("New")]),
        ])
        session.receive("hidden\n")
        #expect(session.spawn("New") == nil)
        session.receive("shown\n")
        #expect(session.spawn("New")?.plainText == "shown")
    }

    @Test("Awkward case 2: a line rewritten by one rule and read by a later one")
    func rewrittenThenRead() throws {
        var session = try makeSession([
            Rule(
                name: "Clean up pages", conditions: [.matches(.line, Pattern(template: "[{time}] {who} pages: {message}"))],
                steps: [
                    .set("cleaned", .template("{who}: {message}")), .show(.copy(.variable("cleaned"))),
                    .addDestination("Pages"),
                ]),
            Rule(
                name: "Urgent pages", conditions: [.matches(.variable("cleaned"), Pattern(template: "{who}: URGENT {rest}"))],
                steps: [.addDestination("Urgent")]),
        ])
        session.receive("[9:14] Bob pages: URGENT fire\nURGENT x\n[9:15] Ann pages: hi\n")
        #expect(session.spawn("Pages")?.plainText == "Bob: URGENT fire\nAnn: hi")
        #expect(session.spawn("Urgent")?.plainText == "Bob: URGENT fire")
        #expect(session.spawn("Main")?.plainText == "Bob: URGENT fire\nURGENT x\nAnn: hi")
    }

    @Test("V11: a stopped rule is reported once per connection, after its line")
    func stoppedRule() throws {
        var session = try makeSession([
            Rule(name: "a", steps: [.show(.copy(.variable("x")))]), Rule(name: "b", steps: [.addDestination("Other")]),
        ])
        session.receive("1\n2\n")
        session.disconnect(at: start)
        session.connect(at: start)
        session.receive("3\n")
        let message = "status: Rule \"a\", step 1: \"x\" isn't set. The rule was stopped."
        #expect(session.journal.summaries == ["received: 1", message, "received: 2", "received: 3", message])
        #expect(session.journal.entries[1].causedBy == session.journal.entries[0].id)
        #expect(session.spawn("Other")?.plainText == "1\n2\n3")
        // The trace shows it every time.
        let traces = session.traces.filter { if case .line = $0.source { true } else { false } }
        #expect(traces.map { $0.trace[0].outcome } == Array(repeating: .stopped(step: 1, .unset("x")), count: 3))
        #expect(traces.map(\.source) == [1, 3, 4].map { .line(LineID(rawValue: $0)) })
    }

    @Test("D6: a discarded change is reported once per session")
    func overwrittenOutput() throws {
        var session = try makeSession([
            Rule(name: "a", steps: [.show(.template("1"))]), Rule(name: "b", steps: [.show(.template("2"))]),
        ])
        session.receive("x\ny\n")
        session.disconnect(at: start)
        session.connect(at: start)
        session.receive("z\n")
        #expect(session.journal.entries.map(\.kind) == [.received, .status, .received, .received])
        #expect(session.spawn("Main")?.plainText.hasPrefix("2\nRule \"b\" replaced") == true)
    }

    @Test("The engine sees the conditions the session is given")
    func conditions() throws {
        var session = try makeSession([
            Rule(name: "a", onlyIf: [.focused("Chat"), .connected(true)], limit: 10, steps: [.show(.template("ran"))]),
        ])
        session.receive("1\n", at: 0)
        session.conditions.focusedSpawn = "Chat"
        session.receive("2\n", at: 1)
        session.receive("3\n", at: 2)
        session.receive("4", at: 11)
        session.receive("\n5", at: 12)
        session.disconnect(at: at(100))
        #expect(session.spawn("Main")?.plainText == "1\nran\n3\nran\n5")
    }
}
