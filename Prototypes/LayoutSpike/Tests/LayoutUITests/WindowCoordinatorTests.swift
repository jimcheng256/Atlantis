import AppKit
import LayoutModel
@testable import LayoutUI
import Testing
@testable import LayoutSpike

/// Content that records focus requests.
@MainActor
final class TestContent: NSViewController, FocusableContent {
    private(set) var focusCount = 0
    let textView = NSTextView()

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        view.addSubview(textView)
    }

    func focus() {
        focusCount += 1
        view.window?.makeFirstResponder(textView)
    }
}

/// Closes every fixture's windows and removes their autosaved state as soon
/// as each test returns. A deinit is not enough: Swift Testing may release a
/// suite instance late or off the main thread, so cleanup could run after
/// the next test starts, or not before the process exits.
struct WindowCleanup: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(
        for test: Test,
        testCase: Test.Case?,
        performing function: @Sendable () async throws -> Void
    ) async throws {
        // Clean up before returning on every path. Scheduling the cleanup for
        // later instead could close the next test's windows.
        let id = test.id
        do {
            try await function()
        } catch {
            await MainActor.run { Self.cleanUp(after: id) }
            throw error
        }
        await MainActor.run { Self.cleanUp(after: id) }
    }

    /// The bridge and native tabbing fixtures clean up only the finished
    /// test's fixtures, because closing another test's windows while it runs
    /// in parallel fails it. `CoordinatorFixture` still cleans up every
    /// fixture, as before.
    @MainActor
    private static func cleanUp(after test: Test.ID) {
        CoordinatorFixture.cleanUpAll()
        BridgeFixture.cleanUp(after: test)
        NativeTabbingFixture.cleanUp(after: test)
    }
}

extension Trait where Self == WindowCleanup {
    static var cleansUpWindows: Self { WindowCleanup() }
}

/// A store and coordinator for one test. The ``WindowCleanup`` trait closes
/// its windows and removes their autosaved state when the test returns.
@MainActor
final class CoordinatorFixture {
    private static var live: [CoordinatorFixture] = []

    static func cleanUpAll() {
        for fixture in live {
            fixture.cleanUp()
        }
        live.removeAll()
    }

    let defaults: LayoutDefaults
    let store: LayoutStore
    /// The session whose store and content the fixture uses, if any.
    let session: SpikeSession?
    private(set) var contents: [ViewID: TestContent] = [:]
    private(set) var activated: [NSWindow] = []
    private(set) var coordinator: WindowCoordinator!
    private var seenWindows: Set<WindowID> = [.main]
    /// Every controller the coordinator created, including windows the test
    /// closed, so cleanup can stop their deferred saves.
    private var allControllers: [ObjectIdentifier: ContainerWindowController] = [:]

    /// - Parameter session: A session to drive, as the app does. Without
    ///   one, the fixture has its own store, in-memory defaults, and test
    ///   content.
    init(session: SpikeSession? = nil) {
        _ = NSApplication.shared
        self.session = session
        defaults = session?.defaults ?? LayoutDefaults()
        store = session?.store ?? LayoutStore(defaults: defaults, appName: "Atlantis") { _ in 0 }
        store.addObserver { [weak self] events in
            for case .windowCreated(let id) in events { self?.seenWindows.insert(id) }
        }
        coordinator = makeCoordinator()
        // Runs after the coordinator's observer, so new controllers exist.
        store.addObserver { [weak self] _ in self?.recordControllers() }
        Self.live.append(self)
    }

    func makeCoordinator() -> WindowCoordinator {
        WindowCoordinator(
            store: store,
            toolbarProvider: nil,
            content: { [weak self] id in self?.anyContent(for: id) },
            viewInformation: { _ in "Closing this view will disconnect this world." },
            activate: { [weak self] window in self?.activated.append(window) }
        )
    }

    private func anyContent(for id: ViewID) -> NSViewController? {
        if let session {
            return session.content.controller(for: id)
        }
        return content(for: id)
    }

    func content(for id: ViewID) -> TestContent? {
        guard store.record(for: id) != nil else { return nil }
        if let content = contents[id] { return content }
        let content = TestContent()
        contents[id] = content
        return content
    }

