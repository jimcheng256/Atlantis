import AppKit
import XCTest
@testable import Atlantis

/// Exercises AML from scripts through the whole chain: a world event is set
/// up through the World Events editor's controls, a loopback fixture sends the
/// line that triggers it, and its JavaScript action passes AML to the script
/// bridge. Covers #20, #40 and #41 and the validation described in
/// Documentation/Developers/AML.md.
///
/// These tests connect a real world, so they run only under the smoke runner's
/// disposable profile. JavaScript runs in an engine with an empty temporary
/// scripts directory, never the user's own scripts.
@MainActor
final class ScriptAMLFunctionalTests: WorldEventFunctionalTestCase {
    private var originalEngine: ScriptingEngine?
    private var scriptsDirectory: URL?

    /// A temporary variable name unique to this test, for scripts to report results.
    private var resultKey: String { "\(testID)-aml" }

    override func setUp() async throws {
        try await super.setUp()

        let controller = try XCTUnwrap(RDPreferenceMainController())
        let dispatch = try XCTUnwrap(controller.value(forKey: "rdScriptSystem") as? NSObject)
        originalEngine = dispatch.perform(NSSelectorFromString("engineForLanguage:"), with: "JavaScript")?
            .takeUnretainedValue() as? ScriptingEngine
        let directory = try makeTemporaryDirectory()
        scriptsDirectory = directory
        controller.add(JSScriptingEngine(scriptsDirectory: directory))
    }

    override func tearDown() async throws {
        if let originalEngine {
            RDPreferenceMainController()?.add(originalEngine)
        }
        try await super.tearDown()
    }

    // MARK: - Helpers

    /// Adds an enabled world event through the World Events editor: a
    /// "Text: Matches Pattern" condition that contains `pattern`, and a
    /// JavaScript "Script: Execute script function." action running `script`.
    private func addEvent(to preferences: RDAtlantisWorldPreferences, matching pattern: String, script: String) throws {
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(pattern, in: session)
        let action = try addAction("Script: Execute script function.", in: session)
        try choose("JavaScript", in: "rdScriptLanguages", of: action)
        try setText(script, in: "rdActualText", of: action)
        commit(session)
    }

    /// Creates a world for the fixture with an event set up through the editor,
    /// connects it, and returns it.
    private func connectWorld(matching pattern: String, script: String) async throws -> RDAtlantisWorldInstance {
        let preferences = try await makeWorldPreferences(name: "Script AML functional \(UUID())")
        try addEvent(to: preferences, matching: pattern, script: script)
        return try await openWorld(preferences)
    }

    private func result(_ suffix: String = "") -> String? {
        temporaryVariable("\(resultKey)\(suffix)")
    }

    /// JavaScript that runs `call` and records "returned", or the error's name
    /// and message, in this test's result variable.
    private func recording(_ call: String) -> String {
        """
        try {
            \(call);
            ScriptBridge.setTemporaryVariableForKey("returned", "\(resultKey)");
        } catch (error) {
            ScriptBridge.setTemporaryVariableForKey(error.name + ": " + error.message, "\(resultKey)");
        }
        """
    }

    // MARK: - Unterminated tag (#20)

