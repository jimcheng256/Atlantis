import Foundation
import RuleEngine
import SessionCore
import SessionJournal
import SessionTypes
import Testing


@Suite struct OneLineTests {
    private func makeSession() throws -> Session<RuleListEngine> {
        let pages = try Pattern(template: "{who} pages: {message}")
        let rule = Rule(
            name: "Pages", conditions: [.matches(.line, pages)],
            steps: [.show(.highlighting(.line, pages, capture: "who", Highlight(foreground: .indexed(1))))])
        return try Session(
            configuration: SessionConfiguration(
                mainSpawn: "Main", spawns: [
                    SpawnConfiguration(path: "Pages", patterns: [pages]),
                    SpawnConfiguration(path: "Bob", patterns: [try Pattern(regularExpression: "Bob")]),
                ]),
            engine: RuleListEngine(rules: [rule]))
    }

    @Test("D1, J3, S1: bytes reach the spawns, the log and the journal")
    func bytesToSpawns() throws {
        var session = try makeSession()
        session.receive([.bytes(Data("Bob pages: hi\r\nIt rains.\r\nAnn pages: Bob\n".utf8))], at: start)

        #expect(session.spawn("Main")?.plainText == "It rains.")
        #expect(session.spawn("Pages")?.plainText == "Bob pages: hi\nAnn pages: Bob")
        #expect(session.spawn("Bob")?.plainText == "Bob pages: hi\nAnn pages: Bob")
        #expect(session.worldLog.plainText == "Bob pages: hi\nIt rains.\nAnn pages: Bob")

        let entry = try #require(session.journal.entry(LineID(rawValue: 1)))
        #expect(entry.text == "Bob pages: hi")
        #expect(entry.presented?.segments.first == .init("Bob", TextStyle(foreground: .indexed(1))))
        #expect(entry.deliveries.map(\.spawn) == ["Pages", "Bob"])
        #expect(entry.ending == .newline && entry.arrival == start && entry.causedBy == nil)
        #expect(session.spawn("Pages")?.lines.first?.text == entry.presented)
        #expect(session.worldLog.lines.first?.text == entry.text)
    }

    /// Hides everything, whatever the destinations.
    private struct HidingEngine: SessionEventEngine {
        func process(
            _ line: ReceivedLine, destinations: [SpawnPath], context: Conditions, state: inout [LineID]
        ) -> (plan: LinePlan, trace: Void) {
            state.append(line.id)
            return (LinePlan(deliveries: destinations.map { Delivery(spawn: $0, options: .init(show: false)) }), ())
        }
        func handle(
            _ event: SessionEvent, context: Conditions, state: inout [LineID]
        ) -> (plan: EventPlan, trace: Void) { (EventPlan(), ()) }
    }

    @Test("J4: a line hidden everywhere is recorded under the ID the engine saw")
    func hiddenLine() {
        var session = Session(
            configuration: SessionConfiguration(mainSpawn: "Main"), engine: HidingEngine(), state: [])
        session.receive([.bytes(Data("a\nb\n".utf8))], at: start)
        #expect(session.spawn("Main")?.plainText == "")
        #expect(session.journal.entries.map(\.text) == ["a", "b"])
        #expect(session.engineState == session.journal.entries.map(\.id))
        #expect(session.worldLog.plainText == "a\nb")
    }
}
