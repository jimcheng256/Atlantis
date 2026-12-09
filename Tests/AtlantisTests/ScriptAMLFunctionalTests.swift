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
final class ScriptAMLFunctionalTests: XCTestCase {
    private struct Timeout: Error, CustomStringConvertible {
        let description: String
    }

    private var fixture: LoopbackFixture?
    private var worlds: [RDAtlantisWorldInstance] = []
    private var editorWindows: [NSWindow] = []
    private var editors: [WorldEventEditor] = []
    private var originalEngine: ScriptingEngine?
    private var scriptsDirectory: URL?

    /// A temporary variable name unique to this test, for scripts to report results.
    private let resultKey = "aml-functional-\(UUID().uuidString)"

    override func setUp() async throws {
        try await super.setUp()
        try XCTSkipUnless(
            RDAtlantisHasProfile() && ProcessInfo.processInfo.environment["ATLANTIS_SMOKE_PROFILE"] != nil,
            "Run with Tests/Smoke/run.py and a disposable profile"
        )

        let controller = try XCTUnwrap(RDPreferenceMainController())
        let dispatch = try XCTUnwrap(controller.value(forKey: "rdScriptSystem") as? NSObject)
        originalEngine = dispatch.perform(NSSelectorFromString("engineForLanguage:"), with: "JavaScript")?
            .takeUnretainedValue() as? ScriptingEngine
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AtlantisScriptAMLFunctionalTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        scriptsDirectory = directory
        controller.add(JSScriptingEngine(scriptsDirectory: directory))
    }

    override func tearDown() async throws {
        for world in worlds {
            world.disconnect()
            let window = world.mainSpawn()?.view()?.window
            let toolbar = window?.toolbar
            window?.toolbar = nil
            world.closeAndRemove()
            if window?.isVisible == true {
                window?.toolbar = toolbar
            }
        }
        worlds.removeAll()
        for window in editorWindows {
            window.contentView = nil
            window.close()
        }
        editorWindows.removeAll()
        editors.removeAll()
        fixture?.stop()
        fixture = nil
        if let originalEngine {
            RDPreferenceMainController()?.add(originalEngine)
        }
        if let scriptsDirectory {
            try? FileManager.default.removeItem(at: scriptsDirectory)
        }
        try await super.tearDown()
    }

    // MARK: - Helpers

    private func waitFor(_ description: String, condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                throw Timeout(description: "Timed out waiting for \(description)")
            }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private func pick(_ title: String, from key: String, in editor: EventEditor) throws {
        let button = try XCTUnwrap(editor.value(forKey: key) as? NSSegmentedControl)
        let item = try XCTUnwrap(button.menu(forSegment: 0)?.item(withTitle: title), title)
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item), title)
    }

    /// Adds an enabled world event through the World Events editor: a
    /// "Text: Matches Pattern" condition that contains `pattern`, and a
    /// JavaScript "Script: Execute script function." action running `script`.
    private func addEvent(to preferences: RDAtlantisWorldPreferences, matching pattern: String, script: String) throws {
        let tab = try XCTUnwrap(WorldEventEditor(world: preferences, forCharacter: nil))
        editors.append(tab)
        let view = try XCTUnwrap(tab.configTabView())
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let editor = try XCTUnwrap(table.dataSource as? EventEditor)
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFront(nil)
        editorWindows.append(window)

        editor.addEvent(nil)
        XCTAssertEqual(table.selectedRow, 0)
        let active = try XCTUnwrap(table.tableColumns.first { $0.identifier.rawValue == "eventActive" })
        table.dataSource?.tableView?(table, setObjectValue: NSNumber(value: true), for: active, row: 0)

        try pick("Text: Matches Pattern", from: "rdAddConditionButton", in: editor)
        try pick("Script: Execute script function.", from: "rdAddActionButton", in: editor)

        let collection = try XCTUnwrap(editor.value(forKey: "rdEventData") as? EventCollection)
        let event = try XCTUnwrap(collection.events()?.first as? EventDataProtocol)
        XCTAssertTrue(event.eventIsEnabled())

        let condition = try XCTUnwrap(event.eventConditions()?.first as? BaseCondition)
        XCTAssertNotNil(condition.conditionConfigurationView())
        let patternType = try XCTUnwrap(condition.value(forKey: "rdPatternType") as? NSPopUpButton)
        patternType.selectItem(at: Int(RDPatternContains))
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(patternType.action), to: patternType.target, from: patternType))
        let patternField = try XCTUnwrap(condition.value(forKey: "rdActualText") as? NSTextField)
        patternField.stringValue = pattern
        NotificationCenter.default.post(name: NSControl.textDidEndEditingNotification, object: patternField)

        let action = try XCTUnwrap(event.eventActions()?.first as? BaseAction)
        XCTAssertNotNil(action.actionConfigurationView())
        let language = try XCTUnwrap(action.value(forKey: "rdScriptLanguages") as? NSPopUpButton)
        language.selectItem(withTitle: "JavaScript")
        XCTAssertEqual(language.titleOfSelectedItem, "JavaScript")
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(language.action), to: language.target, from: language))
        let scriptView = try XCTUnwrap(action.value(forKey: "rdActualText") as? NSTextView)
        scriptView.string = script
        NotificationCenter.default.post(name: NSText.didEndEditingNotification, object: scriptView)

        tab.finalCommit()
    }

    /// Creates a world for the fixture with an event set up through the editor,
    /// connects it, and returns it.
    private func connectWorld(matching pattern: String, script: String) async throws -> RDAtlantisWorldInstance {
        let fixture = try LoopbackFixture()
        self.fixture = fixture
        try await waitFor("loopback listener") { (fixture.listener.port?.rawValue ?? 0) > 0 }
        let port = try XCTUnwrap(fixture.listener.port)

        let name = "Script AML functional \(UUID())"
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference("127.0.0.1", forKey: "atlantis.world.host", withCharacter: nil)
        preferences.setPreference(Int(port.rawValue), forKey: "atlantis.world.port", withCharacter: nil)
        preferences.setPreference(String.Encoding.utf8.rawValue, forKey: "atlantis.encoding", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.text.linefeed", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        try addEvent(to: preferences, matching: pattern, script: script)

        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: name))
        worlds.append(world)
        world.connect()
        try await waitFor("connection") { fixture.connections.count > 0 && world.isConnected() }
        return world
    }

    private func send(_ line: String) {
        fixture?.send(Data("\(line)\r\n".utf8), to: 0)
    }

    private func output(_ world: RDAtlantisWorldInstance) -> String {
        let view = world.mainSpawn().controller.outputView
        view.commit()
        return view.string
    }

    private func result(_ suffix: String = "") -> String? {
        RDPreferenceMainController()?.tempStateVars()?["\(resultKey)\(suffix)"] as? String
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
