import Foundation
import JournalBlocks
import RuleEngine
import SessionCore
import SessionJournal
import SessionTypes
import Testing

private func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }

@Suite struct BlockTests {
    private let who = BlockRule(
        kind: "who", first: try! Pattern(regularExpression: "^Player +On For +Idle$"),
        member: try! Pattern(regularExpression: #"^\w+ +(\d+d )?[\d:]+ +\d+[smh]$"#),
        last: try! Pattern(regularExpression: #"^\d+ players? (is|are) connected\.$"#), limit: 20)
    private let room = BlockRule(
        kind: "room", first: try! Pattern(regularExpression: "^== .* ==$"), member: try! Pattern(regularExpression: "^  "),
        last: try! Pattern(regularExpression: "^Exits: "), limit: 20)

    private func ids(_ values: UInt64...) -> [LineID] { values.map(LineID.init(rawValue:)) }

    private func makeSession(_ rules: [Rule] = []) throws -> Session<RuleListEngine> {
        let chat = SpawnConfiguration(path: "Chat", patterns: [try Pattern(regularExpression: #"^\[Chat\]"#)])
        return Session(
            configuration: SessionConfiguration(mainSpawn: "Main", spawns: [chat]), engine: try RuleListEngine(rules: rules))
    }

    /// Feeds lines one at a time, and checks after each that blocks built from
    /// scratch are the same.
    private func build(_ lines: [String], _ session: inout Session<RuleListEngine>) -> [Block] {
        var reader = BlockReader(rules: [who, room])
        for line in lines {
            switch line {
            case "/logs": session.submit(line, at: at(0))
            case "--": session.disconnect(at: at(0)); session.connect(at: at(0))
            default: session.receive([.bytes(Data((line + "\n").utf8))], at: at(0))
            }
            let before = session.journal.entries
            reader.update(from: session.journal)
            #expect(session.journal.entries == before)
            var rebuilt = BlockReader(rules: [who, room])
            rebuilt.update(from: session.journal)
            #expect(rebuilt.blocks == reader.blocks)
        }
        return reader.blocks
    }

    private func build(_ lines: String...) throws -> [Block] {
        var session = try makeSession()
        return build(lines, &session)
    }

    @Test("Awkward case 5: a list is grouped around unrelated lines")
    func interruptedList() throws {
        var session = try makeSession()
        let blocks = build([
            "It rains.", "Player   On For  Idle", "Bob      1d 02:11  3m", "Ann      00:10  0s", "[Chat] Zed: hi", "/logs",
            "Zed      00:01  9s", "3 players are connected.", "Zed      00:01  9s",
        ], &session)
        #expect(blocks == [Block(kind: "who", lines: ids(2, 3, 4, 9, 10), state: .complete)])
        #expect(session.spawn("Chat")?.plainText == "[Chat] Zed: hi")
    }

    @Test("Local entries that look like members are left out")
    func localLookalikes() throws {
        var session = try makeSession()
        session.receive([.bytes(Data("Player On For Idle\n".utf8))], at: at(0))
        session.postStatus("Ann 00:10 0s", at: at(0))
        session.submit("Ann 00:10 0s", at: at(0))
        session.receive([.bytes(Data("1 player is connected.\n".utf8))], at: at(0))
        var reader = BlockReader(rules: [who])
        reader.update(from: session.journal)
        #expect(reader.blocks == [Block(kind: "who", lines: ids(1, 5), state: .complete)])
    }

    @Test("Lines that a rule hid or rewrote are still grouped by what was received")
    func rulesDoNotMatter() throws {
        var session = try makeSession([Rule(name: "a", steps: [.gag, .show(.template("x"))])])
        let blocks = build(["Player On For Idle", "Ann 00:10 0s", "1 player is connected."], &session)
        #expect(blocks == [Block(kind: "who", lines: ids(1, 2, 3), state: .complete)])
    }

    @Test("A block without an end stays open, until something closes it")
    func openBlocks() throws {
        #expect(try build("Player On For Idle", "Ann 00:10 0s") == [
            Block(kind: "who", lines: ids(1, 2), state: .open),
        ])
        #expect(try build("Player On For Idle", "Ann 00:10 0s", "Player On For Idle", "1 player is connected.") == [
            Block(kind: "who", lines: ids(1, 2), state: .incomplete), Block(kind: "who", lines: ids(3, 4), state: .complete),
        ])
        let many = ["Player On For Idle"] + (1...20).map { "Unrelated \($0)" } + ["Ann 00:10 0s"]
        var session = try makeSession()
        #expect(build(many, &session) == [Block(kind: "who", lines: ids(1), state: .incomplete)])
    }

    @Test("A disconnection closes a block")
    func disconnection() throws {
        var session = try makeSession()
        session.receive([.bytes(Data("Player On For Idle\nAnn 00:10 0s\nBo".utf8))], at: at(0))
        session.disconnect(at: at(0))
        session.connect(at: at(0))
        session.receive([.bytes(Data("Zed 00:10 0s\n".utf8))], at: at(0))
        var reader = BlockReader(rules: [who])
        reader.update(from: session.journal)
        #expect(reader.blocks == [Block(kind: "who", lines: ids(1, 2), state: .incomplete)])
    }

    /// Nothing was unfinished, so no line ends as disconnected, and the journal
    /// has no other sign of it. An entry would need to say which connection it
    /// belongs to.
    @Test("Known gap: a disconnection between lines doesn't close a block")
    func disconnectionBetweenLines() throws {
        #expect(try build("Player On For Idle", "--", "Ann 00:10 0s", "1 player is connected.") == [
            Block(kind: "who", lines: ids(1, 2, 3), state: .complete),
        ])
    }

    @Test("Blocks of different kinds can overlap")
    func overlapping() throws {
        #expect(try build(
            "Player On For Idle", "== Cave ==", "Ann 00:10 0s", "  It is dark.", "1 player is connected.", "Exits: none"
        ) == [
            Block(kind: "who", lines: ids(1, 3, 5), state: .complete),
            Block(kind: "room", lines: ids(2, 4, 6), state: .complete),
        ])
    }
}
