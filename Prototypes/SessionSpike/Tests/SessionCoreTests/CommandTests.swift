import Foundation
import RuleEngine
import SessionCore
import SessionJournal
import SessionTypes
import Testing

@Suite struct CommandTests {
    private func rule(_ name: String = "a", when pattern: String, _ steps: Step...) throws -> Rule {
        Rule(name: name, conditions: [.matches(.line, try Pattern(regularExpression: pattern))], steps: steps)
    }

    @Test("S2 to S4: commands are recorded in order, before the next line")
    func order() throws {
        var session = try makeSession([
            rule(when: "hit", .write(.template("ow"), to: "Fight"), .send(.template("flee")), .notify(.template("Hit!"))),
        ])
        session.receive("You are hit.\nYou flee.\n", at: 3)
        #expect(session.journal.summaries == [
            "received: You are hit.", "written: ow", "automaticSend: flee", "received: You flee.",
        ])
        let entries = session.journal.entries
        #expect(entries[1].causedBy == entries[0].id && entries[2].causedBy == entries[0].id)
        #expect(entries.allSatisfy { $0.arrival == at(3) })
        #expect(session.sentToServer == ["flee"] && session.notifications == ["Hit!"])
        #expect(session.spawn("Fight")?.plainText == "ow")
        #expect(session.spawn("Main")?.plainText == "You are hit.\nYou flee.")
    }

    @Test("S3, awkward case 3: rules and patterns don't apply to text a rule writes")
    func writtenTextRunsNoRules() throws {
        let chat = SpawnConfiguration(path: "Chat", patterns: [try Pattern(regularExpression: "hi")])
        var session = try makeSession([rule(when: "hi", .write(.template("hi again"), to: "Other"))], spawns: [chat])
        session.receive("hi\n")
        #expect(session.journal.summaries == ["received: hi", "written: hi again"])
        #expect(session.spawn("Other")?.plainText == "hi again")
        #expect(session.spawn("Chat")?.plainText == "hi")
    }

    @Test("V6: a semicolon or newline in a value doesn't make a second command or line")
    func valuesStayData() throws {
        var session = try makeSession([
            rule(when: "x", .send(.copy(.variable("session.v"))), .write(.copy(.variable("session.v")), to: "Main"),
                .show(.copy(.variable("session.v")))),
        ], variables: ["v": "a;b\r\nquit"])
        session.receive("x\n")
        #expect(session.sentToServer == ["a;b quit"])
        #expect(session.journal.summaries == ["received: x", "automaticSend: a;b quit", "written: a;b quit"])
        #expect(session.spawn("Main")?.plainText == "a;b quit\na;b quit")
    }

    @Test("A timer's commands have no cause, and don't close unfinished text")
    func timer() throws {
        var session = try makeSession([
            Rule(name: "a", when: .event(.timer("t")), steps: [.send(.template("look")), .write(.template("tick"), to: "Main")]),
        ])
        session.receive("Na")
        session.raise(.timer("t"), at: at(9))
        #expect(session.journal.summaries == ["automaticSend: look", "written: tick"])
        #expect(session.journal.entries.allSatisfy { $0.causedBy == nil })
        #expect(session.spawn("Main")?.plainText == "tick\nNa")
    }

    @Test("Nothing is sent or recorded as sent while disconnected")
    func disconnected() throws {
        var session = try makeSession([
            Rule(name: "a", when: .text([.partial]), steps: [.send(.template("x"))]),
        ])
        session.receive("Na")
        session.disconnect(at: start)
        session.submit("look", at: start)
        session.sendAutomatically("keepalive", at: start)
        #expect(session.sentToServer == [])
        let message = "status: Not connected, so nothing was sent."
        #expect(session.journal.summaries == ["received: Na", message, "typedInput: look", message, message])
        #expect(session.journal.entries.map(\.causedBy?.rawValue) == [nil, 1, nil, 3, nil])
        session.connect(at: start)
        session.submit("look", at: start)
        #expect(session.sentToServer == ["look"])
    }

    /// The partial line's rules finish before the reply is sent (P2, S2).
    @Test("A rule on a partial line can send before the reply that closed it")
    func replyAfterRule() throws {
        var session = try makeSession([
            Rule(
                name: "Log in", when: .text([.partial]), conditions: [.matches(.line, Pattern(template: "Name: "))],
                steps: [.send(.template("Bob"))]),
        ])
        session.receive("Name: ")
        session.submit("Ann", at: start)
        #expect(session.sentToServer == ["Bob", "Ann"])
        #expect(session.journal.entries.map(\.kind) == [.received, .automaticSend, .typedInput, .typedSend])
    }

    @Test("K6: rules run on nothing local")
    func localEntriesRunNoRules() throws {
        var session = try makeSession([
            rule(when: ".", .set("session.seen", .copy(.line)), .write(.template("wrote"), to: "Main")),
        ], variables: ["seen": nil])
        session.postStatus("status", at: start)
        session.submit("typed", at: start)
        session.submit("/logs", at: start)
        session.sendAutomatically("sent", at: start)
        #expect(session.engineState.variables["seen"] == nil)
        #expect(!session.journal.entries.contains { $0.kind == .written })
        #expect(session.traces.isEmpty)
        session.receive("line\n")
        #expect(session.engineState.variables["seen"] == "line")
        #expect(session.traces.count == 1)
    }

    @Test("K1, K2, awkward case 6: local commands are recorded and cause what they print", arguments: [
        ("/logs", ["No logs are open.", "Use /log to open one."]), ("/quiet", []), ("/bad x", ["The command /bad x failed."]),
    ])
    func localCommands(text: String, output: [String]) throws {
        var session = try makeSession()
        session.submit(text, at: at(4))
        let entries = session.journal.entries
        #expect(session.journal.summaries == ["localCommand: \(text)"] + output.map { "status: \($0)" })
        #expect(entries.dropFirst().allSatisfy { $0.causedBy == entries[0].id })
        #expect(session.spawn("Main")?.plainText == output.joined(separator: "\n"))
        #expect(session.worldLog.lines.isEmpty && session.sentToServer.isEmpty)
    }
}
