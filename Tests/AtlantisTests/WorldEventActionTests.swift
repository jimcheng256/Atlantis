import AppKit
import XCTest
@testable import Atlantis

/// Checks each action offered for world events, set up through the World
/// Events editor and triggered by lines or state changes from a loopback
/// fixture. Expected behavior follows Documentation/Developers/EventActions.md.
/// Known bugs are marked as expected failures that cite their issue, and
/// actions that throw are skipped before the trigger so they can't crash the
/// test host.
///
/// Not covered: Beep, Dock: Request User Attention, Speech, Play Sound and
/// Display Notification have no result a hosted test can read without
/// playing sound or posting to Notification Center (AtlantisNotificationsTests
/// covers the notification), and Close Current Spawn acts on the focused
/// spawn rather than the event's.
@MainActor
final class WorldEventActionTests: WorldEventFunctionalTestCase {

    private func count(_ marker: String) -> Int {
        sentLines().filter { $0 == marker }.count
    }

    private func spawn(_ path: String, in world: RDAtlantisWorldInstance) throws -> RDAtlantisSpawn {
        try XCTUnwrap(world.spawn(forPath: path, withPreferences: nil), path)
    }

    private func basePath(of world: RDAtlantisWorldInstance) throws -> String {
        try XCTUnwrap(world.mainSpawn().viewPath())
    }

    // MARK: - Connection

    func testSendTextExpandsVariables() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^(\w+) pages: (.*)$"#, type: RDPatternRegexp, in: session)
        try addSendText("page %{regexp.1}=got it;think %{regexp.2}", in: session)
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("Alice pages: hello there")
        try await barrier()

