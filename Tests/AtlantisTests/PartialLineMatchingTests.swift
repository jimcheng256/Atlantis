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
            // handleData: is the private receive path used by the network stream.
            _ = world.perform(NSSelectorFromString("handleData:"), with: Data(text.utf8) as NSData)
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
}
