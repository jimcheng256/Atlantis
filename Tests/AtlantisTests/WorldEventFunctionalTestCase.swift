import AppKit
import XCTest
@testable import Atlantis

/// Shared support for functional tests that set up world events through the
/// World Events editor and trigger them from a loopback fixture.
///
/// The helpers drive the editor's own controls: the add-event button, the
/// enable checkbox, the Add Condition and Add Action menus, and each
/// condition's or action's configuration view. Text fields commit when they
/// post their end-editing notification, as they do when the user tabs out.
///
/// Subclasses connect real worlds, so they run only under the smoke runner's
/// disposable profile. See Documentation/Testing.md.
@MainActor
class WorldEventFunctionalTestCase: XCTestCase {
    struct Timeout: Error, CustomStringConvertible {
        let description: String
    }

    /// A World Events tab open in a window, with its shared event editor.
    @MainActor
    struct EventEditorSession {
        let tab: WorldEventEditor
        let editor: EventEditor
        let table: NSTableView
        let preferences: RDAtlantisWorldPreferences

        var events: EventCollection {
            get throws { try XCTUnwrap(editor.value(forKey: "rdEventData") as? EventCollection) }
        }

        /// The event selected in the table, which the add menus act on.
        var selectedEvent: EventDataProtocol {
            get throws {
                let row = table.selectedRow
                let events = try XCTUnwrap(try self.events.events())
                XCTAssertTrue(row >= 0 && row < events.count, "an event is selected")
                return try XCTUnwrap(events[row] as? EventDataProtocol)
            }
        }
    }

    private(set) var fixture: LoopbackFixture?
    private var worlds: [RDAtlantisWorldInstance] = []
    private var editorWindows: [NSWindow] = []
    private var editorTabs: [WorldEventEditor] = []
    private var temporaryDirectories: [URL] = []
    private var barrierCount = 0

    /// A prefix unique to this test, for temporary variables and markers.
    let testID = "wev\(UUID().uuidString.prefix(8).lowercased())"

    override func setUp() async throws {
        try await super.setUp()
        try XCTSkipUnless(
            RDAtlantisHasProfile() && ProcessInfo.processInfo.environment["ATLANTIS_SMOKE_PROFILE"] != nil,
            "Run with Tests/Smoke/run.py and a disposable profile"
        )
    }

    override func tearDown() async throws {
        for world in worlds.reversed() {
            closeWorld(world)
        }
        worlds.removeAll()
        for window in editorWindows {
            window.contentView = nil
            window.close()
        }
        editorWindows.removeAll()
        editorTabs.removeAll()
        fixture?.stop()
        fixture = nil
        if let variables = temporaryVariableStore() {
            for case let key as String in variables.allKeys where key.hasPrefix(testID) {
                variables.removeObject(forKey: key)
            }
        }
        for directory in temporaryDirectories {
            try? FileManager.default.removeItem(at: directory)
        }
        temporaryDirectories.removeAll()
        try await super.tearDown()
    }

    // MARK: - Waiting

