import XCTest
@testable import Atlantis

/// Checks that the script bridge validates AML before parsing it. An error
/// stops the calling script with a catchable JavaScript Error, writes a
/// console line, and leaves the target unchanged. See "Validation" in
/// Documentation/Developers/AML.md.
@MainActor
final class ScriptBridgeAMLTests: XCTestCase {
    private var directories: [URL] = []
    private var worlds: [RDAtlantisWorldInstance] = []
    private var sessions: [String] = []

    override func tearDown() async throws {
        let controller = NSApp.delegate as? RDAtlantisMainController
        for session in sessions {
            controller?.finishedSession(session)
        }
        for world in worlds {
            let base = world.basePath() ?? ""
            world.closeAndRemove()
            for path in [base, "\(base):Other"] {
                UserDefaults.standard.removeObject(forKey: "RBSplitView H \(path)")
            }
        }
        for directory in directories {
            try? FileManager.default.removeItem(at: directory)
        }
        try await super.tearDown()
    }

    private func makeEngine(_ source: String) throws -> JSScriptingEngine {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AtlantisScriptBridgeAMLTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        directories.append(directory)
        try source.write(to: directory.appendingPathComponent("aml.js"), atomically: true, encoding: .utf8)
        return JSScriptingEngine(scriptsDirectory: directory)
    }

    private func makeWorld() throws -> RDAtlantisWorldInstance {
        let basePath = "Script AML Tests \(UUID())"
        let world = try XCTUnwrap(RDAtlantisWorldInstance(
            world: RDAtlantisWorldPreferences(), forCharacter: nil, withBasePath: basePath))
        worlds.append(world)
        return world
    }

    private func output(_ spawn: RDAtlantisSpawn) -> String {
        spawn.controller.outputView.commit()
        return spawn.controller.outputView.string
    }

    private func state(for world: RDAtlantisWorldInstance, spawn: RDAtlantisSpawn? = nil) -> AtlantisState {
        let state = AtlantisState(string: nil, inWorld: nil, for: nil)!
        state.setExtraData(world.basePath(), forKey: "world.name")
        if let spawn {
            state.setExtraData(spawn.viewPath(), forKey: "event.spawn")
        }
        return state
    }

    private static let script = """
        function run(call) {
            const steps = [];
            try {
                call();
                steps.push("returned");
            } catch (error) {
                steps.push(error instanceof Error ? "Error" : typeof error, error.message);
            }
            return steps;
        }
        function append(aml, spawn) {
            return run(() => ScriptBridge.appendAMLToSpawnInWorld(aml, spawn, AtlantisState["world.name"]));
        }
        function status(aml, spawn) {
            return run(() => ScriptBridge.setStatusBarTextForSpawnInWorld(aml, spawn, AtlantisState["world.name"]));
        }
        function replace(aml, session) {
            return run(() => ScriptBridge.replaceEventLineInSession(aml, session));
        }
        var reached = "no";
        function uncaught(aml, spawn) {
            reached = "no";
            ScriptBridge.appendAMLToSpawnInWorld(aml, spawn, AtlantisState["world.name"]);
            reached = "yes";
            return reached;
        }
        function wasReached() { return reached; }
        """

    private func call(_ engine: JSScriptingEngine, _ expression: String, _ state: AtlantisState) -> [String]? {
        engine.executeFunction(expression, with: state) as? [String]
    }

    // MARK: - appendAMLToSpawnInWorld

    func testAppendStopsOnAnErrorAndShowsItOnTheTargetSpawn() throws {
        let engine = try makeEngine(Self.script)
        let world = try makeWorld()
        let main = try XCTUnwrap(world.mainSpawn())
        let path = try XCTUnwrap(main.viewPath())

        let result = call(engine, "append('kept <color red>', '\(path)')", state(for: world))

        let message = "appendAMLToSpawnInWorld: AML error at offset 5: "
            + "<color red> needs -1 or a six-digit hex color such as #FF8000."
        XCTAssertEqual(result, ["Error", message])
        let text = output(main)
        XCTAssertTrue(text.contains("%% \(message)"), text)
        XCTAssertFalse(text.contains("kept"), "the AML must not be appended")
    }

    func testAppendErrorStopsAnUncaughtScript() throws {
        let engine = try makeEngine(Self.script)
        let world = try makeWorld()
        let path = try XCTUnwrap(world.mainSpawn().viewPath())

        XCTAssertNil(engine.executeFunction("uncaught('<b', '\(path)')", with: state(for: world)))
        XCTAssertEqual(engine.executeFunction("wasReached()", with: state(for: world)) as? String, "no")

        XCTAssertEqual(engine.executeFunction("uncaught('<b>fine</b>', '\(path)')", with: state(for: world)) as? String,
                       "yes")
    }

    func testAppendWithOnlyWarningsAppendsTheText() throws {
        let engine = try makeEngine(Self.script)
        let world = try makeWorld()
        let main = try XCTUnwrap(world.mainSpawn())

        let result = call(engine, "append('<p>warned <ansi 99>text', '\(main.viewPath()!)')", state(for: world))

        XCTAssertEqual(result, ["returned"])
        let text = output(main)
        XCTAssertTrue(text.contains("warned text"), text)
        XCTAssertFalse(text.contains("AML warning"), "warnings are logged, not shown")
    }

