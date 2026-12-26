import AppKit
import XCTest
@testable import Atlantis

/// Checks each condition offered for world events, set up through the World
/// Events editor and triggered by lines, state changes or timer ticks from a
/// loopback fixture. Expected behavior follows
/// Documentation/Developers/EventConditions.md. Known bugs are marked as
/// expected failures that cite their issue, and conditions that throw are
/// skipped before the trigger so they can't crash the test host.
@MainActor
final class WorldEventConditionTests: WorldEventFunctionalTestCase {

    /// Adds an event with `condition` configured by `configure`, plus a line
    /// pattern so it fires only for this test's lines, and a Send Text marker.
    private func addMarkedEvent(
        _ marker: String,
        in session: EventEditorSession,
        linePattern: String? = nil,
        configure: () throws -> Void
    ) throws {
        try addEvent(in: session)
        if let linePattern {
            try addTextMatch(linePattern, in: session)
        }
        try configure()
        try addSendText(marker, in: session)
    }

    private func count(_ marker: String) -> Int {
        sentLines().filter { $0 == marker }.count
    }

    // MARK: - Text: Matches Pattern

    func testPatternTypesMatchServerLines() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("begins-fired", in: session) {
            try addTextMatch("Alpha", type: RDPatternBeginsWith, in: session)
        }
        try addMarkedEvent("contains-fired", in: session) {
            try addTextMatch("bravo", type: RDPatternContains, in: session)
        }
        try addMarkedEvent("regex-fired %{regexp.1}-%{regexp.2}", in: session) {
            try addTextMatch(#"^Char(lie)\s+(\d+)$"#, type: RDPatternRegexp, in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("Alpha one")
        send("one bravo two")
        send("Charlie 42")
        send("alpha and Bravo in the wrong case")
        try await barrier()

        XCTAssertEqual(count("begins-fired"), 1, sentText())
        XCTAssertEqual(count("contains-fired"), 1, sentText())
        XCTAssertEqual(count("regex-fired lie-42"), 1, sentText())
    }

    func testIsPatternMatchesAWholeServerLine() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("is-fired", in: session) {
            try addTextMatch("You are hungry.", type: RDPatternIs, in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("You are hungry.")
        send("You are hungry. Very.")
        try await barrier()

        XCTAssertEqual(count("is-fired"), 1, sentText())
    }

    func testSpawnPatternIsStillNeedsTheExactLine() throws {
        let pattern = try XCTUnwrap(RDStringPattern(string: "You are hungry.", type: Int32(RDPatternIs)))
        let record = try XCTUnwrap(RDSpawnConfigRecord(
            path: "Hunger", forPatterns: [pattern], withExceptions: [], weight: 1, defaultsActive: true,
            activePatterns: nil, maxLines: 0, prefix: nil, statusBar: true))

        // #47 is fixed for event conditions only.
        XCTAssertTrue(record.matches("You are hungry."))
        XCTAssertFalse(record.matches("You are hungry.\n"))
    }

    func testInvalidRegexAndEmptyPatternNeverMatch() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("invalid-fired", in: session) {
            try addTextMatch("([unclosed", type: RDPatternRegexp, in: session)
        }
        try addMarkedEvent("empty-fired", in: session) {
            try addTextMatch("", type: RDPatternContains, in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("([unclosed bracket")
        try await barrier()

        XCTAssertEqual(count("invalid-fired"), 0, sentText())
        XCTAssertEqual(count("empty-fired"), 0, sentText())
    }

    // MARK: - Text: Line is Class

    func testLineIsClassMatchesAClassSetByAnEarlierEvent() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("hits you", in: session)
        let mark = try addAction("Text: Mark line as a specific class.", in: session)
        try setText("combat", in: "rdActualText", of: mark)
        try addMarkedEvent("class-fired", in: session) {
            let condition = try addCondition("Text: Line is Class", in: session)
            try setText("combat", in: "rdLineClassField", of: condition)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("The orc hits you.")
        send("The orc misses.")
        try await barrier()

        XCTAssertEqual(count("class-fired"), 1, sentText())
    }

    // MARK: - Variable: Matches Pattern

    func testVariableMatchesATemporaryVariableSetByAnEarlierEvent() async throws {
        let name = "\(testID)mode"
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^mode (\w+)"#, type: RDPatternRegexp, in: session)
        try addSetTemporaryVariable(name, to: "%{regexp.1}", in: session)
        try addMarkedEvent("variable-fired", in: session, linePattern: "check") {
            let condition = try addCondition("Variable: Matches Pattern", in: session)
            try setText("temp.\(name)", in: "rdActualVariable", of: condition)
            try choose(index: RDPatternBeginsWith, in: "rdPatternType", of: condition)
            try setText("comb", in: "rdActualText", of: condition)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("check before the variable is set")
        send("mode combat")
        send("check while in combat")
        send("mode rest")
        send("check while resting")
        try await barrier()

        XCTAssertEqual(temporaryVariable(name), "rest")
        XCTAssertEqual(count("variable-fired"), 1, sentText())
    }

    func testVariableMatchWithAShortUnsetNameIsFalse() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("short-fired", in: session, linePattern: "check") {
            let condition = try addCondition("Variable: Matches Pattern", in: session)
            try setText("temp.hp", in: "rdActualVariable", of: condition)
            try choose(index: RDPatternBeginsWith, in: "rdPatternType", of: condition)
            try setText("1", in: "rdActualText", of: condition)
        }
        try addBarrierEvent(in: session)
        commit(session)

        // Events evaluate every condition, so #44 threw for the first event
        // the world saw, its "opened" state change, not only for lines.
        _ = try await openWorld(preferences)
        send("check")
        try await barrier()

        XCTAssertEqual(count("short-fired"), 0, sentText())
    }

    // MARK: - Timer and idle

    func testNewTimerDefaultsToSixtySeconds() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        let timer = try addCondition("Timer: Event Runs Every ...", in: session)
        let field: NSTextField = try control("rdActualText", of: timer)

        XCTAssertEqual(field.doubleValue, 60)
        XCTAssertEqual((timer.value(forKey: "rdInterval") as? NSNumber)?.doubleValue, 60)
    }

    func testTimerRunsAgainAfterItsInterval() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("tick", in: session) {
            let timer = try addCondition("Timer: Event Runs Every ...", in: session)
            try setText("1", in: "rdActualText", of: timer)
        }
        commit(session)
        _ = try await openWorld(preferences)

        try await waitFor("three timer runs", timeout: .seconds(8)) { count("tick") >= 3 }
    }

    func testNewWorldIdleDefaultsToTenMinutes() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        let idle = try addCondition("World: User Idle for at least ...", in: session)
        let field: NSTextField = try control("rdActualText", of: idle)

        XCTAssertEqual(field.doubleValue, 600)
    }

