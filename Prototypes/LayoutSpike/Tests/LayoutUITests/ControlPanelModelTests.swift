import AppKit
import LayoutModel
import LayoutUI
import Testing
@testable import LayoutSpike

@MainActor
final class ControlPanelModelTests {
    private let temporary = TemporaryDefaults()
    private lazy var session = SpikeSession(userDefaults: temporary.userDefaults)
    private var resetCount = 0
    private lazy var model = ControlPanelModel(session: session) { [unowned self] in resetCount += 1 }

    init() {
        _ = NSApplication.shared
    }

    @Test("Worlds open at World or Character@World, as Atlantis names them")
    func addWorld() {
        #expect(model.addWorld("Avalon", character: ""))
        #expect(model.addWorld(" Avalon ", character: " Gandalf "))
        #expect(model.views.map(\.path.rawValue).sorted() == ["Avalon", "Gandalf@Avalon"])
    }

    @Test("An invalid path or a duplicate is refused with a message, and success clears it")
    func refusals() {
        #expect(!model.addView("Avalon::chat"))
        #expect(model.message != nil)

        #expect(model.addView("Avalon"))
        #expect(model.message == nil)

        #expect(!model.addView("Avalon"))
        #expect(model.message == "A view at Avalon is already open.")
    }

    @Test("Stage 3 exit: the inspector shows activity and focus from the live store")
    func inspectorShowsActivityAndFocus() throws {
        model.addWorld("Avalon", character: "")
        model.addView("Avalon:chat")
        session.store.setKeyWindow(.main)

        model.sendOutput(to: "spike:Avalon:chat")
        model.sendOutput(to: "spike:Avalon:chat")

        #expect(model.focusedPath == path("Avalon"))
        #expect(model.keyWindowID == .main)
        #expect(model.dockBadge == 1)
        #expect(model.activityOrder == [path("Avalon:chat")])
        let window = try #require(model.windows.first)
        let world = try #require(window.nodes.first)
        #expect(world.isFocused)
        #expect(world.isSelected)
        #expect(world.ownActivity == 0)
        #expect(world.totalActivity == 2)
        #expect(world.children?.first?.ownActivity == 2)
        #expect(window.title == "\(ProcessInfo.processInfo.processName) - Avalon")
    }

    @Test("V1: closing a live view asks first, with the world's explanation, and confirming closes it")
    func viewConfirmation() throws {
        model.addWorld("Avalon", character: "")
        model.setLive(true, for: "spike:Avalon")

        model.requestClose("spike:Avalon")
        let pending = try #require(model.pendingConfirmation)
        #expect(pending.text.message == "Do you really want to close this view?")
        #expect(pending.text.informativeText == "Closing this view will disconnect this world, and close its other views.")
        #expect(!model.views.isEmpty)

        model.confirm(pending)
        #expect(model.views.isEmpty)
        #expect(model.pendingConfirmation == nil)
    }

    @Test("W6: closing a window with a live view asks first, and confirming closes the window")
    func windowConfirmation() throws {
        model.addWorld("Avalon", character: "")
        model.setLive(true, for: "spike:Avalon")

        model.requestCloseWindow(.main)
        let pending = try #require(model.pendingConfirmation)
        #expect(pending.text.message == "Do you really want to close this window?")

        model.confirm(pending)
        #expect(model.windows.isEmpty)
    }

    @Test("The event log records every event and keeps only the latest entries")
    func eventLog() {
        model.addWorld("Avalon", character: "")
        model.addView("Avalon:chat")
        #expect(model.log.contains { $0.text == "Created window lemuria_main" })

        for _ in 0..<(ControlPanelModel.logLimit + 10) {
            model.sendOutput(to: "spike:Avalon:chat")
        }
        #expect(model.log.count == ControlPanelModel.logLimit)
        #expect(model.log.last?.text == "Activity in spike:Avalon:chat: \(ControlPanelModel.logLimit + 10)")
        #expect(model.log.map(\.id) == model.log.map(\.id).sorted())

        model.clearLog()
        #expect(model.log.isEmpty)
    }

    @Test("Remembered windows are listed by path")
    func rememberedWindows() {
        model.addWorld("Avalon", character: "")
        model.addWorld("Brigadoon", character: "")
        session.store.moveSubtree("spike:Avalon", to: .window("lemuria_window:elsewhere"))

        #expect(model.rememberedMappings.map(\.path) == ["Avalon"])
        #expect(model.rememberedMappings.first?.window == "lemuria_window:elsewhere")
    }