    func testAppendErrorForAMissingSpawnFallsBackToTheEventSpawnWithoutCreatingTheTarget() throws {
        let engine = try makeEngine(Self.script)
        let world = try makeWorld()
        let other = try XCTUnwrap(world.spawn(forPath: "Other", withPreferences: nil))
        let main = try XCTUnwrap(world.mainSpawn())

        let result = call(engine, "append('<ansi>', 'Missing')", state(for: world, spawn: other))

        XCTAssertEqual(result?.first, "Error")
        XCTAssertTrue(output(other).contains("%% appendAMLToSpawnInWorld: AML error at offset 0: <ansi>"))
        XCTAssertFalse(output(main).contains("AML error"))
        XCTAssertFalse(world.spawnEnumerator().allObjects.compactMap { $0 as? RDAtlantisSpawn }
            .contains { $0.internalPath() == "Missing" }, "the error must not create the target spawn")
    }

    func testAppendErrorWithNoTargetOrEventSpawnFallsBackToTheMainSpawn() throws {
        let engine = try makeEngine(Self.script)
        let world = try makeWorld()

        let result = call(engine, "append('<bg>', 'Missing')", state(for: world))

        XCTAssertEqual(result?.first, "Error")
        let main = try XCTUnwrap(world.mainSpawn())
        XCTAssertTrue(output(main).contains("%% appendAMLToSpawnInWorld: AML error"))
    }

    func testAppendErrorWithoutAWorldStillThrows() throws {
        let engine = try makeEngine(Self.script)
        let state = AtlantisState(string: nil, inWorld: nil, for: nil)!
        state.setExtraData("No Such World \(UUID())", forKey: "world.name")

        XCTAssertEqual(call(engine, "append('<', 'Missing')", state),
                       ["Error", "appendAMLToSpawnInWorld: AML error at offset 0: < has no closing '>'. Write &lt; for a literal '<'."])
    }

    // MARK: - setStatusBarTextForSpawnInWorld

    func testStatusBarTextIsAML() throws {
        // #21: the documented escaping shows any text literally.
        let engine = try makeEngine(Self.script)
        let world = try makeWorld()
        let main = try XCTUnwrap(world.mainSpawn())
        let path = try XCTUnwrap(main.viewPath())

        for (text, shown) in [("A &lt; B", "A < B"), ("<b>status</b>", "status"),
                              ("&lt;b>R&amp;D &amp;lt; 5&lt;/b>", "<b>R&D &lt; 5</b>")] {
            XCTAssertEqual(call(engine, "status('\(text)', '\(path)')", state(for: world)), ["returned"])
            XCTAssertEqual(main.statusBarUserText(), shown)
        }
    }

    func testStatusBarShowsLineBreaksAsSpaces() throws {
        // #42: the bar has one line and hides anything after a line break.
        let engine = try makeEngine(Self.script)
        let world = try makeWorld()
        let main = try XCTUnwrap(world.mainSpawn())
        let path = try XCTUnwrap(main.viewPath())

        for text in ["HP 10<br/>MP 5", "HP 10\\nMP 5", "HP 10\\rMP 5"] {
            XCTAssertEqual(call(engine, "status('\(text)', '\(path)')", state(for: world)), ["returned"])
            XCTAssertEqual(main.statusBarUserText(), "HP 10 MP 5", text)
        }
    }

    func testStatusBarErrorLeavesTheStatusUnchanged() throws {
        let engine = try makeEngine(Self.script)
        let world = try makeWorld()
        let main = try XCTUnwrap(world.mainSpawn())
        let path = try XCTUnwrap(main.viewPath())

        XCTAssertEqual(call(engine, "status('<b>ready</b>', '\(path)')", state(for: world)), ["returned"])
        XCTAssertEqual(main.statusBarUserText(), "ready")

        let result = call(engine, "status('broken <ansi_bg red>', '\(path)')", state(for: world))

        XCTAssertEqual(result, ["Error", "setStatusBarTextForSpawnInWorld: AML error at offset 7: "
            + "<ansi_bg red> needs a whole-number palette index from -1 to 15."])
        XCTAssertEqual(main.statusBarUserText(), "ready")
        XCTAssertTrue(output(main).contains("%% setStatusBarTextForSpawnInWorld: AML error at offset 7"))
    }

    // MARK: - replaceEventLineInSession

    func testReplaceErrorLeavesTheEventLineUnchanged() throws {
        let engine = try makeEngine(Self.script)
        let world = try makeWorld()
        let other = try XCTUnwrap(world.spawn(forPath: "Other", withPreferences: nil))
        let session = "aml-test-\(UUID().uuidString)"
        let eventState = try XCTUnwrap(AtlantisState(
            string: NSMutableAttributedString(string: "original\n"), inWorld: world, for: other))
        try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController).add(eventState, forSession: session)
        sessions.append(session)

        let result = call(engine, "replace('changed <color>\\n', '\(session)')", state(for: world))

        XCTAssertEqual(result, ["Error", "replaceEventLineInSession: AML error at offset 8: "
            + "<color> needs -1 or a six-digit hex color such as #FF8000."])
        XCTAssertEqual(eventState.stringData()?.string, "original\n")
        XCTAssertTrue(output(other).contains("%% replaceEventLineInSession: AML error at offset 8"))

        XCTAssertEqual(call(engine, "replace('<b>changed</b>\\n', '\(session)')", state(for: world)), ["returned"])
        XCTAssertEqual(eventState.stringData()?.string, "changed\n")
    }
}