    func waitFor(_ description: String, timeout: Duration = .seconds(5), condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            guard ContinuousClock.now < deadline else {
                throw Timeout(description: "Timed out waiting for \(description)")
            }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    func pause(_ duration: Duration) async throws {
        try await Task.sleep(for: duration)
    }

    // MARK: - Editor

    /// Opens the World Events tab for `preferences` in a window.
    func openEventEditor(for preferences: RDAtlantisWorldPreferences) throws -> EventEditorSession {
        let tab = try XCTUnwrap(WorldEventEditor(world: preferences, forCharacter: nil))
        editorTabs.append(tab)
        let view = try XCTUnwrap(tab.configTabView())
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let editor = try XCTUnwrap(table.dataSource as? EventEditor)
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        // Each zoom animation holds a thread, and tearDown closes every
        // window at once. Unfinished ones froze the app (#118).
        window.animationBehavior = .none
        window.contentView = view
        window.orderFront(nil)
        editorWindows.append(window)
        return EventEditorSession(tab: tab, editor: editor, table: table, preferences: preferences)
    }

    /// Adds an event with the add button and enables it with its checkbox.
    /// New world events start disabled and use "all" conditions.
    @discardableResult
    func addEvent(in session: EventEditorSession, enabled: Bool = true) throws -> EventDataProtocol {
        let before = try session.events.eventsCount()
        session.editor.addEvent(nil)
        XCTAssertEqual(try session.events.eventsCount(), before + 1)
        XCTAssertEqual(session.table.selectedRow, before, "the new event is selected")
        let event = try session.selectedEvent
        XCTAssertFalse(event.eventIsEnabled(), "new world events start disabled")
        if enabled {
            let active = try XCTUnwrap(session.table.tableColumns.first { $0.identifier.rawValue == "eventActive" })
            session.table.dataSource?.tableView?(session.table, setObjectValue: NSNumber(value: true), for: active, row: before)
            XCTAssertTrue(event.eventIsEnabled())
        }
        return event
    }

    /// Chooses `title` from a segmented add button's menu, as a click does.
    func pick(_ title: String, fromMenuOf button: NSSegmentedControl) throws {
        let item = try XCTUnwrap(button.menu(forSegment: 0)?.item(withTitle: title), "menu item \(title)")
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item), title)
    }

    func menuTitles(of button: NSSegmentedControl) -> [String] {
        button.menu(forSegment: 0)?.items.map(\.title).filter { !$0.isEmpty } ?? []
    }

    /// Adds a condition to the selected event from the Add Condition menu,
    /// loads its configuration view, and returns it.
    @discardableResult
    func addCondition(_ title: String, in session: EventEditorSession) throws -> BaseCondition {
        let button = try XCTUnwrap(session.editor.value(forKey: "rdAddConditionButton") as? NSSegmentedControl)
        let event = try session.selectedEvent
        let before = event.eventConditions()?.count ?? 0
        try pick(title, fromMenuOf: button)
        let conditions = try XCTUnwrap(event.eventConditions())
        XCTAssertEqual(conditions.count, before + 1, title)
        let condition = try XCTUnwrap(conditions.last as? BaseCondition)
        // Loads the configuration view, as the editor does when it shows the
        // condition. Conditions without settings have none.
        _ = condition.conditionConfigurationView()
        return condition
    }

    /// Adds an action to the selected event from the Add Action menu, loads
    /// its configuration view, and returns it.
    @discardableResult
    func addAction(_ title: String, in session: EventEditorSession) throws -> BaseAction {
        let button = try XCTUnwrap(session.editor.value(forKey: "rdAddActionButton") as? NSSegmentedControl)
        let event = try session.selectedEvent
        let before = event.eventActions()?.count ?? 0
        try pick(title, fromMenuOf: button)
        let actions = try XCTUnwrap(event.eventActions())
        XCTAssertEqual(actions.count, before + 1, title)
        let action = try XCTUnwrap(actions.last as? BaseAction)
        // Loads the configuration view, as the editor does when it shows the
        // action. Actions without settings have none.
        _ = action.actionConfigurationView()
        return action
    }

    /// Saves the tab's events to the world preferences, as closing the
    /// preferences window does.
    func commit(_ session: EventEditorSession) {
        session.tab.finalCommit()
    }

    // MARK: - Configuration controls

    func control<T>(_ key: String, of object: NSObject, as type: T.Type = T.self) throws -> T {
        try XCTUnwrap(object.value(forKey: key) as? T, "\(key) of \(Swift.type(of: object)) is a \(T.self)")
    }

    /// Types `value` into a text field or text view and ends editing.
    func setText(_ value: String, in key: String, of object: NSObject) throws {
        let target = try XCTUnwrap(object.value(forKey: key) as? NSObject, key)
        if let field = target as? NSTextField {
            field.stringValue = value
            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
            NotificationCenter.default.post(name: NSControl.textDidEndEditingNotification, object: field)
        } else if let view = target as? NSTextView {
            view.string = value
            NotificationCenter.default.post(name: NSText.didEndEditingNotification, object: view)
        } else {
            XCTFail("\(key) is not a text control")
        }
    }

    /// Chooses a pop-up item by title and sends its action.
    func choose(_ title: String, in key: String, of object: NSObject) throws {
        let popup: NSPopUpButton = try control(key, of: object)
        popup.selectItem(withTitle: title)
        XCTAssertEqual(popup.titleOfSelectedItem, title, "\(key) has \(title)")
        sendAction(of: popup)
    }

    /// Chooses a pop-up item by index and sends its action.
    func choose(index: Int, in key: String, of object: NSObject) throws {
        let popup: NSPopUpButton = try control(key, of: object)
        popup.selectItem(at: index)
        XCTAssertEqual(popup.indexOfSelectedItem, index, key)
        sendAction(of: popup)
    }

    func popupTitles(_ key: String, of object: NSObject) throws -> [String] {
        let popup: NSPopUpButton = try control(key, of: object)
        return popup.itemTitles
    }

    /// Sets a checkbox and sends its action, as a click does.
    func setChecked(_ on: Bool, in key: String, of object: NSObject) throws {
        let button: NSButton = try control(key, of: object)
        button.state = on ? .on : .off
        sendAction(of: button)
    }

    /// Sets a color well's color and sends its action.
    func setColor(_ color: NSColor, in key: String, of object: NSObject) throws {
        let well: NSColorWell = try control(key, of: object)
        well.color = color
        sendAction(of: well)
    }

    private func sendAction(of control: NSControl) {
        guard let action = control.action else {
            XCTFail("\(type(of: control)) has no action")
            return
        }
        XCTAssertTrue(NSApp.sendAction(action, to: control.target, from: control), "\(action)")
    }

    // MARK: - Common conditions and actions

    /// Adds "Text: Matches Pattern" and configures its type and pattern.
    @discardableResult
    func addTextMatch(_ pattern: String, type: Int = RDPatternContains, in session: EventEditorSession) throws -> BaseCondition {
        let condition = try addCondition("Text: Matches Pattern", in: session)
        try choose(index: type, in: "rdPatternType", of: condition)
        try setText(pattern, in: "rdActualText", of: condition)
        return condition
    }

    /// Adds "Connection: Send Text" with `text`.
    @discardableResult
    func addSendText(_ text: String, in session: EventEditorSession) throws -> BaseAction {
        let action = try addAction("Connection: Send Text", in: session)
        try setText(text, in: "rdActualText", of: action)
        return action
    }

    /// The checkbox titled `title` in a configuration view, found by title
    /// so a test can click it even when its outlet isn't connected.
    func checkbox(titled title: String, in view: NSView?) -> NSButton? {
        guard let view else { return nil }
        if let button = view as? NSButton, button.title == title { return button }
        for subview in view.subviews {
            if let button = checkbox(titled: title, in: subview) { return button }
        }
        return nil
    }

    /// Adds "Script: Set variable." in the global temporary scope.
    @discardableResult
    func addSetTemporaryVariable(_ name: String, to value: String, in session: EventEditorSession) throws -> BaseAction {
        let action = try addAction("Script: Set variable.", in: session)
        try setText(name, in: "rdVariableNameField", of: action)
        try setText(value, in: "rdVariableValueField", of: action)
        return action
    }

    /// Adds an event that answers a `barrier` line by sending an
    /// acknowledgement, so a test can tell that every earlier line was
    /// processed and every earlier send reached the fixture.
    func addBarrierEvent(in session: EventEditorSession) throws {
        try addEvent(in: session)
        try addTextMatch(#"^@@barrier (\d+)"#, type: RDPatternRegexp, in: session)
        try addSendText("@@ack %{regexp.1}", in: session)
    }

    /// Sends a barrier line and waits for its acknowledgement.
    func barrier() async throws {
        barrierCount += 1
        let ack = "@@ack \(barrierCount)"
        send("@@barrier \(barrierCount)")
        try await waitFor("barrier \(barrierCount)") { sentText().contains(ack) }
    }

    // MARK: - Worlds

    func startFixture() async throws -> LoopbackFixture {
        if let fixture { return fixture }
        let fixture = try LoopbackFixture()
        self.fixture = fixture
        try await waitFor("loopback listener") { (fixture.listener.port?.rawValue ?? 0) > 0 }
        return fixture
    }

    /// World preferences pointed at the loopback fixture.
    func makeWorldPreferences(name: String? = nil) async throws -> RDAtlantisWorldPreferences {
        let fixture = try await startFixture()
        let port = try XCTUnwrap(fixture.listener.port)
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name ?? "World event tests \(UUID())", forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference("127.0.0.1", forKey: "atlantis.world.host", withCharacter: nil)
        preferences.setPreference(Int(port.rawValue), forKey: "atlantis.world.port", withCharacter: nil)
        preferences.setPreference(String.Encoding.utf8.rawValue, forKey: "atlantis.encoding", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.text.linefeed", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        return preferences
    }

    /// Opens a world for `preferences`, and connects it unless told not to.
    func openWorld(_ preferences: RDAtlantisWorldPreferences, connect: Bool = true) async throws -> RDAtlantisWorldInstance {
        let name = try XCTUnwrap(preferences.preference(forKey: "atlantis.world.name", withCharacter: nil) as? String)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: name))
        worlds.append(world)
        if connect {
            try await self.connect(world)
        }
        return world
    }

    func connect(_ world: RDAtlantisWorldInstance) async throws {
        let fixture = try await startFixture()
        let before = fixture.connections.count
        world.connect()
        try await waitFor("connection") { fixture.connections.count > before && world.isConnected() }
    }

    func closeWorld(_ world: RDAtlantisWorldInstance) {
        guard worlds.contains(where: { $0 === world }) || world.mainSpawn() != nil else { return }
        world.disconnect()
        let window = world.mainSpawn()?.view()?.window
        let toolbar = window?.toolbar
        window?.toolbar = nil
        world.closeAndRemove()
        if window?.isVisible == true {
            window?.toolbar = toolbar
        }
        worlds.removeAll { $0 === world }
    }

    /// Sends `line` from the fixture's latest connection.
    func send(_ line: String) {
        guard let fixture, !fixture.connections.isEmpty else {
            XCTFail("no fixture connection")
            return
        }
        fixture.send(Data("\(line)\r\n".utf8), to: fixture.connections.count - 1)
    }

    /// Everything the worlds have sent to the fixture, over every connection.
    func sentText() -> String {
        guard let fixture else { return "" }
        return fixture.received.map { String(decoding: $0, as: UTF8.self) }.joined()
    }

    /// The lines the worlds have sent, without line endings.
    func sentLines() -> [String] {
        sentText().components(separatedBy: .newlines).filter { !$0.isEmpty }
    }

    func output(of spawn: RDAtlantisSpawn) -> String {
        let view = spawn.controller.outputView
        view.commit()
        return view.string
    }

    func output(_ world: RDAtlantisWorldInstance) -> String {
        output(of: world.mainSpawn())
    }

    func temporaryVariable(_ name: String) -> String? {
        RDPreferenceMainController()?.tempStateVars()?[name] as? String
    }

    /// The controller's own variable store. `tempStateVars()` bridges to a
    /// Swift copy, so removing from it would change nothing.
    private func temporaryVariableStore() -> NSMutableDictionary? {
        RDPreferenceMainController()?.value(forKey: "rdTempStateVars") as? NSMutableDictionary
    }

    func clearTemporaryVariable(_ name: String) {
        temporaryVariableStore()?.removeObject(forKey: name)
    }

    func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AtlantisWorldEventTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        temporaryDirectories.append(directory)
        return directory
    }
}