    func testWorldIdleDoesNotFireAsTheWorldConnects() async throws {
        let name = "\(testID)idle"
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        let idle = try addCondition("World: User Idle for at least ...", in: session)
        try setText("2", in: "rdActualText", of: idle)
        try addSetTemporaryVariable(name, to: "%{event.cause}", in: session)
        commit(session)
        let world = try await openWorld(preferences)
        try await waitFor("connection recorded") { world.lastNetActivity().timeIntervalSinceNow > -60 }

        // A world counts as connected as soon as its stream opens, but its
        // idle clock is reset only when the connection is recorded (#96).
        XCTAssertNil(temporaryVariable(name), "idle fired before the connection was recorded")
    }

    func testWorldIdleFiresAfterAQuietInterval() async throws {
        let name = "\(testID)idle"
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        let idle = try addCondition("World: User Idle for at least ...", in: session)
        try setText("2", in: "rdActualText", of: idle)
        try addSetTemporaryVariable(name, to: "%{event.cause}", in: session)
        commit(session)
        let world = try await openWorld(preferences)
        try await waitFor("connection recorded") { world.lastNetActivity().timeIntervalSinceNow > -60 }
        clearTemporaryVariable(name)

        // Traffic resets the idle time, so it doesn't fire while lines arrive.
        for index in 0..<6 {
            send("busy \(index)")
            try await pause(.milliseconds(500))
        }
        XCTAssertNil(temporaryVariable(name), "idle fired while lines were arriving")
        try await waitFor("idle", timeout: .seconds(6)) { temporaryVariable(name) == "timer" }
    }

