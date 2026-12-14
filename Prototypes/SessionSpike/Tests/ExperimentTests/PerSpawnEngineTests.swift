import Foundation
import PerSpawnEngine
import SessionCore
import SessionJournal
import SessionTypes
import Testing

private let start = Date(timeIntervalSinceReferenceDate: 0)

@Suite struct PerSpawnEngineTests {
    private func makeSession(_ events: [PerSpawnEvent]) throws -> Session<PerSpawnEngine> {
        Session(
            configuration: SessionConfiguration(
                mainSpawn: "Main",
                spawns: ["A", "B"].map { SpawnConfiguration(path: $0, patterns: [try! Pattern(regularExpression: "pages")]) },
                logs: [
                    "World": Log(), "World as shown": Log(text: .presented), "A": Log(of: .spawn("A"), text: .presented),
                ]),
            engine: PerSpawnEngine(events: events), state: PerSpawnState())
    }

    @Test("Each spawn gets its own text, from one entry")
    func differentText() throws {
        let pages = try Pattern(regularExpression: " pages")
        var session = try makeSession([
            PerSpawnEvent(spawn: "A", matching: pages, .replace(with: ":")),
            PerSpawnEvent(spawn: "B", matching: pages, .color(Highlight(foreground: .indexed(1)))),
            // Reads what the first event left, as the current engine does.
            PerSpawnEvent(spawn: nil, matching: try Pattern(regularExpression: "Bob:"), .replace(with: "Robert:")),
        ])
        session.receive([.bytes(Data("Bob pages hi\nBob waves\n".utf8))], at: start)
        #expect(session.spawn("A")?.lines.map(\.text) == ["Robert: hi"])
        #expect(session.spawn("B")?.lines.map(\.text) == [
            "Bob" + StyledText(" pages", style: TextStyle(foreground: .indexed(1))) + " hi",
        ])
        #expect(session.spawn("Main")?.plainText == "Bob waves")
        #expect(session.log("A")?.plainText == "Robert: hi")
        #expect(session.journal.entries.map(\.text) == ["Bob pages hi", "Bob waves"])
    }

    /// There's no single presented line, so a world log can only write what
    /// was received.
    @Test("A world log set to presented text falls back to the received text")
    func worldLog() throws {
        var session = try makeSession([
            PerSpawnEvent(spawn: "A", matching: try Pattern(regularExpression: "Bob"), .replace(with: "X")),
        ])
        session.receive([.bytes(Data("Bob pages hi\n".utf8))], at: start)
        #expect(session.log("World as shown")?.plainText == "Bob pages hi")
        #expect(session.log("World")?.plainText == "Bob pages hi")
    }

    @Test("Other effects happen once for each spawn, as today")
    func repeatedEffects() throws {
        var session = try makeSession([
            PerSpawnEvent(spawn: nil, matching: try Pattern(regularExpression: "pages"), .send("ok")),
            PerSpawnEvent(spawn: "A", matching: try Pattern(regularExpression: "pages"), .hide),
        ])
        session.receive([.bytes(Data("Bob pages hi\n".utf8))], at: start)
        #expect(session.sentToServer == ["ok", "ok"])
        #expect(session.engineState.runs == 3)
        #expect(session.spawn("A")?.plainText == "" && session.spawn("B")?.plainText == "Bob pages hi")
        #expect(session.worldLog == "Bob pages hi")
    }
}

extension Session {
    fileprivate var worldLog: String? { log("World")?.plainText }
}