    @discardableResult
    func open(_ pathString: String, in windowID: WindowID? = nil, live: Bool = false) -> ViewID {
        let id = ViewID(rawValue: "test:\(pathString)")
        let record = ViewRecord(id: id, path: path(pathString), isLiveSelf: live)
        if let windowID {
            store.addView(record, to: windowID)
        } else {
            store.addView(record)
        }
        return id
    }

    func controller(_ id: WindowID) throws -> ContainerWindowController {
        try #require(coordinator.controllers[id])
    }

    func display(_ id: WindowID) throws -> SidebarDisplayController {
        try #require(try controller(id).display as? SidebarDisplayController)
    }

    func recordControllers() {
        for controller in coordinator.controllers.values {
            allControllers[ObjectIdentifier(controller)] = controller
        }
    }

    /// Closes every window the fixture's coordinator created. Layout state
    /// is saved synchronously to the fixture's in-memory defaults, so nothing
    /// reaches the standard defaults and nothing is left pending.
    private func cleanUp() {
        recordControllers()
        for controller in allControllers.values where controller.window?.isVisible == true {
            controller.closeFromStore()
        }
        for id in seenWindows {
            removeAutosaveState(for: id)
        }
    }
}

@MainActor
@Suite(.cleansUpWindows)
final class WindowCoordinatorTests {
    private let fixture = CoordinatorFixture()
    private var store: LayoutStore { fixture.store }
    private let windowID = uniqueWindowID()

    @Test("Container windows open with the store's windows and close when they empty (W5)")
    func windowsFollowStore() throws {
        let id = fixture.open("Avalon", in: windowID)
        let window = try #require(try fixture.controller(windowID).window)

        #expect(window.isVisible)
        #expect(window.title == "Atlantis - Avalon")

        store.removeView(id)

        #expect(fixture.coordinator.controllers[windowID] == nil)
        #expect(!window.isVisible)
    }

    @Test("V5: the same content view is shown each time its view is selected")
    func contentIdentity() throws {
        let avalon = fixture.open("Avalon", in: windowID)
        let brigadoon = fixture.open("Brigadoon", in: windowID)
        let host = try fixture.display(windowID).contentHost
        let avalonView = try #require(fixture.contents[avalon]).view

        #expect(host.shownViewID == avalon)
        store.selectView(brigadoon)
        #expect(host.shownViewID == brigadoon)
        #expect(avalonView.superview == nil)
        store.selectView(avalon)

        #expect(host.shownController?.view === avalonView)
        #expect(avalonView.window === (try fixture.controller(windowID).window))
    }

    @Test("V5: content moves with its view to another window")
    func contentMovesWithView() throws {
        let avalon = fixture.open("Avalon", in: windowID)
        let other = uniqueWindowID()
        fixture.open("Brigadoon", in: other)
        let avalonView = try #require(fixture.contents[avalon]).view

        store.moveSubtree(avalon, to: .window(other))

        #expect(fixture.coordinator.controllers[windowID] == nil)
        #expect(try fixture.display(other).contentHost.shownController?.view === avalonView)
        #expect(avalonView.window === (try fixture.controller(other).window))
    }

    @Test("W1: the title follows each focus change")
    func titleFollowsFocus() throws {
        fixture.open("Avalon", in: windowID)
        let chat = fixture.open("Avalon:chat", in: windowID)
        let window = try #require(try fixture.controller(windowID).window)
        store.setKeyWindow(windowID)

        store.selectView(chat)
        #expect(window.title == "Atlantis - Avalon (chat)")
        store.selectView("test:Avalon")
        #expect(window.title == "Atlantis - Avalon")
        store.renameWindow(windowID, to: "Chats")
        #expect(window.title == "Chats - Avalon")
    }

    @Test("V3: focusing a view focuses its content")
    func focusReachesContent() throws {
        let avalon = fixture.open("Avalon", in: windowID)

        store.setKeyWindow(windowID)

        #expect(fixture.contents[avalon]?.focusCount == 1)
    }

    @Test("V2: selecting a view in a window that is not key activates that window")
    func selectionActivatesWindow() throws {
        fixture.open("Avalon", in: windowID)
        let other = uniqueWindowID()
        let brigadoon = fixture.open("Brigadoon", in: other)
        store.setKeyWindow(windowID)

        store.selectView(brigadoon)

        #expect(fixture.activated.last === (try fixture.controller(other).window))
    }