    func testUnterminatedTagFromAServerTriggeredScriptIsACatchableErrorAndAConsoleLine() async throws {
        let world = try await connectWorld(matching: "loot", script: recording(
            #"ScriptBridge.appendAMLToSpawnInWorld("tail <b", AtlantisState["event.spawn"], AtlantisState["world.name"])"#))

        send("You find loot.")
        try await waitFor("script result") { result() != nil }

        let message = "appendAMLToSpawnInWorld: AML error at offset 5: <b has no closing '>'. Write &lt; for a literal '<'."
        XCTAssertEqual(result(), "Error: \(message)")
        let text = output(world)
        XCTAssertTrue(text.contains("You find loot."), text)
        XCTAssertTrue(text.contains("%% \(message)"), text)
        XCTAssertFalse(text.contains("tail"), "the AML must not be appended")
    }

    func testUncaughtAMLErrorStopsTheRestOfTheScript() async throws {
        let world = try await connectWorld(matching: "loot", script: """
            ScriptBridge.setTemporaryVariableForKey("started", "\(resultKey)-start");
            ScriptBridge.appendAMLToSpawnInWorld("<i>broken <b", AtlantisState["event.spawn"], AtlantisState["world.name"]);
            ScriptBridge.setTemporaryVariableForKey("reached", "\(resultKey)-after");
            """)

        send("You find loot.")
        try await waitFor("console line") { output(world).contains("%% appendAMLToSpawnInWorld: AML error at offset 10") }

        XCTAssertEqual(result("-start"), "started")
        XCTAssertNil(result("-after"), "statements after the error must not run")
        XCTAssertFalse(output(world).contains("broken"))
    }

    // MARK: - Color tag arguments (#40)

    func testColorTagErrorsLeaveTheServerLineAndStatusBarUnchanged() async throws {
        // Every script action shares one global scope, so the script runs in
        // a function to declare its constants again on the second line.
        let world = try await connectWorld(matching: "hp", script: """
            (() => {
            const line = AtlantisState["event.line"];
            const session = AtlantisState["event.uuid"];
            const spawn = AtlantisState["event.spawn"];
            const worldName = AtlantisState["world.name"];
            const results = [];
            function attempt(label, call) {
                try { call(); results.push(label + "=returned"); }
                catch (error) { results.push(label + "=" + error.name + ": " + error.message); }
            }
            if (line.indexOf("first") >= 0) {
                attempt("status", () => ScriptBridge.setStatusBarTextForSpawnInWorld("<b>hp ok</b>", spawn, worldName));
                attempt("replace", () => ScriptBridge.replaceEventLineInSession("<ansi 99>replaced hp line\\n", session));
            } else {
                attempt("status", () => ScriptBridge.setStatusBarTextForSpawnInWorld("hp <bg orange>", spawn, worldName));
                attempt("replace", () => ScriptBridge.replaceEventLineInSession("changed hp </ansi>\\n", session));
            }
            ScriptBridge.setTemporaryVariableForKey(results.join("|"), "\(resultKey)");
            })();
            """)
        let main = try XCTUnwrap(world.mainSpawn())

        // A warning-only replacement is used, which shows the chain works.
        send("first hp line")
        try await waitFor("first result") { result() != nil }
        XCTAssertEqual(result(), "status=returned|replace=returned")
        XCTAssertEqual(main.statusBarUserText(), "hp ok")
        try await waitFor("replaced line") { output(world).contains("replaced hp line") }
        XCTAssertFalse(output(world).contains("first hp line"))

        RDPreferenceMainController()?.setStateVar("pending", forKey: resultKey)
        send("second hp line")
        try await waitFor("second result") { result() != "pending" }

        XCTAssertEqual(result(), [
            "status=Error: setStatusBarTextForSpawnInWorld: AML error at offset 3: "
                + "<bg orange> needs -1 or a six-digit hex color such as #FF8000.",
            "replace=Error: replaceEventLineInSession: AML error at offset 11: "
                + "</ansi> needs a palette index from -1 to 15.",
        ].joined(separator: "|"))
        XCTAssertEqual(main.statusBarUserText(), "hp ok")
        try await waitFor("server line") { output(world).contains("second hp line") }
        let text = output(world)
        XCTAssertFalse(text.contains("changed hp"), text)
        XCTAssertTrue(text.contains("%% setStatusBarTextForSpawnInWorld: AML error at offset 3"), text)
        XCTAssertTrue(text.contains("%% replaceEventLineInSession: AML error at offset 11"), text)
    }

    // MARK: - Serializing the event line (#41)

    func testEventLineAMLRoundTripsWithoutStrayStyleTags() async throws {
        let world = try await connectWorld(matching: "round trip", script: """
            var aml = AtlantisState["event.script.lineAML"];
            try {
                ScriptBridge.replaceEventLineInSession(aml, AtlantisState["event.uuid"]);
                ScriptBridge.setTemporaryVariableForKey(aml, "\(resultKey)");
            } catch (error) {
                ScriptBridge.setTemporaryVariableForKey(error.name + ": " + error.message, "\(resultKey)");
            }
            """)

        // ANSI bold shows as the bright palette color, not a bold font, so a
        // server line has fonts throughout and can't reach the font-less runs
        // that #41 serialized wrongly; AMLParserTests covers those.
        send("\u{1B}[1mbold\u{1B}[0m round trip")
        try await waitFor("script result") { result() != nil }

        let aml = try XCTUnwrap(result())
        XCTAssertTrue(aml.hasPrefix("<ansi 15>bold<ansi -1> round trip"), aml)
        XCTAssertFalse(aml.contains("<b>"), aml)
        XCTAssertFalse(aml.contains("<i>"), aml)
        XCTAssertTrue(AMLValidator.validate(aml).isValid, aml)
        try await waitFor("round-tripped line") { output(world).contains("bold round trip") }
        XCTAssertFalse(output(world).contains("AML error"))
    }
}