        XCTAssertTrue(sentLines().contains("page Alice=got it;think hello there"), "a new action doesn't split: \(sentText())")
    }

    func testSendTextSplitCheckboxControlsSplitting() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("split", in: session)
        let action = try addSendText("think one;think two", in: session)
        let toggle = try XCTUnwrap(checkbox(titled: "Split into multiple lines on semicolon", in: action.actionConfigurationView()))
        try addBarrierEvent(in: session)

        // #93: the checkbox used to show checked and do nothing.
        XCTAssertEqual(toggle.state, .off, "a new action doesn't split, so the checkbox should be clear")
        toggle.performClick(nil)
        XCTAssertEqual(toggle.state, .on)
        commit(session)
        let world = try await openWorld(preferences)

        send("split this")
        try await barrier()

        XCTAssertTrue(sentLines().contains("think one"), sentText())
        XCTAssertTrue(sentLines().contains("think two"), sentText())
        XCTAssertFalse(output(world).contains("Send Text sent a semicolon"), "typed semicolons don't warn")
    }

    func testSendTextSplitsOnlyTheTypedText() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^(\w+) pages: (.*)$"#, type: RDPatternRegexp, in: session)
        let action = try addSendText("page %{regexp.1}=Got: %{regexp.2};think %{regexp.1} done", in: session)
        try setChecked(true, in: "rdSplitLineToggle", of: action)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        // #107: semicolons in server text used to split it into commands.
        send("Mallory pages: hi;drop all")
        send("Bob pages: plain")
        try await barrier()

        let lines = sentLines()
        XCTAssertTrue(lines.contains("page Mallory=Got: hi;drop all"), sentText())
        XCTAssertTrue(lines.contains("think Mallory done"), sentText())
        XCTAssertFalse(lines.contains("drop all"), sentText())
        XCTAssertFalse(lines.contains("page Mallory=Got: hi"), sentText())
        XCTAssertTrue(lines.contains("page Bob=Got: plain"), sentText())
        XCTAssertTrue(lines.contains("think Bob done"), sentText())
        XCTAssertTrue(output(world).contains("a semicolon from the value of regexp.2 as part of one line"), output(world))
    }

    func testSendTextWarnsOnceAboutASemicolonFromAVariable() async throws {
        let name = "send-split-\(UUID().uuidString)"
        defer { clearTemporaryVariable(name) }
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^login (\w+)$"#, type: RDPatternRegexp, in: session)
        try addSetTemporaryVariable(name, to: "connect %{regexp.1};look", in: session)
        let action = try addSendText("%{temp.\(name)};think %{regexp.1} done", in: session)
        try setChecked(true, in: "rdSplitLineToggle", of: action)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)
        let warning = "Send Text sent a semicolon from the value of temp.\(name) as part of one line."

        send("login Ada")
        send("login Bea")
        try await barrier()

        let lines = sentLines()
        XCTAssertTrue(lines.contains("connect Ada;look"), sentText())
        XCTAssertTrue(lines.contains("think Ada done"), sentText())
        XCTAssertTrue(lines.contains("connect Bea;look"), sentText())
        XCTAssertFalse(lines.contains("look"), sentText())
        XCTAssertEqual(output(world).components(separatedBy: warning).count - 1, 1, output(world))
    }

    func testDisconnectAndReconnectActOnTheEventWorld() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("drop me", in: session)
        try addAction("Connection: Disconnect", in: session)
        try addEvent(in: session)
        try addCondition("World: Has Just Disconnected", in: session)
        try addAction("Connection: Reconnect", in: session)
        commit(session)
        let world = try await openWorld(preferences)
        let fixture = try XCTUnwrap(self.fixture)

        send("drop me")
        try await waitFor("reconnection", timeout: .seconds(8)) {
            fixture.connections.count == 2 && world.isConnected()
        }
        XCTAssertTrue(fixture.closed.contains(0) || fixture.connections.count == 2)
    }

    func testDisconnectAllWorldsAndReconnectAllWorlds() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("drop all", in: session)
        try addAction("Connection: Disconnect All Worlds", in: session)
        commit(session)
        let world = try await openWorld(preferences)

        let otherPreferences = try await makeWorldPreferences()
        let otherSession = try openEventEditor(for: otherPreferences)
        try addEvent(in: otherSession)
        try addCondition("World: Has Just Disconnected", in: otherSession)
        try addSetTemporaryVariable("\(testID)other", to: "%{event.detail}", in: otherSession)
        try addEvent(in: otherSession)
        try addTextMatch("back", in: otherSession)
        try addAction("Connection: Reconnect All Worlds", in: otherSession)
        commit(otherSession)
        let other = try await openWorld(otherPreferences)
        let fixture = try XCTUnwrap(self.fixture)

        fixture.send(Data("drop all\r\n".utf8), to: 0)
        try await waitFor("both disconnected") { !world.isConnected() && !other.isConnected() }
        XCTAssertNotNil(temporaryVariable("\(testID)other"), "the other world saw its disconnect")

        // Reconnect All from an event needs a connected world to fire in, so
        // reconnect the other world by hand and let its event reconnect the first.
        try await connect(other)
        send("back")
        try await waitFor("first world reconnected") { world.isConnected() }
    }

    // MARK: - Line actions

    func testGagFromScreenHidesTheLineButLaterEventsStillRun() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("spam", in: session)
        try addAction("Text: Gag Line from Screen", in: session)
        try addEvent(in: session)
        try addTextMatch("spam", in: session)
        try addSendText("saw spam", in: session)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("buy spam now")
        send("normal line")
        try await barrier()

        let text = output(world)
        XCTAssertFalse(text.contains("buy spam now"), text)
        XCTAssertTrue(text.contains("normal line"), text)
        XCTAssertEqual(count("saw spam"), 1)
    }

    func testHighlightColorsTheMatchedText() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("dragon", type: RDPatternRegexp, in: session)
        let highlight = try addAction("Text: Highlight Last Matched", in: session)
        try setChecked(true, in: "rdFgColorActive", of: highlight)
        try setColor(.systemRed, in: "rdFgColorPicker", of: highlight)
        try setChecked(true, in: "rdBgColorActive", of: highlight)
        try setColor(.systemBlue, in: "rdBgColorPicker", of: highlight)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("A dragon and another dragon appear.")
        try await barrier()

        let view = world.mainSpawn().controller.outputView
        view.commit()
        let storage = try XCTUnwrap(view.textStorage)
        let range = (storage.string as NSString).range(of: "A dragon and another dragon appear.")
        XCTAssertNotEqual(range.location, NSNotFound, storage.string)
        let first = (storage.string as NSString).range(of: "dragon", range: range)
        let gap = NSRange(location: first.location + first.length, length: 5)
        func foreground(_ location: Int) -> NSColor? {
            storage.attribute(.foregroundColor, at: location, effectiveRange: nil) as? NSColor
        }
        func background(_ location: Int) -> NSColor? {
            storage.attribute(.backgroundColor, at: location, effectiveRange: nil) as? NSColor
        }
        XCTAssertEqual(foreground(first.location), .systemRed)
        XCTAssertEqual(background(first.location), .systemBlue)
        XCTAssertNotEqual(foreground(gap.location), .systemRed, "only the regex matches are colored")
        let second = (storage.string as NSString).range(of: "dragon", range: NSRange(location: gap.location, length: range.location + range.length - gap.location))
        XCTAssertEqual(foreground(second.location), .systemRed, "every match is colored")
    }

    func testReplaceRegexRegisterReplacesTheGroup() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^(\w+) says, "(.*)"$"#, type: RDPatternRegexp, in: session)
        let substitute = try addAction("Text: Replace Regexp Register With", in: session)
        try setText("2", in: "rdRegisterField", of: substitute)
        try setText("[redacted]", in: "rdSubstitutionField", of: substitute)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send(#"Bob says, "secret""#)
        try await barrier()

        let text = output(world)
        XCTAssertTrue(text.contains(#"Bob says, "[redacted]""#), text)
        XCTAssertFalse(text.contains("secret"), text)
    }

    func testTwoRegexReplacementsInOneEvent() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^(\w+) says, "(.*)"$"#, type: RDPatternRegexp, in: session)
        let first = try addAction("Text: Replace Regexp Register With", in: session)
        try setText("1", in: "rdRegisterField", of: first)
        try setText("Someone Else", in: "rdSubstitutionField", of: first)
        let second = try addAction("Text: Replace Regexp Register With", in: session)
        try setText("2", in: "rdRegisterField", of: second)
        try setText("[redacted]", in: "rdSubstitutionField", of: second)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send(#"Bob says, "hi""#)
        try await barrier()

        XCTExpectFailure("#51: the second replacement uses offsets from before the first")
        XCTAssertTrue(output(world).contains(#"Someone Else says, "[redacted]""#), output(world))
    }

    func testReplaceRegexRegisterWithAnUnsetReplacement() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^(\w+) waves"#, type: RDPatternRegexp, in: session)
        let substitute = try addAction("Text: Replace Regexp Register With", in: session)
        try setText("1", in: "rdRegisterField", of: substitute)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("Bob waves")
        try await barrier()

        // #82: a new action's blank replacement deletes the register.
        XCTAssertTrue(output(world).contains(" waves"), output(world))
        XCTAssertFalse(output(world).contains("Bob"), output(world))
    }

    func testCopyAndMoveToSpawn() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("loot", in: session)
        let copy = try addAction("Text: Copy or Move to Spawn", in: session)
        try choose("Copy", in: "rdCopyTextButton", of: copy)
        try setText("Loot", in: "rdSpawnPathField", of: copy)
        try addEvent(in: session)
        try addTextMatch("tell", in: session)
        let move = try addAction("Text: Copy or Move to Spawn", in: session)
        try choose("Move", in: "rdCopyTextButton", of: move)
        try setText("Tells", in: "rdSpawnPathField", of: move)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("You get loot.")
        send("Alice tells you hi.")
        try await barrier()

        let main = output(world)
        let loot = output(of: try spawn("Loot", in: world))
        let tells = output(of: try spawn("Tells", in: world))
        XCTAssertTrue(main.contains("You get loot."), "copy keeps the line: \(main)")
        XCTAssertTrue(loot.contains("You get loot."), loot)
        XCTAssertFalse(main.contains("Alice tells you hi."), "move removes the line: \(main)")
        XCTAssertTrue(tells.contains("Alice tells you hi."), tells)
    }

    func testCopyAndMoveToSpawnInOneEventKeepEachChoice() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("both", in: session)
        let copy = try addAction("Text: Copy or Move to Spawn", in: session)
        try choose("Copy", in: "rdCopyTextButton", of: copy)
        try setText("CopyHere", in: "rdSpawnPathField", of: copy)
        let move = try addAction("Text: Copy or Move to Spawn", in: session)
        try choose("Move", in: "rdCopyTextButton", of: move)
        try setText("MoveHere", in: "rdSpawnPathField", of: move)
        let copyAgain = try addAction("Text: Copy or Move to Spawn", in: session)
        try choose("Copy", in: "rdCopyTextButton", of: copyAgain)
        try setText("CopyAgain", in: "rdSpawnPathField", of: copyAgain)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("both ways")
        try await barrier()

        // A move should take the line out of its original spawn even when a
        // later action copies it.
        XCTExpectFailure("#50: the last action's copy-or-move choice applies to every target")
        XCTAssertFalse(output(world).contains("both ways"), output(world))
    }

    func testCopyToSpawnWithAnEmptyDestinationKeepsOneCopyInTheMainSpawn() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("nowhere", in: session)
        let copy = try addAction("Text: Copy or Move to Spawn", in: session)
        try choose("Copy", in: "rdCopyTextButton", of: copy)
        try setText("", in: "rdSpawnPathField", of: copy)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)
        let spawnsBefore = world.countOpenSpawns()

        send("going nowhere")
        try await barrier()

        let main = output(world)
        // #97: an empty destination is the main spawn, which already has the line.
        XCTAssertEqual(main.components(separatedBy: "going nowhere").count - 1, 1, main)
        XCTAssertEqual(world.countOpenSpawns(), spawnsBefore, "no spawn is created for an empty destination")
    }

    func testNewCopyOrMoveToSpawnDefaultsToCopy() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        let action = try addAction("Text: Copy or Move to Spawn", in: session)
        let button: NSPopUpButton = try control("rdCopyTextButton", of: action)

        XCTAssertEqual(button.titleOfSelectedItem, "Copy")
        XCTAssertEqual((action.value(forKey: "rdCopyText") as? NSNumber)?.boolValue, true)
    }

    func testDoNotTriggerActivityNotice() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("loud", in: session)
        let loud = try addAction("Text: Copy or Move to Spawn", in: session)
        try choose("Move", in: "rdCopyTextButton", of: loud)
        try setText("Loud", in: "rdSpawnPathField", of: loud)
        try addEvent(in: session)
        try addTextMatch("quiet", in: session)
        try addAction("Text: Do Not Trigger Activity Notice", in: session)
        let quiet = try addAction("Text: Copy or Move to Spawn", in: session)
        try choose("Move", in: "rdCopyTextButton", of: quiet)
        try setText("Quiet", in: "rdSpawnPathField", of: quiet)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("a loud line")
        send("a quiet line")
        try await barrier()

        let loudSpawn = try spawn("Loud", in: world)
        let quietSpawn = try spawn("Quiet", in: world)
        XCTAssertTrue(output(of: quietSpawn).contains("a quiet line"))
        XCTAssertTrue(RDSpawnViewManager().hasActivitySelf(loudSpawn), "an ordinary line marks activity")
        XCTAssertFalse(RDSpawnViewManager().hasActivitySelf(quietSpawn))
    }

    // MARK: - Spawns

    func testDisplayStatusTextResolvesItsTarget() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("status", in: session)
        let defaultTarget = try addAction("Spawn: Display Status Text", in: session)
        let targetField: NSTextField = try control("rdActualTargetSpawn", of: defaultTarget)
        XCTAssertEqual(targetField.stringValue, "%{event.spawn}", "new actions target the event's spawn")
        try setText("default target", in: "rdActualText", of: defaultTarget)
        let relative = try addAction("Spawn: Display Status Text", in: session)
        try setText("relative target", in: "rdActualText", of: relative)
        try setText("Side", in: "rdActualTargetSpawn", of: relative)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)
        let side = try spawn("Side", in: world)

        send("status please")
        try await barrier()

        XCTAssertTrue(output(world).contains("default target"), output(world))
        XCTAssertTrue(output(of: side).contains("relative target"), output(of: side))
        XCTAssertFalse(output(world).contains("relative target"), output(world))
    }

    func testDeleteAllScrollbackClearsTheTarget() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("clear main", in: session)
        try addAction("Spawn: Delete all Scrollback", in: session)
        commit(session)
        let world = try await openWorld(preferences)
        let full = try spawn("Full", in: world)
        let relative = try spawn("Relative", in: world)
        full.appendString(NSAttributedString(string: "full scrollback\n"))
        relative.appendString(NSAttributedString(string: "relative scrollback\n"))

        let second = try openEventEditor(for: preferences)
        try addEvent(in: second)
        try addTextMatch("clear others", in: second)
        let byFullPath = try addAction("Spawn: Delete all Scrollback", in: second)
        try setText("\(try basePath(of: world)):Full", in: "rdActualTargetSpawn", of: byFullPath)
        let byName = try addAction("Spawn: Delete all Scrollback", in: second)
        try setText("Relative", in: "rdActualTargetSpawn", of: byName)
        try addBarrierEvent(in: second)
        commit(second)

        send("old line")
        send("clear main")
        try await barrier()
        XCTAssertFalse(output(world).contains("old line"), "the default target is the event's spawn")

        send("clear others")
        try await barrier()
        XCTAssertFalse(output(of: full).contains("full scrollback"), "a full path clears its spawn")
        XCTExpectFailure("#49: a spawn name without the world prefix never resolves")
        XCTAssertFalse(output(of: relative).contains("relative scrollback"))
    }

    func testFocusOnSpecificSpawn() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("focus", in: session)
        let focus = try addAction("Spawn: Focus on Specific Spawn", in: session)
        try setText("Target", in: "rdActualText", of: focus)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)
        let target = try spawn("Target", in: world)
        RDSpawnViewManager().selectView(world.mainSpawn())

        send("focus please")
        try await barrier()

        XCTAssertTrue(RDSpawnViewManager().currentFocusedView() as AnyObject? === target)
    }

    func testSetSpawnPrefix() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^prefix (\w+)"#, type: RDPatternRegexp, in: session)
        let prefix = try addAction("Spawn: Set Spawn Prefix", in: session)
        try setText("Chat", in: "rdSpawnPathField", of: prefix)
        try setText("+%{regexp.1} ", in: "rdSpawnPrefixField", of: prefix)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)
        let chat = try spawn("Chat", in: world)

        send("prefix public")
        try await barrier()

        XCTAssertEqual(chat.prefix(), "+public ")
    }

    // MARK: - Logs

    @discardableResult
    private func addOpenLog(file: URL, typeTitle: String?, in session: EventEditorSession) throws -> BaseAction {
        let action = try addAction("Log: Open Specific Logfile", in: session)
        if let typeTitle {
            try choose(typeTitle, in: "rdLogTypes", of: action)
        }
        try setText(file.path, in: "rdFilename", of: action)
        return action
    }

    func testOpenLogWritesLaterLinesAndCloseLogsStopsIt() async throws {
        let file = try makeTemporaryDirectory().appendingPathComponent("world.txt")
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("start log", in: session)
        try addOpenLog(file: file, typeTitle: "Plain Text", in: session)
        try addEvent(in: session)
        try addTextMatch("check logs", in: session)
        try addCondition("World: Has Open Logs", in: session)
        try addSendText("has logs", in: session)
        try addEvent(in: session)
        try addTextMatch("secret", in: session)
        try addAction("Text: Gag Line from Logs", in: session)
        try addEvent(in: session)
        try addTextMatch("stop log", in: session)
        try addAction("Log: Close All Logs in World", in: session)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("before the log")
        send("check logs")
        send("start log")
        send("logged line")
        send("a secret line")
        send("check logs")
        send("stop log")
        send("after the log")
        try await barrier()

        XCTAssertEqual(count("has logs"), 1, sentText())
        XCTAssertTrue(world.logfiles()?.isEmpty ?? true)
        let log = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(log.contains("logged line"), log)
        XCTAssertFalse(log.contains("before the log"), log)
        XCTAssertFalse(log.contains("a secret line"), "gagged from logs: \(log)")
        XCTAssertFalse(log.contains("after the log"), log)
        XCTAssertTrue(output(world).contains("a secret line"), "still shown on screen")
    }

    func testNewOpenLogUsesTheLogTypeItShows() async throws {
        let file = try makeTemporaryDirectory().appendingPathComponent("default.txt")
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("start log", in: session)
        let action = try addOpenLog(file: file, typeTitle: nil, in: session)
        let types: NSPopUpButton = try control("rdLogTypes", of: action)
        XCTAssertNotNil(types.titleOfSelectedItem, "the editor shows a log type")
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("start log")
        send("logged line")
        try await barrier()

        XCTAssertEqual(world.logfiles()?.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testOpenLogForSpawnWritesThatSpawnsScrollback() async throws {
        let file = try makeTemporaryDirectory().appendingPathComponent("spawn.txt")
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("start log", in: session)
        let action = try addOpenLog(file: file, typeTitle: "Plain Text", in: session)
        try setChecked(true, in: "rdSpawnEnabled", of: action)
        try setText("Logged", in: "rdSpawnTextfield", of: action)
        try setChecked(true, in: "rdLogScrollback", of: action)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)
        let logged = try spawn("Logged", in: world)
        logged.appendString(NSAttributedString(string: "logged spawn history\n"))

        send("main spawn history")
        send("start log")
        try await barrier()

        let log = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(log.contains("logged spawn history"), log)
        XCTAssertFalse(log.contains("main spawn history"), log)
    }

    func testOpenLogExpandsItsSpawnPath() async throws {
        let directory = try makeTemporaryDirectory()
        let full = directory.appendingPathComponent("full.txt")
        let main = directory.appendingPathComponent("main.txt")
        let variable = "\(testID)spawn"
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("start log", in: session)
        try addSetTemporaryVariable(variable, to: "Logged", in: session)
        for (file, path) in [(full, "%{world.name}:%{temp.\(variable)}"), (main, "%{event.spawn}")] {
            let action = try addOpenLog(file: file, typeTitle: "Plain Text", in: session)
            try setChecked(true, in: "rdSpawnEnabled", of: action)
            try setText(path, in: "rdSpawnTextfield", of: action)
            try setChecked(true, in: "rdLogScrollback", of: action)
        }
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)
        let logged = try spawn("Logged", in: world)
        logged.appendString(NSAttributedString(string: "logged spawn history\n"))

        send("main spawn history")
        try await barrier()
        // Scrollback holds only text the output view has committed.
        XCTAssertTrue(output(world).contains("main spawn history"), output(world))
        send("start log")
        send("main spawn later")
        try await barrier()

        let logs = try XCTUnwrap(world.logfiles() as? [RDLogType])
        XCTAssertEqual(logs.map { $0.spawnPath() }, ["Logged", ""])
        let fullText = try String(contentsOf: full, encoding: .utf8)
        XCTAssertTrue(fullText.contains("logged spawn history"), fullText)
        XCTAssertFalse(fullText.contains("main spawn"), fullText)
        let mainText = try String(contentsOf: main, encoding: .utf8)
        XCTAssertTrue(mainText.contains("main spawn history"), mainText)
        XCTAssertTrue(mainText.contains("main spawn later"), mainText)
        XCTAssertFalse(mainText.contains("logged spawn history"), mainText)
    }

    func testOpenLogKeepsATypedSpawnNamedLikeItsWorld() async throws {
        // Only a path from a variable can start with the world's own (#52).
        let file = try makeTemporaryDirectory().appendingPathComponent("same.txt")
        let preferences = try await makeWorldPreferences()
        let name = try XCTUnwrap(preferences.preference(forKey: "atlantis.world.name", withCharacter: nil) as? String)
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("start log", in: session)
        let action = try addOpenLog(file: file, typeTitle: "Plain Text", in: session)
        try setChecked(true, in: "rdSpawnEnabled", of: action)
        try setText(name, in: "rdSpawnTextfield", of: action)
        try setChecked(true, in: "rdLogScrollback", of: action)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)
        XCTAssertEqual(world.basePath(), name)
        let same = try spawn(name, in: world)
        same.appendString(NSAttributedString(string: "same name history\n"))

        send("main spawn history")
        try await barrier()
        send("start log")
        try await barrier()

        XCTAssertEqual((world.logfiles() as? [RDLogType])?.map { $0.spawnPath() }, [name])
        let log = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(log.contains("same name history"), log)
        XCTAssertFalse(log.contains("main spawn"), log)
    }

    func testUncheckingForSpawnLogsTheWholeWorld() async throws {
        let file = try makeTemporaryDirectory().appendingPathComponent("unchecked.txt")
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("start log", in: session)
        let action = try addOpenLog(file: file, typeTitle: "Plain Text", in: session)
        try setChecked(true, in: "rdSpawnEnabled", of: action)
        try setText("Elsewhere", in: "rdSpawnTextfield", of: action)
        try setChecked(false, in: "rdSpawnEnabled", of: action)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("start log")
        send("main spawn line")
        try await barrier()

        // #94: the typed path used to be kept when the field was disabled.
        let logs = try XCTUnwrap(world.logfiles() as? [RDLogType])
        XCTAssertEqual(logs.count, 1)
        XCTAssertNil(logs.first?.spawnPath(), "with For spawn unchecked, the log isn't limited to a spawn")
        let log = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        XCTAssertTrue(log.contains("main spawn line"), "with For spawn unchecked, the log covers the world: \(log)")
    }

    // MARK: - Scripts and variables

    func testSetVariableInEachScope() async throws {
        let name = "\(testID)var"
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^set (\w+)"#, type: RDPatternRegexp, in: session)
        for scope in ["temp.", "worldtemp.", "userconf."] {
            let action = try addAction("Script: Set variable.", in: session)
            try choose(scope, in: "rdVariableTypeField", of: action)
            try setText(name, in: "rdVariableNameField", of: action)
            try setText("%{regexp.1}-\(scope)", in: "rdVariableValueField", of: action)
        }
        try addEvent(in: session)
        try addTextMatch("report", in: session)
        try addSendText("seen %{worldtemp.\(name)} %{userconf.\(name)}", in: session)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("set value")
        send("report")
        try await barrier()

        XCTAssertEqual(temporaryVariable(name), "value-temp.")
        XCTAssertEqual(world.baseStateInfo()?["worldtemp.\(name)"] as? String, "value-worldtemp.")
        let userconf = preferences.preference(forKey: "atlantis.userconf", withCharacter: nil) as? [String: String]
        XCTAssertEqual(userconf?[name], "value-userconf.")
        XCTAssertTrue(sentLines().contains("seen value-worldtemp. value-userconf."), sentText())
    }

    func testSetVariableWithAnUnsetNameOrValue() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("set nothing", in: session)
        let unnamed = try addAction("Script: Set variable.", in: session)
        try setText("value", in: "rdVariableValueField", of: unnamed)
        let unvalued = try addAction("Script: Set variable.", in: session)
        try setText("\(testID)empty", in: "rdVariableNameField", of: unvalued)
        try addSendText("after set", in: session)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("set nothing")
        send("set nothing")
        try await barrier()

        // #81: the unnamed action warns once, and the rest of the event runs.
        let warnings = output(world).components(separatedBy: "%% Set variable skipped").count - 1
        XCTAssertEqual(warnings, 1, output(world))
        XCTAssertEqual(temporaryVariable("\(testID)empty"), "")
        XCTAssertEqual(sentLines().filter { $0 == "after set" }.count, 2, sentText())
    }

    func testNewScriptActionDefaultsToALanguageThatRuns() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("script", in: session)
        let action = try addAction("Script: Execute script function.", in: session)
        let popup: NSPopUpButton = try control("rdScriptLanguages", of: action)
        try setText(#"ScriptBridge.setTemporaryVariableForKey("ran", "\#(testID)script")"#, in: "rdActualText", of: action)
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        send("script please")
        try await barrier()

        // Perl and Lua are listed too, but their engines are stubs (#95).
        XCTAssertEqual(popup.titleOfSelectedItem, "JavaScript", "languages offered: \(popup.itemTitles)")
        XCTAssertEqual(temporaryVariable("\(testID)script"), "ran")
    }

    func testScriptActionStillExpandsVariablesAndWarnsOnce() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^expand (\w+)$"#, type: RDPatternRegexp, in: session)
        let action = try addAction("Script: Execute script function.", in: session)
        try choose("JavaScript", in: "rdScriptLanguages", of: action)
        try setText(#"ScriptBridge.setTemporaryVariableForKey("%{regexp.1}", "\#(testID)expanded")"#, in: "rdActualText", of: action)
        try addBarrierEvent(in: session)
        commit(session)
        let world = try await openWorld(preferences)

        send("expand Ada")
        send("expand Bea")
        try await barrier()

        // #24: expansion is kept; the first run explains the risk.
        XCTAssertEqual(temporaryVariable("\(testID)expanded"), "Bea")
        let warning = "uses %{...} variables. Atlantis pastes their values into the script's code without escaping"
        XCTAssertEqual(output(world).components(separatedBy: warning).count - 1, 1, output(world))
        XCTAssertTrue(output(world).contains(#"for example AtlantisState["regexp.1"]"#), output(world))
    }

    // MARK: - Application and world

    func testShowNotepadOpensTheWorldNotes() async throws {
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch("notes", in: session)
        try addAction("World: Show Notepad", in: session)
        try addBarrierEvent(in: session)
        commit(session)
        let before = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        let world = try await openWorld(preferences)
        let afterOpen = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))

        send("notes please")
        try await barrier()

        // The notepad is a view in the world's window, focused when shown.
        _ = (before, afterOpen)
        let notes = try XCTUnwrap(world.value(forKey: "rdWorldNotes") as? NSObject, "the notepad was created")
        XCTAssertTrue(RDSpawnViewManager().currentFocusedView() as AnyObject? === notes)
    }
}