    @Test("D1: Toggle View List from the menu and the toolbar resizes the window around the sidebar")
    func toggleViewList() throws {
        fixture.open("Avalon", in: windowID)
        let controller = try fixture.controller(windowID)
        let display = try fixture.display(windowID)
        let window = try #require(controller.window)
        display.view.layoutSubtreeIfNeeded()
        let windowWidth = window.frame.width
        let contentWidth = display.contentHost.view.frame.width
        let sidebarWidth = display.sidebarWidth

        // The menu sends the command through the responder chain.
        #expect(NSApp.sendAction(LayoutCommand.toggleViewList, to: controller, from: nil))
        #expect(display.isViewListCollapsed)
        #expect(store.window(windowID)?.isViewListCollapsed == true)
        // The window shrinks by the sidebar, give or take the divider.
        #expect(abs(window.frame.width - (windowWidth - sidebarWidth)) <= display.splitView.dividerThickness + 0.5)
        #expect(abs(display.contentHost.view.frame.width - contentWidth) < 1)

        // The toolbar item sends the same command.
        let item = NSToolbarItem(itemIdentifier: .init("toggle"))
        item.action = LayoutCommand.toggleViewList
        #expect(NSApp.sendAction(LayoutCommand.toggleViewList, to: controller, from: item))
        #expect(!display.isViewListCollapsed)
        #expect(abs(window.frame.width - windowWidth) < 1)
        #expect(abs(display.contentHost.view.frame.width - contentWidth) < 1)
    }

    @Test("D1: the sidebar width is saved as the divider moves and restored when the window reopens")
    func sidebarWidthPersists() throws {
        let id = fixture.open("Avalon", in: windowID)
        let display = try fixture.display(windowID)
        display.splitView.setPosition(260, ofDividerAt: 0)
        display.view.layoutSubtreeIfNeeded()
        let width = display.sidebarWidth
        #expect(width != SidebarDisplayController.defaultSidebarWidth)
        #expect(fixture.defaults.sidebarWidth(for: windowID) == Double(width), "Saved as soon as the divider moved")

        store.removeView(id)
        fixture.open("Avalon", in: windowID)
        let reopened = try fixture.display(windowID)
        reopened.view.layoutSubtreeIfNeeded()

        #expect(reopened !== display)
        #expect(abs(reopened.sidebarWidth - width) < 1)
    }

    @Test("D1: row expansion is saved as it changes and restored, including rows that arrive later")
    func expansionPersists() throws {
        let world = fixture.open("Avalon", in: windowID)
        fixture.open("Avalon:chat", in: windowID)
        let sidebar = try fixture.display(windowID).sidebar
        sidebar.collapse(world)
        sidebar.expand(world)
        #expect(sidebar.isExpanded(world))
        #expect(fixture.defaults.expandedPaths(for: windowID) == ["Avalon"])

        store.closeWindow(windowID)
        fixture.open("Avalon", in: windowID)
        let reopened = try fixture.display(windowID).sidebar
        #expect(!reopened.isExpanded(world), "Avalon has no children yet")
        fixture.open("Avalon:chat", in: windowID)

        #expect(reopened.isExpanded(world))
    }

    @Test("D1: selecting a nested view expands its ancestors, and placeholders cannot be selected")
    func nestedSelection() throws {
        let ooc = fixture.open("Avalon:chat:ooc", in: windowID)
        fixture.open("Brigadoon", in: windowID)
        let sidebar = try fixture.display(windowID).sidebar
        let placeholders = try #require(store.window(windowID)).allNodes.filter(\.isPlaceholder)
        for placeholder in placeholders {
            sidebar.collapse(placeholder.id)
        }
        store.selectView("test:Brigadoon")

        store.selectView(ooc)

        #expect(placeholders.allSatisfy { sidebar.isExpanded($0.id) })
        #expect(sidebar.visibleViewIDs.contains(ooc))
        let placeholderRow = sidebar.outlineView.row(forItem: sidebar.outlineView.item(atRow: 0))
        #expect(sidebar.outlineView.delegate?.outlineView?(sidebar.outlineView, shouldSelectItem: sidebar.outlineView.item(atRow: placeholderRow) as Any) == false)
    }