    @Test("Preferences write Lemuria's keys")
    func preferences() {
        model.grouping = .scattered
        model.displayStyle = .tabbed
        model.isDraggingEnabled = false
        model.skipsViewCloseConfirmation = true

        #expect(temporary.userDefaults.string(forKey: "lemuria.window.behavior") == "scattered")
        #expect(temporary.userDefaults.string(forKey: "lemuria.display.style") == "tabbed")
        #expect(temporary.userDefaults.bool(forKey: "lemuria.dragging.disabled"))
        #expect(temporary.userDefaults.bool(forKey: "lemuria.askViewClose"))
    }

    @Test("Simulate Relaunch reopens the views and reports how many")
    func simulateRelaunch() {
        model.addWorld("Avalon", character: "")
        model.addView("Avalon:chat")

        model.simulateRelaunch()

        #expect(model.views.map(\.path.rawValue) == ["Avalon", "Avalon:chat"])
        #expect(model.relaunchStatus?.contains("2 views") == true)
    }

    @Test("An import reports what it wrote and logs each skipped key")
    func importLemuriaLayout() throws {
        let url = TemporaryDefaults.directory.appending(path: "\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: url) }
        let values: [String: Any] = ["lemuria.display.style": "outline", "lemuria.unknown": 1]
        try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0).write(to: url)

        model.importLemuriaLayout(from: url)

        #expect(model.displayStyle == .outline)
        #expect(model.relaunchStatus?.contains("Imported 1 preferences") == true)
        #expect(model.log.contains { $0.text.hasPrefix("Skipped lemuria.unknown:") })
    }

    @Test("An import of a missing file reports that it could not be read")
    func importMissingFile() {
        model.importLemuriaLayout(from: TemporaryDefaults.directory.appending(path: "missing.plist"))

        #expect(model.relaunchStatus?.hasPrefix("Could not read missing.plist") == true)
    }

    @Test("Reset Defaults calls the reset action")
    func reset() {
        model.resetDefaults()
        #expect(resetCount == 1)
    }

    @Test("Window names can be set from the inspector")
    func rename() {
        model.addWorld("Avalon", character: "")
        model.renameWindow(.main, to: "Chats")
        #expect(model.windows.first?.title == "Chats - Avalon")
    }
}

@MainActor
struct ConfirmationTextTests {
    @Test("V1: a placeholder always uses Lemuria's generic explanation")
    func placeholderText() throws {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(ViewRecord(id: "chat", path: path("Avalon:chat")), to: .main)
        let placeholder = try #require(store.window(.main)?.node(at: path("Avalon")))

        let text = ConfirmationText(for: .closeView(placeholder.id), in: store) { _ in "unused" }

        #expect(text.informativeText == "Closing this view will close all views beneath it.")
    }

    @Test("V1: a real view uses the host's explanation, which may be empty")
    func realViewText() {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(ViewRecord(id: "chat", path: path("Avalon:chat")), to: .main)

        #expect(ConfirmationText(for: .closeView("chat"), in: store) { _ in nil }.informativeText == nil)
        #expect(ConfirmationText(for: .closeView("chat"), in: store) { _ in "Bye" }.informativeText == "Bye")
    }
}

@MainActor
struct ControlPanelWindowTests {
    init() {
        _ = NSApplication.shared
    }

    @Test("Command-W, Close View, closes the control panel")
    func closeViewClosesPanel() throws {
        let temporary = TemporaryDefaults()
        let session = SpikeSession(userDefaults: temporary.userDefaults)
        let controller = ControlPanelWindowController(model: ControlPanelModel(session: session) {})
        let window = try #require(controller.window)
        controller.showWindow(nil)
        #expect(window.isVisible)

        #expect(NSApp.sendAction(LayoutCommand.closeView, to: controller, from: nil))
        #expect(!window.isVisible)
        // The panel saved its frame synchronously, to the session's suite.
        #expect(session.defaults.windowFrame(named: "ControlPanel") == window.frameDescriptor)
        #expect(UserDefaults.standard.object(forKey: "NSWindow Frame ControlPanel") == nil)
    }
}
