import AppKit
import XCTest
@testable import Atlantis

/// Characterizes how split network reads reach triggers and spawn patterns.
///
/// MUD worlds deliver the text after the last newline of each read at once,
/// so each fragment of a split line is matched and routed separately. Other
/// codebases hold partial text until its newline. These tests record the
/// current behavior described in issue #62; they are not the intended design.
@MainActor
final class PartialLineMatchingTests: XCTestCase {
    private nonisolated static let phrase = "hello world"

    /// Records each line a world event sees and matches the test phrase.
    private final class RecordingCondition: BaseCondition {
        var lines: [String] = []

        override func isTrue(for state: AtlantisState!) -> Bool {
            guard state.extraData(forKey: "event.cause") as? String == "line",
                  let line = state.stringData()?.string else { return false }
            lines.append(line)
            return line.contains(PartialLineMatchingTests.phrase)
        }
    }

    /// Counts how often the world event's action runs.
    private final class RecordingAction: BaseAction {
        var fired = 0

        override func execute(for state: AtlantisState!) -> Bool {
            fired += 1
            return false
        }
    }

    @MainActor
    private struct Fixture {
        let world: RDAtlantisWorldInstance
        let condition: RecordingCondition
        let action: RecordingAction

        func receive(_ text: String) {
            receive(Data(text.utf8))
        }

        func receive(_ data: Data) {
            // handleData: is the private receive path used by the network stream.
            _ = world.perform(NSSelectorFromString("handleData:"), with: data as NSData)
        }

        var mainOutput: String {
            let output = world.mainSpawn().controller.outputView
            output.commit()
            return output.string
        }

        var capturedOutput: String? {
            guard let spawn = world.spawnEnumerator().allObjects
                .compactMap({ $0 as? RDAtlantisSpawn })
                .first(where: { $0.internalPath() == "Captured" }) else { return nil }
            spawn.controller.outputView.commit()
            return spawn.controller.outputView.string
        }
    }