    @Test("A3: a scattered view's new window starts with its view list collapsed")
    func scatteredStartsCollapsed() throws {
        fixture.defaults.grouping = .scattered
        let id = fixture.open("Avalon")
        let windowID = WindowAssignment.scatteredWindowID(for: id)

        #expect(try fixture.display(windowID).isViewListCollapsed)
    }

    @Test("W6: the close button closes a window without live views at once")
    func closeButtonWithoutLiveViews() throws {
        fixture.open("Avalon", in: windowID)
        let controller = try fixture.controller(windowID)
        let window = try #require(controller.window)

        window.performClose(nil)

        #expect(store.window(windowID) == nil)
        #expect(!window.isVisible)
    }

    @Test("W6: the close button asks first when a top-level view is live, and confirming closes the window")
    func closeButtonWithLiveView() throws {
        fixture.open("Avalon", in: windowID, live: true)
        let window = try #require(try fixture.controller(windowID).window)

        window.performClose(nil)
        let sheet = try #require(window.attachedSheet)
        #expect(store.window(windowID) != nil)

        window.endSheet(sheet, returnCode: .alertFirstButtonReturn)
        spinRunLoop()

        #expect(store.window(windowID) == nil)
        #expect(!window.isVisible)
    }

    @Test("V1: Close View asks first for a live view, and canceling keeps it")
    func closeViewConfirmation() throws {
        let avalon = fixture.open("Avalon", in: windowID, live: true)
        let controller = try fixture.controller(windowID)
        let window = try #require(controller.window)

        controller.closeView(nil)
        let sheet = try #require(window.attachedSheet)
        window.endSheet(sheet, returnCode: .alertSecondButtonReturn)
        spinRunLoop()

        #expect(store.record(for: avalon) != nil)
    }

    @Test("Previous and Next View follow the sidebar's visible rows")
    func navigationUsesVisibleRows() throws {
        let world = fixture.open("Avalon", in: windowID)
        fixture.open("Avalon:chat", in: windowID)
        let brigadoon = fixture.open("Brigadoon", in: windowID)
        let controller = try fixture.controller(windowID)
        try fixture.display(windowID).sidebar.collapse(world)

        controller.selectNextView(nil)

        #expect(store.window(windowID)?.selectedViewID == brigadoon)
    }
}

@MainActor
struct ContainerValidationTests {
    /// Supplies a fixed window state.
    final class StubDelegate: ContainerWindowControllerDelegate {
        var state: WindowState?
        func windowState(for controller: ContainerWindowController) -> WindowState? { state }
        func toggleViewList(in controller: ContainerWindowController) {}
        func selectAdjacentView(in controller: ContainerWindowController, forward: Bool) {}
        func closeSelectedView(in controller: ContainerWindowController) {}
        func rename(_ controller: ContainerWindowController, to name: String) {}
        func requestClose(_ controller: ContainerWindowController) {}
        func dragOperation(for pasteboard: NSPasteboard, over controller: ContainerWindowController) -> NSDragOperation { [] }
        func acceptDrop(from pasteboard: NSPasteboard, on controller: ContainerWindowController) -> Bool { false }
        func moveTargets(for controller: ContainerWindowController) -> [MoveTarget] { [] }
        func moveSelectedView(in controller: ContainerWindowController, _ request: MoveRequest) {}
    }

    init() {
        _ = NSApplication.shared
    }

    private func enabled(_ action: Selector, state: WindowState?) -> Bool {
        let windowID = uniqueWindowID()
        defer { removeAutosaveState(for: windowID) }
        let controller = ContainerWindowController(windowID: windowID, toolbarProvider: nil)
        let delegate = StubDelegate()
        delegate.state = state
        controller.delegate = delegate
        return controller.validateMenuItem(NSMenuItem(title: "", action: action, keyEquivalent: ""))
    }

    private func state(views: [String]) -> WindowState? {
        let store = LayoutStore(appName: "Atlantis")
        for name in views {
            store.addView(ViewRecord(id: ViewID(rawValue: name), path: path(name)), to: .main)
        }
        return store.window(.main)
    }

    @Test("G9: Move to New Window and Move to Window need a selected view")
    func moveCommands() {
        let empty = WindowState(id: .main)
        let state = state(views: ["Avalon"])
        for command in [LayoutCommand.moveViewToNewWindow, LayoutCommand.moveViewToWindow] {
            #expect(!enabled(command, state: empty))
            #expect(!enabled(command, state: nil))
            #expect(enabled(command, state: state))
        }
    }