    func testNewComputerIdleDefaultsToTenMinutes() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        let idle = try addCondition("Computer: System has been idle for at least ...", in: session)
        let field: NSTextField = try control("rdActualText", of: idle)

        XCTAssertEqual(field.doubleValue, 600)
    }

    func testComputerIdleWithALongIntervalDoesNotFire() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("computer-idle-fired", in: session, linePattern: "check") {
            let idle = try addCondition("Computer: System has been idle for at least ...", in: session)
            try setText("86400", in: "rdActualText", of: idle)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("check")
        try await barrier()

        XCTAssertEqual(count("computer-idle-fired"), 0, sentText())
    }

    // MARK: - Logic

    func testNegatedConditionInvertsItsChild() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("negated-fired", in: session, linePattern: "neg") {
            let negate = try addCondition("Logic: Negated Condition", in: session)
            try choose("Text: Matches Pattern", in: "rdConditionPicker", of: negate)
            let child = try XCTUnwrap(negate.value(forKey: "rdChildCondition") as? BaseCondition)
            XCTAssertEqual(NSStringFromClass(type(of: child)), "Condition_StringMatch")
            try choose(index: RDPatternContains, in: "rdPatternType", of: child)
            try setText("skip", in: "rdActualText", of: child)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("neg keep")
        send("neg skip")
        try await barrier()

        XCTAssertEqual(count("negated-fired"), 1, sentText())
    }

    func testNewNegatedConditionStartsWithAChildCondition() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        let negate = try addCondition("Logic: Negated Condition", in: session)
        let picker: NSPopUpButton = try control("rdConditionPicker", of: negate)

        XCTAssertNotNil(negate.value(forKey: "rdChildCondition"))
        XCTAssertGreaterThanOrEqual(picker.indexOfSelectedItem, 0)
    }

    func testComplexConditionCombinesItsSubconditions() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("all-fired", in: session) {
            try addComplexCondition(any: false, patterns: ["red", "ball"], in: session)
        }
        try addMarkedEvent("any-fired", in: session) {
            try addComplexCondition(any: true, patterns: ["green", "cube"], in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("a red ball")
        send("a red cube")
        send("a green ball")
        try await barrier()

        XCTAssertEqual(count("all-fired"), 1, sentText())
        XCTAssertEqual(count("any-fired"), 2, sentText())
    }

    func testComplexConditionWorksAfterSavingAndLoading() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("all-fired", in: session) {
            try addComplexCondition(any: false, patterns: ["red", "ball"], in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.encode(preferences, forKey: NSKeyedArchiveRootObjectKey)
        let decoder = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        decoder.requiresSecureCoding = false
        let loaded = try XCTUnwrap(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? RDAtlantisWorldPreferences)
        _ = try await openWorld(loaded)

        send("a red cube")
        send("a red ball")
        try await barrier()
        XCTAssertEqual(count("all-fired"), 1, sentText())
    }

    private func addComplexCondition(any: Bool, patterns: [String], in session: EventEditorSession) throws {
        let complex = try addCondition("Logic: Complex Condition", in: session)
        try choose(any ? "any" : "all", in: "rdConditionsAndedPicker", of: complex)
        let add: NSSegmentedControl = try control("rdAddConditionButton", of: complex)
        for _ in patterns {
            try pick("Text: Matches Pattern", fromMenuOf: add)
        }
        let children = try XCTUnwrap(complex.value(forKey: "rdConditions") as? [BaseCondition])
        XCTAssertEqual(children.count, patterns.count)
        for (child, pattern) in zip(children, patterns) {
            XCTAssertNotNil(child.conditionConfigurationView())
            try choose(index: RDPatternContains, in: "rdPatternType", of: child)
            try setText(pattern, in: "rdActualText", of: child)
        }
    }

    // MARK: - Spawns

    func testSpecificSpawnMatchesTheEventSpawnPath() async throws {
        let name = "Spawn name test \(UUID())"
        let preferences = try await makeWorldPreferences(name: name)
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("main-fired", in: session, linePattern: "check") {
            let condition = try addCondition("Spawn: Is Specific Spawn", in: session)
            try setText(name, in: "rdActualText", of: condition)
        }
        try addMarkedEvent("other-fired", in: session, linePattern: "check") {
            let condition = try addCondition("Spawn: Is Specific Spawn", in: session)
            try setText("\(name):Other", in: "rdActualText", of: condition)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("check")
        try await barrier()

        XCTAssertEqual(count("main-fired"), 1, sentText())
        XCTAssertEqual(count("other-fired"), 0, sentText())
    }

    func testActiveSpawnConditionFollowsFocus() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("active-fired", in: session, linePattern: "check") {
            let condition = try addCondition("Spawn: Is/Is Not Active Spawn", in: session)
            try choose("is the active spawn", in: "rdActivityChooser", of: condition)
        }
        try addMarkedEvent("inactive-fired", in: session, linePattern: "check") {
            let condition = try addCondition("Spawn: Is/Is Not Active Spawn", in: session)
            try choose("is not the active spawn", in: "rdActivityChooser", of: condition)
        }
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        let isFocused = RDSpawnViewManager().currentFocusedView() as AnyObject? === world.mainSpawn()
        send("check")
        try await barrier()

        XCTAssertEqual(count("active-fired"), isFocused ? 1 : 0, sentText())
        XCTAssertEqual(count("inactive-fired"), isFocused ? 0 : 1, sentText())
    }

    func testNewActiveSpawnConditionDefaultsToIsNot() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        let condition = try addCondition("Spawn: Is/Is Not Active Spawn", in: session)
        let chooser: NSPopUpButton = try control("rdActivityChooser", of: condition)

        XCTAssertEqual(chooser.titleOfSelectedItem, "is not the active spawn")
        XCTAssertEqual((condition.value(forKey: "rdWantsActive") as? NSNumber)?.boolValue, false)
    }

    func testNoActivityIndicatorFollowsTheEventSpawn() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("unmarked-fired", in: session, linePattern: "check") {
            try addCondition("Spawn: Does Not Have Activity Indicator", in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)
        let spawn = try XCTUnwrap(world.mainSpawn())

        try XCTSkipIf(NSApp.isActive && RDSpawnViewManager().currentFocusedView() as AnyObject? === spawn,
                      "the focused spawn of the active application is never marked")

        // Lines can mark the spawn themselves, so set the indicator before each check.
        for (marked, total) in [(false, 1), (true, 1), (false, 2)] {
            RDSpawnViewManager().view(spawn, hasActivity: marked)
            XCTAssertEqual(RDSpawnViewManager().hasActivitySelf(spawn), marked)
            send("check")
            try await barrier()
            XCTAssertEqual(count("unmarked-fired"), total, sentText())
        }
    }

    // MARK: - Global events

    /// Events from World Defaults run in every world, before the world's own.
    func testGlobalEventsRunBeforeTheWorldEvents() async throws {
        let global = try XCTUnwrap(RDPreferenceMainController()?.globalWorld())
        let key = "atlantis.events"
        let previous = global.preference(forKey: key, withCharacter: nil, fallback: false)
        defer {
            if let previous {
                global.setPreference(previous, forKey: key, withCharacter: nil)
            } else {
                global.removePreference(forKey: key, withCharacter: nil)
            }
        }
        global.setPreference(EventCollection(), forKey: key, withCharacter: nil)
        let globalSession = try openEventEditor(for: global)
        try addMarkedEvent("global-fired", in: globalSession) {
            try addTextMatch("check", in: globalSession)
        }
        commit(globalSession)

        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        XCTAssertEqual(session.table.numberOfRows, 0, "a world doesn't list the global events")
        try addMarkedEvent("world-fired", in: session) {
            try addTextMatch("check", in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("check")
        try await barrier()
        XCTAssertEqual(sentLines().filter { $0.hasSuffix("-fired") }, ["global-fired", "world-fired"])

        // A change applies to worlds that are already open.
        try globalSession.selectedEvent.eventSetEnabled(false)
        commit(globalSession)
        send("check")
        try await barrier()
        XCTAssertEqual(sentLines().filter { $0.hasSuffix("-fired") }, ["global-fired", "world-fired", "world-fired"])
    }

    // MARK: - State and application

    func testHasWorldAndHasNonTemporaryWorld() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("world-fired", in: session, linePattern: "check") {
            try addCondition("State: Has an Active World", in: session)
        }
        try addMarkedEvent("real-world-fired", in: session, linePattern: "check") {
            try addCondition("State: Has an Active Non-Temp World", in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("check")
        try await barrier()
        XCTAssertEqual(count("world-fired"), 1, sentText())
        XCTAssertEqual(count("real-world-fired"), 1, sentText())

        world.setTemp(true)
        send("check")
        try await barrier()
        XCTAssertEqual(count("world-fired"), 2, sentText())
        XCTAssertEqual(count("real-world-fired"), 1, "a temporary world is not a real world")
    }

    func testApplicationVisibleAndNotActiveApplication() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("visible-fired", in: session, linePattern: "check") {
            try addCondition("Atlantis: Application is visible.", in: session)
        }
        try addMarkedEvent("inactive-app-fired", in: session, linePattern: "check") {
            try addCondition("Atlantis: Not Active Application", in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        let isActive = NSApp.isActive
        send("check")
        try await barrier()

        XCTAssertEqual(count("visible-fired"), 1, "the world window is visible")
        XCTAssertEqual(count("inactive-app-fired"), isActive ? 0 : 1, sentText())
    }

    func testWorldIsMUSHFollowsTheCodebase() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addMarkedEvent("mush-fired", in: session, linePattern: "check") {
            try addCondition("World: World is a MUSH", in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("check")
        try await barrier()
        XCTAssertEqual(count("mush-fired"), 1, "an unset codebase is a MUSH")

        preferences.setPreference(1, forKey: "atlantis.world.codebase", withCharacter: nil)
        send("check")
        try await barrier()
        XCTAssertEqual(count("mush-fired"), 1, "a MUD codebase is not a MUSH")
    }

    // MARK: - World state changes

    func testStateChangeConditionsFireForTheirChanges() async throws {
        let preferences = try await makeWorldPreferences()
        preferences.setPreference("Tester", forKey: "atlantis.world.character", withCharacter: nil)
        preferences.setPreference("secret", forKey: "atlantis.world.password", withCharacter: nil)
        let session = try openEventEditor(for: preferences)
        let changes = [
            ("World: Has Just Been Opened", "opened"),
            ("World: Has Just Connected", "connected"),
            ("World: Login was Just Sent", "charlogin"),
            ("World: Has Just Disconnected", "disconnected"),
            ("World: Has Just Been Closed", "closed"),
        ]
        for (title, change) in changes {
            try addEvent(in: session)
            try addCondition(title, in: session)
            try addSetTemporaryVariable("\(testID)\(change)", to: "%{event.statechange}", in: session)
        }
        commit(session)
        let world = try await openWorld(preferences, connect: false)
        XCTAssertEqual(temporaryVariable("\(testID)opened"), "opened")
        XCTAssertNil(temporaryVariable("\(testID)connected"))

        try await connect(world)
        try await waitFor("connected") { temporaryVariable("\(testID)connected") == "connected" }
        XCTAssertNil(temporaryVariable("\(testID)charlogin"), "the login waits for the server's first data")
        send("Welcome!")
        try await waitFor("login") { sentText().contains("connect Tester secret") }
        try await waitFor("charlogin") { temporaryVariable("\(testID)charlogin") == "charlogin" }
        XCTAssertNil(temporaryVariable("\(testID)disconnected"))

        try XCTUnwrap(fixture).close(0)
        try await waitFor("disconnected") { temporaryVariable("\(testID)disconnected") == "disconnected" }
        XCTAssertNil(temporaryVariable("\(testID)closed"))

        closeWorld(world)
        try await waitFor("closed") { temporaryVariable("\(testID)closed") == "closed" }
    }
}