    private func withWorld(codebase: AtlantisWorldType, grabPassword: String? = nil,
                           _ body: (Fixture) throws -> Void) throws {
        let preferences = RDAtlantisWorldPreferences()
        if let grabPassword {
            preferences.setPreference(grabPassword, forKey: "atlantis.grab.password", withCharacter: nil)
        }
        preferences.setPreference(Int(codebase.rawValue), forKey: "atlantis.world.codebase", withCharacter: nil)

        let pattern = try XCTUnwrap(RDStringPattern(string: Self.phrase, type: Int32(RDPatternContains)))
        let record = try XCTUnwrap(RDSpawnConfigRecord(
            path: "Captured", forPatterns: [pattern], withExceptions: nil, weight: 1, defaultsActive: true,
            activePatterns: nil, maxLines: 0, prefix: nil, statusBar: true))
        preferences.setPreference(["Captured": record], forKey: "atlantis.spawns", withCharacter: nil)

        let condition = RecordingCondition()
        let action = RecordingAction()
        let event = WorldEvent()
        event.eventSetEnabled(true)
        event.eventAddCondition(condition)
        event.eventAddAction(action)
        let events = EventCollection()
        events.addEvent(event)
        preferences.setPreference(events, forKey: "atlantis.events", withCharacter: nil)

        let basePath = "Partial Line Tests \(UUID())"
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: basePath))
        defer {
            world.closeAndRemove()
            for path in [basePath, "\(basePath):Captured"] {
                UserDefaults.standard.removeObject(forKey: "RBSplitView H \(path)")
            }
        }
        try body(Fixture(world: world, condition: condition, action: action))
    }

    func testMUDWorldMatchesEachFragmentOfASplitLine() throws {
        try withWorld(codebase: AtlantisServerMud) { fixture in
            fixture.receive("hel")
            // The fragment is displayed and evaluated before the line is complete.
            XCTAssertTrue(fixture.mainOutput.hasSuffix("hel"))
            XCTAssertEqual(fixture.condition.lines, ["hel"])

            fixture.receive("lo world\n")
            // Each fragment was evaluated on its own, so the whole line never matched.
            XCTAssertEqual(fixture.condition.lines, ["hel", "lo world\n"])
            XCTAssertEqual(fixture.action.fired, 0)
            XCTAssertNil(fixture.capturedOutput, "the spawn pattern never saw the whole line")
            // The fragments appear joined only because the first has no newline.
            XCTAssertTrue(fixture.mainOutput.contains("hello world\n"))

            // The same text in one read matches and routes as a whole line.
            fixture.receive("hello world\n")
            XCTAssertEqual(fixture.condition.lines.last, "hello world\n")
            XCTAssertEqual(fixture.action.fired, 1)
            XCTAssertEqual(fixture.capturedOutput, "hello world\n")
        }
    }

    func testTinyMUWorldHoldsPartialTextUntilItsNewline() throws {
        try withWorld(codebase: AtlantisServerTinyMU) { fixture in
            fixture.receive("hel")
            // Nothing is displayed or evaluated before the newline arrives.
            XCTAssertFalse(fixture.mainOutput.contains("hel"))
            XCTAssertEqual(fixture.condition.lines, [])

            fixture.receive("lo world\n")
            XCTAssertEqual(fixture.condition.lines, ["hello world\n"])
            XCTAssertEqual(fixture.action.fired, 1)
            XCTAssertEqual(fixture.capturedOutput, "hello world\n")
            XCTAssertFalse(fixture.mainOutput.contains("hello world"))
        }
    }

    // MARK: - Grab and FugueEdit (#22)

    func testGrabAndFugueEditTakeTheWholePayload() throws {
        let defaults = try XCTUnwrap(RDAtlantisDefaults())
        let fugueKey = "atlantis.grab.fugueedit"
        let saved = defaults.object(forKey: fugueKey)
        defer { defaults.set(saved, forKey: fugueKey) }
        defaults.set(true, forKey: fugueKey)

        let cases = [
            ("1234example ", "name target", "@name target"),
            ("1234example ", "desc me=x", "@desc me=x"),
            ("1234example ", "ATTR target=x", "&ATTR target=x"),
            ("1234example ", "x", "&x"),
            ("FugueEdit > ", "name target", "name target"),
            ("FugueEdit > ", "x", "x"),
        ]
        for (prefix, payload, expected) in cases {
            for ending in ["", "\n", "\r\n"] {
                try withWorld(codebase: AtlantisServerMud, grabPassword: "example") { fixture in
                    let input = try XCTUnwrap(fixture.world.mainSpawn().controller.inputView)
                    fixture.receive(prefix + payload + ending)
                    XCTAssertEqual(input.string, expected, "\(prefix)\(payload)\(ending.debugDescription)")
                    XCTAssertFalse(fixture.mainOutput.contains(prefix), "grabbed text isn't shown")
                }
            }
        }
    }

    func testGrabAndFugueEditPrefixAloneIsShownAndLeavesTheInput() throws {
        let defaults = try XCTUnwrap(RDAtlantisDefaults())
        let fugueKey = "atlantis.grab.fugueedit"
        let saved = defaults.object(forKey: fugueKey)
        defer { defaults.set(saved, forKey: fugueKey) }
        defaults.set(true, forKey: fugueKey)

        for prefix in ["1234example ", "FugueEdit > "] {
            for ending in ["", "\n"] {
                try withWorld(codebase: AtlantisServerMud, grabPassword: "example") { fixture in
                    let spawn = try XCTUnwrap(fixture.world.mainSpawn())
                    spawn.stringIntoInput("draft")
                    fixture.receive(prefix + ending)
                    XCTAssertEqual(spawn.controller.inputView.string, "draft", prefix)
                    XCTAssertTrue(fixture.mainOutput.contains(prefix), prefix)
                }
            }
        }

        // With FugueEdit support off, its lines are ordinary output.
        defaults.set(false, forKey: fugueKey)
        try withWorld(codebase: AtlantisServerMud) { fixture in
            fixture.receive("FugueEdit > name target\n")
            XCTAssertEqual(fixture.world.mainSpawn().controller.inputView.string, "")
            XCTAssertTrue(fixture.mainOutput.contains("FugueEdit > name target\n"))
        }
    }

    // MARK: - Characters split between reads (#83)

    private static func encoding(_ cf: CFStringEncodings) -> UInt {
        CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(cf.rawValue))
    }

    /// Text whose characters take different numbers of bytes, some with
    /// trailing bytes that look like ASCII.
    private static let samples: [(name: String, encoding: UInt, text: String)] = [
        ("UTF-8", String.Encoding.utf8.rawValue, "a\u{e9} \u{6f22}\u{1f98a} end"),
        ("Shift JIS", String.Encoding.shiftJIS.rawValue, "a \u{30bd}\u{8868}\u{ff76}\u{6f22}\u{5b57} end"),
        ("Big5", encoding(.big5), "a \u{529f}\u{80fd}\u{4f60}\u{597d} end"),
        ("EUC-KR", encoding(.EUC_KR), "a \u{c548}\u{b155} end"),
        ("GB 18030", encoding(.GB_18030_2000), "a \u{4f60}\u{e9}\u{20000}\u{597d} end"),
        ("GBK", encoding(.GBK_95), "a \u{4f60}\u{597d} end"),
        ("EUC-JP", String.Encoding.japaneseEUC.rawValue, "a \u{6f22}\u{ff76}\u{5b57} end"),
        ("ISO-2022-JP", String.Encoding.iso2022JP.rawValue, "a \u{6f22}\u{5b57} b \u{8868} end"),
        ("ISO Latin-1", String.Encoding.isoLatin1.rawValue, "caf\u{e9} \u{fe} end"),
    ]

    func testCharactersSplitBetweenReadsDecodeAtEverySplit() throws {
        for codebase in [AtlantisServerMud, AtlantisServerTinyMU] {
            for sample in Self.samples {
                let bytes = try XCTUnwrap((sample.text + "\n").data(using: String.Encoding(rawValue: sample.encoding)),
                                          sample.name)
                try withWorld(codebase: codebase) { fixture in
                    fixture.world.setStringEncoding(sample.encoding)
                    for split in 1..<bytes.count {
                        fixture.receive(bytes.prefix(split))
                        fixture.receive(bytes.suffix(from: split))
                    }
                    for byte in bytes { fixture.receive(Data([byte])) }
                    let shown = fixture.mainOutput
                    XCTAssertEqual(shown.components(separatedBy: sample.text + "\n").count - 1, bytes.count,
                                   "\(sample.name) in \(codebase): \(shown)")
                }
            }
        }
    }

    func testDefaultEncodingHoldsSplitCharacters() throws {
        // A world without a saved encoding reads UTF-8 and sends ASCII.
        try withWorld(codebase: AtlantisServerTinyMU) { fixture in
            fixture.world.setValue(String.Encoding.utf8.rawValue, forKey: "rdInputEncoding")
            fixture.world.setValue(String.Encoding.ascii.rawValue, forKey: "rdOutputEncoding")
            let bytes = Data("caf\u{e9} \u{1f98a}\n".utf8)
            for split in 1..<bytes.count {
                fixture.receive(bytes.prefix(split))
                fixture.receive(bytes.suffix(from: split))
            }
            XCTAssertEqual(fixture.mainOutput.components(separatedBy: "caf\u{e9} \u{1f98a}\n").count - 1, bytes.count - 1,
                           fixture.mainOutput)
        }
    }

    func testMultibyteFilterHoldsOnlyIncompleteCharacters() throws {
        let preferences = RDAtlantisWorldPreferences()
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                          withBasePath: "Multibyte \(UUID())"))
        defer { world.closeAndRemove() }
        let filter = try XCTUnwrap(RDMultibyteFilter(world: world))
        func pass(_ bytes: [UInt8]) -> [UInt8] {
            let data = NSMutableData(data: Data(bytes))
            filter.filterInput(data)
            return Array(data as Data)
        }

        world.setStringEncoding(String.Encoding.utf8.rawValue)
        XCTAssertEqual(pass([]), [])
        XCTAssertEqual(pass([0xC3, 0xA9]), [0xC3, 0xA9], "a complete character isn't delayed")
        XCTAssertEqual(pass([0x61, 0xF0, 0x9F]), [0x61])
        XCTAssertEqual(pass([]), [])
        XCTAssertEqual(pass([0xA6, 0x8A]), [0xF0, 0x9F, 0xA6, 0x8A])
        XCTAssertEqual(pass([0x61, 0xFF]), [0x61, 0xFF], "invalid bytes aren't held")
        XCTAssertEqual(pass([0xE9, 0x20]), [0xE9, 0x20])

        // A lone lead byte doesn't swallow the newline after it.
        world.setStringEncoding(Self.encoding(.big5))
        XCTAssertEqual(pass([0xA4]), [])
        XCTAssertEqual(pass([0x0A]), [0xA4, 0x0A])

        // Surrogate pairs and single code units in both byte orders.
        world.setStringEncoding(String.Encoding.utf16BigEndian.rawValue)
        XCTAssertEqual(pass([0x00, 0x61, 0xD8, 0x3E, 0xDD]), [0x00, 0x61])
        XCTAssertEqual(pass([0x8A]), [0xD8, 0x3E, 0xDD, 0x8A])
        world.setStringEncoding(String.Encoding.utf16LittleEndian.rawValue)
        XCTAssertEqual(pass([0x61, 0x00, 0x3E, 0xD8]), [0x61, 0x00])
        XCTAssertEqual(pass([0x8A, 0xDD]), [0x3E, 0xD8, 0x8A, 0xDD])

        // Held bytes are dropped with the connection, and follow a change of encoding.
        for name in ["RDAtlantisConnectionDidDisconnectNotification", "RDAtlantisConnectionDidConnectNotification"] {
            world.setStringEncoding(Self.encoding(.big5))
            XCTAssertEqual(pass([0xA4]), [])
            NotificationCenter.default.post(name: Notification.Name(name), object: world)
            XCTAssertEqual(pass([0x61]), [0x61], name)
        }
        XCTAssertEqual(pass([0xA4]), [])
        world.setStringEncoding(String.Encoding.isoLatin1.rawValue)
        XCTAssertEqual(pass([0x61]), [0xA4, 0x61])
    }
}