    @Test("Without a selected view, Close View, Previous View, and Next View are disabled")
    func withoutSelection() {
        let empty = WindowState(id: .main)
        #expect(!enabled(LayoutCommand.closeView, state: empty))
        #expect(!enabled(LayoutCommand.selectPreviousView, state: empty))
        #expect(!enabled(LayoutCommand.selectNextView, state: empty))
        #expect(!enabled(LayoutCommand.closeView, state: nil))
    }

    @Test("With one selected view, Close View is enabled and Previous and Next View are not")
    func oneView() {
        let state = state(views: ["Avalon"])
        #expect(enabled(LayoutCommand.closeView, state: state))
        #expect(!enabled(LayoutCommand.selectPreviousView, state: state))
        #expect(!enabled(LayoutCommand.selectNextView, state: state))
    }

    @Test("With two views, Previous and Next View are enabled")
    func twoViews() {
        let state = state(views: ["Avalon", "Brigadoon"])
        #expect(enabled(LayoutCommand.selectPreviousView, state: state))
        #expect(enabled(LayoutCommand.selectNextView, state: state))
        #expect(enabled(LayoutCommand.toggleViewList, state: state))
    }
}

@MainActor
struct SidebarKeyTests {
    private func key(_ characters: String, modifiers: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
            context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0
        )!
    }

    @Test("D1: printable keys go to the selected view, and navigation and command keys stay with the sidebar", arguments: [
        ("a", true), ("Z", true), ("7", true), (" ", true), (".", true), ("\r", true),
    ])
    func printable(characters: String, forwarded: Bool) {
        #expect(SidebarOutlineView.isTextInput(key(characters)) == forwarded)
    }

    @Test("D1: arrow keys and shortcuts stay with the sidebar")
    func navigation() {
        #expect(!SidebarOutlineView.isTextInput(key(String(UnicodeScalar(NSUpArrowFunctionKey)!))))
        #expect(!SidebarOutlineView.isTextInput(key("a", modifiers: .command)))
        #expect(!SidebarOutlineView.isTextInput(key("a", modifiers: .control)))
    }
}

/// The manual check's placement, automated: views open where A1 through A4
/// say, in real container windows.
@MainActor
@Suite(.cleansUpWindows)
final class PlacementTests {
    private let fixture = CoordinatorFixture()

    private func windows(of ids: [ViewID]) -> [WindowID?] {
        ids.map { fixture.store.windowID(containing: $0) }
    }

    @Test("A4: a world's views share its window, and a new world joins the fullest window")
    func automatic() throws {
        let avalon = fixture.open("Avalon")
        let chat = fixture.open("Avalon:chat")
        let brigadoon = fixture.open("Brigadoon")

        #expect(windows(of: [avalon, chat, brigadoon]) == [.main, .main, .main])
        #expect(Set(fixture.coordinator.controllers.keys) == [.main])
        let sidebar = try fixture.display(.main).sidebar
        sidebar.expand(avalon)
        #expect(sidebar.visibleViewIDs == [avalon, chat, brigadoon])
    }

    @Test("A2: contained puts everything in lemuria_main")
    func contained() {
        fixture.defaults.grouping = .contained
        let other = uniqueWindowID()
        let avalon = fixture.open("Avalon", in: other)
        let chat = fixture.open("Avalon:chat")

        #expect(windows(of: [avalon, chat]) == [other, .main])
        #expect(Set(fixture.coordinator.controllers.keys) == [other, .main])
    }

    @Test("A3: scattered gives each view its own container window")
    func scattered() {
        fixture.defaults.grouping = .scattered
        let avalon = fixture.open("Avalon")
        let chat = fixture.open("Avalon:chat")

        #expect(Set(fixture.coordinator.controllers.keys) == [
            WindowAssignment.scatteredWindowID(for: avalon),
            WindowAssignment.scatteredWindowID(for: chat),
        ])
    }

    @Test("A1: a remembered window opens with its saved ID")
    func remembered() {
        let saved = uniqueWindowID()
        fixture.defaults.setRememberedWindow(saved, for: path("Avalon"))
        defer { removeAutosaveState(for: saved) }

        fixture.open("Avalon")

        #expect(Set(fixture.coordinator.controllers.keys) == [saved])
    }
}
