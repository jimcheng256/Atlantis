import AppKit
import XCTest
@testable import Atlantis

/// Checks that each world-event condition and action behaves the same when a
/// text field is left untouched as when it's typed empty.
///
/// A field the user never edits shows blank, but the condition or action
/// still holds `nil` for it, which code can treat differently from an empty
/// string. For each item, one copy is created through the World Events editor
/// and left untouched, and another has its fields typed empty. Both run
/// against the same server line from a connected world. They run directly,
/// inside XCTest assertions, which catch Objective-C exceptions, so an item
/// that throws fails its test instead of crashing the test host.
@MainActor
final class WorldEventEmptyFieldTests: WorldEventFunctionalTestCase {
    private var world: RDAtlantisWorldInstance!
    private var session: EventEditorSession!

    override func setUp() async throws {
        try await super.setUp()
        let preferences = try await makeWorldPreferences()
        session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        world = try await openWorld(preferences)
    }

    // MARK: - Running

    private func lineState(_ text: String = "Bob says, \"hi\"") -> AtlantisState {
        let state = AtlantisState(string: NSMutableAttributedString(string: "\(text)\n"),
                                  inWorld: world, for: world.mainSpawn())!
        state.setExtraData("line", forKey: "event.cause")
        return state
    }

    /// Evaluates `condition` against a line, or returns nil if it throws.
    private func evaluate(_ condition: BaseCondition, _ label: String) -> Bool? {
        var result: Bool?
        XCTAssertNoThrow(result = condition.isTrue(for: lineState()), "\(label) threw")
        return result
    }

    /// Runs `action` on a line and describes what it changed, or returns
    /// "threw" if it throws. A regex match runs first, for actions that use
    /// its registers.
    private func run(_ action: BaseAction, _ label: String) async throws -> String {
        let state = lineState()
        let match = try regexMatch()
        _ = match.isTrue(for: state)
        let sentBefore = sentText().count
        let outputBefore = output(world).count
        var finished = false
        XCTAssertNoThrow({ _ = action.execute(for: state); finished = true }(), "\(label) threw")
        guard finished else { return "threw" }
        try await pause(.milliseconds(300))
        let line = state.stringData()
        let attributes = line?.length ?? 0 > 0 ? line!.attributes(at: 0, effectiveRange: nil) : [:]
        let keys = ["RDLineClass", "RDExtraSpawns", "RDExtraSpawnMove", "RDScreenOmitLine"]
        let marks = keys.compactMap { key in attributes[NSAttributedString.Key(key)].map { "\(key)=\($0)" } }
        let sent = String(sentText().dropFirst(sentBefore))
        let shown = String(output(world).dropFirst(outputBefore))
        return "line=\(line?.string.debugDescription ?? "nil") marks=\(marks) sent=\(sent.debugDescription) shown=\(shown.debugDescription)"
    }

    private var cachedMatch: BaseCondition?

    private func regexMatch() throws -> BaseCondition {
        if let cachedMatch { return cachedMatch }
        let condition = try addTextMatch(#"^(\w+) says, "(.*)"$"#, type: RDPatternRegexp, in: session)
        cachedMatch = condition
        return condition
    }

    /// Adds two copies of an item: one left untouched, one with `fields`
    /// typed empty after `prepare` sets anything the test needs.
    private func pair<T: NSObject>(
        _ add: () throws -> T,
        emptying fields: [String],
        prepare: (T) throws -> Void = { _ in }
    ) throws -> (untouched: T, empty: T) {
        let untouched = try add()
        try prepare(untouched)
        let empty = try add()
        try prepare(empty)
        for field in fields {
            try setText("", in: field, of: empty)
        }
        return (untouched, empty)
    }

    /// Fails the rest of the check as expected when `knownIssue` is set.
    private func expectKnown(_ knownIssue: String?) {
        if let knownIssue {
            XCTExpectFailure(knownIssue)
        }
    }

    private func checkCondition(_ title: String, fields: [String], knownIssue: String? = nil,
                                prepare: (BaseCondition) throws -> Void = { _ in }) throws {
        let (untouched, empty) = try pair({ try addCondition(title, in: session) }, emptying: fields, prepare: prepare)
        expectKnown(knownIssue)
        let untouchedResult = evaluate(untouched, "\(title), untouched")
        let emptyResult = evaluate(empty, "\(title), typed empty")
        XCTAssertNotNil(untouchedResult, "\(title) left untouched throws")
        XCTAssertEqual(untouchedResult, emptyResult, "\(title): untouched and typed-empty fields differ")
    }

    private func checkAction(_ title: String, fields: [String], knownIssue: String? = nil,
                             prepare: (BaseAction) throws -> Void = { _ in }) async throws {
        let (untouched, empty) = try pair({ try addAction(title, in: session) }, emptying: fields, prepare: prepare)
        expectKnown(knownIssue)
        let untouchedResult = try await run(untouched, "\(title), untouched")
        let emptyResult = try await run(empty, "\(title), typed empty")
        XCTAssertNotEqual(untouchedResult, "threw", "\(title) left untouched throws")
        XCTAssertEqual(untouchedResult, emptyResult, "\(title): untouched and typed-empty fields differ")
    }

    // MARK: - Conditions

    func testTextMatchesPattern() throws {
        for type in [RDPatternBeginsWith, RDPatternIs, RDPatternContains, RDPatternRegexp] {
            try checkCondition("Text: Matches Pattern", fields: ["rdActualText"]) {
                try self.choose(index: type, in: "rdPatternType", of: $0)
            }
        }
    }

    func testVariableMatchesPattern() throws {
        try checkCondition("Variable: Matches Pattern", fields: ["rdActualVariable", "rdActualText"])
    }

    func testLineIsClass() throws {
        try checkCondition("Text: Line is Class", fields: ["rdLineClassField"])
    }

    func testIsSpecificSpawn() throws {
        try checkCondition("Spawn: Is Specific Spawn", fields: ["rdActualText"])
    }

    /// Interval fields start with a default instead of blank, so clearing one
    /// is a change: the interval becomes 0.
    func testTimerAndIdleIntervals() throws {
        for (title, interval) in [("Timer: Event Runs Every ...", 60.0),
                                  ("World: User Idle for at least ...", 600.0),
                                  ("Computer: System has been idle for at least ...", 600.0)] {
            let (untouched, empty) = try pair({ try addCondition(title, in: session) }, emptying: ["rdActualText"])
            let field: NSTextField = try control("rdActualText", of: untouched)
            XCTAssertEqual(field.doubleValue, interval, title)
            XCTAssertEqual((empty.value(forKey: "rdInterval") as? NSNumber)?.doubleValue, 0, title)
            XCTAssertNotNil(evaluate(untouched, "\(title), untouched"))
            XCTAssertNotNil(evaluate(empty, "\(title), typed empty"))
        }
    }

    // MARK: - Actions

    func testSendText() async throws {
        try await checkAction("Connection: Send Text", fields: ["rdActualText"])
        // #97: both send a blank line.
        XCTAssertTrue(sentText().hasSuffix("\r\n\r\n"), sentText().debugDescription)
    }

    func testDisplayStatusText() async throws {
        try await checkAction("Spawn: Display Status Text", fields: ["rdActualText"])
        XCTAssertFalse(output(world).contains("(null)"), output(world))
    }

    func testDisplayStatusTextTarget() async throws {
        try await checkAction("Spawn: Display Status Text", fields: ["rdActualTargetSpawn"]) {
            try self.setText("status text", in: "rdActualText", of: $0)
        }
    }

    func testDeleteAllScrollbackTarget() async throws {
        try await checkAction("Spawn: Delete all Scrollback", fields: ["rdActualTargetSpawn"])
    }

    func testMarkLineClass() async throws {
        try await checkAction("Text: Mark line as a specific class.", fields: ["rdActualText"])
    }

    func testDisplayNotification() async throws {
        try await checkAction("Atlantis: Display Notification", fields: ["rdTitleText", "rdActualText"])
    }

    func testOpenSpecificLogfile() async throws {
        try await checkAction("Log: Open Specific Logfile", fields: ["rdFilename"]) {
            try self.choose("Plain Text", in: "rdLogTypes", of: $0)
        }
        world.closeAllLogfiles()
    }

    func testExecuteScript() async throws {
        try await checkAction("Script: Execute script function.", fields: ["rdActualText"]) {
            try self.choose("JavaScript", in: "rdScriptLanguages", of: $0)
        }
    }

    func testSetVariable() async throws {
        try await checkAction("Script: Set variable.", fields: ["rdVariableNameField", "rdVariableValueField"])
        clearTemporaryVariable("")
    }

    func testSetVariableName() async throws {
        try await checkAction("Script: Set variable.", fields: ["rdVariableNameField"]) {
            try self.setText("value", in: "rdVariableValueField", of: $0)
        }
        clearTemporaryVariable("")
    }

    func testSetVariableValue() async throws {
        try await checkAction("Script: Set variable.", fields: ["rdVariableValueField"]) {
            try self.setText("\(self.testID)name", in: "rdVariableNameField", of: $0)
        }
    }

    func testFocusOnSpecificSpawn() async throws {
        try await checkAction("Spawn: Focus on Specific Spawn", fields: ["rdActualText"])
    }

    func testSetSpawnPrefix() async throws {
        try await checkAction("Spawn: Set Spawn Prefix", fields: ["rdSpawnPathField", "rdSpawnPrefixField"])
    }

    func testSetSpawnPrefixValue() async throws {
        _ = try XCTUnwrap(world.spawn(forPath: "Prefixed", withPreferences: nil))
        try await checkAction("Spawn: Set Spawn Prefix", fields: ["rdSpawnPrefixField"]) {
            try self.setText("Prefixed", in: "rdSpawnPathField", of: $0)
        }
    }

    func testReplaceRegexpRegister() async throws {
        try await checkAction("Text: Replace Regexp Register With", fields: ["rdRegisterField", "rdSubstitutionField"])
    }

    func testReplaceRegexpRegisterReplacement() async throws {
        try await checkAction("Text: Replace Regexp Register With", fields: ["rdSubstitutionField"]) {
            try self.setText("2", in: "rdRegisterField", of: $0)
        }
    }

    /// Unlike other fields, an untouched destination differs from a cleared
    /// one, so a half-configured action doesn't route lines (#97).
    func testCopyOrMoveToSpawn() async throws {
        let (untouched, empty) = try pair({ try addAction("Text: Copy or Move to Spawn", in: session) },
                                          emptying: ["rdSpawnPathField"]) {
            try self.choose("Copy", in: "rdCopyTextButton", of: $0)
        }
        let untouchedResult = try await run(untouched, "untouched")
        XCTAssertTrue(untouchedResult.contains("marks=[]"), untouchedResult)
        XCTAssertTrue(untouchedResult.contains("Copy or Move to Spawn skipped"), untouchedResult)
        let emptyResult = try await run(empty, "typed empty")
        XCTAssertTrue(emptyResult.contains("RDExtraSpawns="), emptyResult)
        XCTAssertTrue(emptyResult.contains("shown=\"\""), emptyResult)
    }

    func testSpeakAGivenString() async throws {
        try await checkAction("Speech: Speak a given string", fields: ["rdActualText"])
    }

    func testNewSpeakActionHasASpeechSynthesizer() throws {
        let action = try addAction("Speech: Speak a given string", in: session)
        XCTAssertNotNil(action.value(forKey: "rdSpeaker"), "a new speech action can speak before the world is reloaded")
    }

    func testHighlightWithNoColors() async throws {
        try await checkAction("Text: Highlight Last Matched", fields: [])
    }

    func testPlaySoundWithNoFile() async throws {
        try await checkAction("Sound: Play Sound", fields: [])
    }
}
