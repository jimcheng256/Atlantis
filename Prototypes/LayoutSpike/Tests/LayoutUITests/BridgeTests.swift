import AppKit
import AtlantisStandIn
@testable import LayoutBridge
import LayoutModel
@testable import LayoutUI
import Testing

/// The Objective-C bridge and its stand-in client for one test. The
/// ``WindowCleanup`` trait closes its windows when the test returns.
@MainActor
final class BridgeFixture {
    /// Live fixtures, with the test that created each.
    private static var live: [(test: Test.ID?, fixture: BridgeFixture)] = []

    /// Cleans up the fixtures the finished test created.
    static func cleanUp(after test: Test.ID) {
        for (owner, fixture) in live where owner == nil || owner == test {
            fixture.cleanUp()
        }
        live.removeAll { $0.test == nil || $0.test == test }
    }

    let manager: NestedViewManager
    let client: SpikeAtlantisClient
    /// Shared by every spawn the fixture opens, so tests can check the order
    /// of focus, unfocus, and close calls across spawns.
    let eventLog = NSMutableArray()
    private let activations = Activations()
    private var allControllers: [ObjectIdentifier: ContainerWindowController] = [:]

    var store: LayoutStore { manager.store }
    var coordinator: WindowCoordinator { manager.coordinator }
    var activated: [NSWindow] { activations.windows }

    init(style: DisplayStyle = .source) {
        _ = NSApplication.shared
        let defaults = LayoutDefaults()
        defaults.displayStyle = style
        let activations = activations
        manager = NestedViewManager(defaults: defaults, appName: "Atlantis", tracksAppState: false) { window in
            activations.windows.append(window)
        }
        client = SpikeAtlantisClient(manager: manager)
        store.addObserver { [weak self] _ in self?.recordControllers() }
        Self.live.append((Test.current?.id, self))
    }

    @discardableResult
    func open(_ path: String) -> SpikeSpawn {
        let spawn = client.openSpawn(atPath: path)
        spawn.eventLog = eventLog
        return spawn
    }

    func id(_ spawn: SpikeSpawn) -> ViewID {
        ViewID(rawValue: spawn.viewUID())
    }

    func windowID(of spawn: SpikeSpawn) throws -> WindowID {
        try #require(store.windowID(containing: id(spawn)))
    }

    func window(of spawn: SpikeSpawn) throws -> NSWindow {
        try #require(coordinator.controllers[try windowID(of: spawn)]?.window)
    }

    /// Reports the spawn's window as key, as AppKit would once the window the
    /// bridge activated became key.
    func makeKey(_ spawn: SpikeSpawn) throws {
        store.setKeyWindow(try windowID(of: spawn))
    }

    var events: [String] {
        eventLog.compactMap { $0 as? String }
    }

    private func recordControllers() {
        for controller in coordinator.controllers.values {
            allControllers[ObjectIdentifier(controller)] = controller
        }
    }

    private func cleanUp() {
        recordControllers()
        for controller in allControllers.values where controller.window?.isVisible == true {
            controller.closeFromStore()
        }
    }
}

@MainActor
private final class Activations {
    var windows: [NSWindow] = []
}

/// Stage 8: the Objective-C client drives the Swift implementation through
/// Lemuria's API shape.
@MainActor
@Suite(.cleansUpWindows)
final class BridgeAPITests {
    private let fixture = BridgeFixture()
    private var manager: NestedViewManager { fixture.manager }
    private var client: SpikeAtlantisClient { fixture.client }
    private var store: LayoutStore { fixture.store }

    @Test("The Swift manager is RDNestedViewManager to the Objective-C runtime, and answers Lemuria's selectors")
    func runtimeShape() {
        #expect(NSStringFromClass(NestedViewManager.self) == "RDNestedViewManager")
        for selector in ["addView:", "removeView:", "viewRequestedClose:", "selectView:", "selectNextActiveView", "currentFocusedView",
            "viewByPath:", "viewByUid:", "view:hasActivity:", "hasActivitySelf:", "activeViews", "currentWindowUID",
            "windowForUID:", "renameWindow:withTitle:", "windowUIDForWindow:", "displayForWindow:", "delegate", "setDelegate:"]
        {
            #expect(manager.responds(to: NSSelectorFromString(selector)), "\(selector)")
        }
        #expect(manager.delegate === client)
    }

    @Test("Atlantis's [RDNestedViewManager manager] reaches the manager the host set")
    func sharedManager() throws {
        // Calling responds(to:) on the class as AnyObject inside #expect
        // crashes Swift 6.3.3's SIL generation, so this uses the runtime.
        let managerClass: AnyClass = try #require(NSClassFromString("RDNestedViewManager"))
        let selector = NSSelectorFromString("manager")
        try #require(class_getClassMethod(managerClass, selector) != nil)
        let previous = NestedViewManager.shared
        defer { NestedViewManager.shared = previous }

        NestedViewManager.shared = manager
        let reached = (managerClass as AnyObject).perform(selector)?.takeUnretainedValue()

        #expect(reached === manager)
    }

    @Test("H7: viewByPath: ignores case across windows, and viewByUid: finds the descriptor")
    func lookup() {
        let chat = fixture.open("Avalon:chat")
        fixture.open("Avalon")

        #expect(manager.view(byPath: "avalon:CHAT") === chat)
        #expect(manager.view(byUid: "Atlantis.spawn:Avalon:chat") === chat)
        #expect(manager.view(byPath: "Brigadoon") == nil)
        #expect(manager.view(byPath: "Avalon::chat") == nil)
    }

    @Test("A second descriptor with an open path is refused, as H4 requires")
    func duplicatePath() {
        let first = fixture.open("Avalon")
        let second = SpikeSpawn(path: "Avalon")

        manager.addView(second)

        #expect(manager.view(byPath: "Avalon") === first)
        #expect(store.viewCount == 1)
    }

    @Test("V2, V3: selecting through the client focuses the view, unfocusing the old one first, then posts the selection change")
    func focus() throws {
        let avalon = fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        try fixture.makeKey(avalon)
        #expect(manager.currentFocusedView() === avalon)

        #expect(client.focusSpawn(atPath: "brigadoon"))

        #expect(manager.currentFocusedView() === brigadoon)
        #expect(fixture.events == ["focus:Avalon", "unfocus:Avalon", "focus:Brigadoon"])
        #expect(client.notificationLog == ["selection:Avalon", "selection:Brigadoon"])
        #expect(try fixture.window(of: brigadoon).firstResponder === brigadoon.spawnView.inputView)
    }

    @Test("V2: selecting a view in another window asks the bridge to activate that window")
    func selectInOtherWindow() throws {
        let avalon = fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        try fixture.makeKey(avalon)
        fixture.coordinator.move(fixture.id(brigadoon), .newWindow(topLeft: nil))
        let other = try fixture.window(of: brigadoon)
        try fixture.makeKey(avalon)

        client.focusSpawn(atPath: "Brigadoon")

        #expect(fixture.activated.last === other)
        try fixture.makeKey(brigadoon)
        #expect(manager.currentFocusedView() === brigadoon)
    }

    @Test("Y1, Y2: activity posts Lemuria's notifications once per start and clear, and Unseen Activity selects the view")
    func activity() throws {
        let avalon = fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        try fixture.makeKey(avalon)

        client.sendLine("Hello", toPath: "Brigadoon")
        client.sendLine("Again", toPath: "Brigadoon")
        client.sendLine("Seen", toPath: "Avalon")

        #expect(manager.hasActivitySelf(brigadoon))
        #expect(!manager.hasActivitySelf(avalon))
        #expect(manager.activeViews().map { ObjectIdentifier($0) } == [ObjectIdentifier(brigadoon)])
        #expect(brigadoon.spawnView.linesReceived == 2)

        #expect(client.selectNextActiveSpawn())

        #expect(manager.currentFocusedView() === brigadoon)
        #expect(!manager.hasActivitySelf(brigadoon))
        #expect(!client.selectNextActiveSpawn())
        #expect(client.notificationLog == ["selection:Avalon", "new:Brigadoon", "none:Brigadoon", "selection:Brigadoon"])
        #expect(fixture.events == ["focus:Avalon", "unfocus:Avalon", "focus:Brigadoon"])
    }

    @Test("V1: closing the focused view without asking calls close once and forgets the descriptor")
    func closeFocused() throws {
        let avalon = fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        try fixture.makeKey(brigadoon)
        client.focusSpawn(atPath: "Brigadoon")

        #expect(client.closeFocusedSpawn())

        #expect(brigadoon.closeCount == 1)
        #expect(manager.view(byPath: "Brigadoon") == nil)
        #expect(manager.currentFocusedView() === avalon)
        // The replacement gains focus before the closed view hears close, as
        // in Lemuria, where removing the view reselects through the display
        // before calling close. The closed view is not told it lost focus.
        #expect(fixture.events == ["focus:Avalon", "unfocus:Avalon", "focus:Brigadoon", "focus:Avalon", "close:Brigadoon"])
    }

    @Test("V1: a live view asks first, using its close information, and closes only when confirmed")
    func closeLiveAsks() throws {
        let avalon = fixture.open("Avalon")
        try fixture.makeKey(avalon)
        avalon.live = true
        var confirmations: [LayoutConfirmation] = []
        store.addObserver { events in
            for case .confirmationNeeded(let confirmation) in events { confirmations.append(confirmation) }
        }

        client.closeFocusedSpawn()

        // The live state was read from the descriptor when the close was asked.
        #expect(confirmations == [.closeView(fixture.id(avalon))])
        #expect(avalon.closeCount == 0)
        let window = try fixture.window(of: avalon)
        #expect(window.attachedSheet != nil)
        window.attachedSheet.map { window.endSheet($0, returnCode: .alertSecondButtonReturn) }
    }

    @Test("H5: removing a world closes its spawns first, then the world, each once")
    func removeWorld() throws {
        let world = fixture.open("Brigadoon")
        let ooc = fixture.open("Brigadoon:ooc")
        let chat = fixture.open("Brigadoon:ooc:chat")

        #expect(client.removeSpawn(withUID: "Atlantis.spawn:Brigadoon"))

        #expect([world.closeCount, ooc.closeCount, chat.closeCount] == [1, 1, 1])
        #expect(fixture.events == ["close:Brigadoon:ooc:chat", "close:Brigadoon:ooc", "close:Brigadoon"])
        #expect(store.viewCount == 0)
        #expect(!client.removeSpawn(withUID: "Atlantis.spawn:Brigadoon"))
    }

    @Test("H6: placeholder weights come from the delegate's weightForView:")
    func placeholderWeights() {
        client.placeholderWeights["Zed"] = 5
        fixture.open("Avalon")
        fixture.open("Zed:chat")

        #expect(store.window(.main)?.roots.map(\.path.rawValue) == ["Zed", "Avalon"])
    }

    @Test("W3: the delegate makes each window's toolbar, and the new window is the current window during the request")
    func toolbars() throws {
        let avalon = fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        fixture.coordinator.move(fixture.id(brigadoon), .newWindow(topLeft: nil))
        let newWindow = try fixture.windowID(of: brigadoon)

        #expect(client.toolbarRequests == ["lemuria_main|lemuria_main", "\(newWindow.rawValue)|\(newWindow.rawValue)"])
        #expect(try fixture.window(of: avalon).toolbar?.identifier == "lemuria_main")
    }

    @Test("W1: windows are found by ID and renamed, and other windows have no ID or display")
    func windows() throws {
        let avalon = fixture.open("Avalon")
        let window = try fixture.window(of: avalon)

        #expect(manager.window(forUID: "lemuria_main") === window)
        #expect(manager.windowUID(for: window) == "lemuria_main")
        #expect(client.renameWindow(withUID: "lemuria_main", to: "Chats"))
        #expect(window.title == "Chats - Avalon")
        #expect(!client.renameWindow(withUID: "missing", to: "Chats"))

        let plain = NSWindow()
        #expect(manager.windowUID(for: plain) == nil)
        #expect(manager.display(for: plain) == nil)
        #expect(manager.window(forUID: "missing") == nil)
    }

    @Test("Toolbar Search and the log opener act on their own window's selected spawn, not the focused view")
    func selectedSpawnPerWindow() throws {
        let avalon = fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        fixture.coordinator.move(fixture.id(brigadoon), .newWindow(topLeft: nil))
        let main = try fixture.window(of: avalon)
        let other = try fixture.window(of: brigadoon)
        try fixture.makeKey(avalon)
        #expect(manager.currentFocusedView() === avalon)

        #expect(client.selectedSpawn(in: other) === brigadoon)
        #expect(client.selectedSpawn(in: main) === avalon)
        #expect(client.selectedSpawn(in: NSWindow()) == nil)
    }

    @Test("A per-window rename sheet renames its own window, and nothing once that window has closed")
    func renameSheetWindow() throws {
        fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        fixture.coordinator.move(fixture.id(brigadoon), .newWindow(topLeft: nil))
        let window = try fixture.window(of: brigadoon)
        let id = try fixture.windowID(of: brigadoon)

        #expect(client.renameWindow(window, to: "Chats"))
        #expect(window.title == "Chats - Brigadoon")

        // W5: removing the window's last view closes it.
        #expect(client.removeSpawn(withUID: brigadoon.viewUID()))
        #expect(fixture.coordinator.controllers[id] == nil)
        #expect(!client.renameWindow(window, to: "Later"))
        #expect(window.title == "Chats - Brigadoon")
    }

    @Test("V6, D1: the display answers next and previous in its visible order without selecting, lists views, and hides the view list")
    func display() throws {
        let avalon = fixture.open("Avalon")
        let chat = fixture.open("Avalon:chat")
        let brigadoon = fixture.open("Brigadoon")
        let window = try fixture.window(of: avalon)
        let display = try #require(manager.display(for: window))

        // Avalon's row is collapsed, so its spawn is not in the visible
        // order that Next and Previous View follow (V6).
        #expect(display.selectedView() === avalon)
        #expect(display.nextView() === brigadoon)
        #expect(display.previousView() === brigadoon)
        #expect(display.selectedView() === avalon)
        try #require(fixture.coordinator.controllers[.main]?.display as? SidebarDisplayController).sidebar.expand(fixture.id(avalon))
        #expect(display.nextView() === chat)
        // Command-digit counts every view in tree order.
        #expect(display.realViewsFlattened().map { ObjectIdentifier($0) } == [avalon, chat, brigadoon].map { ObjectIdentifier($0) })

        #expect(client.selectNextSpawn(in: window))
        #expect(display.selectedView() === chat)
        #expect(client.selectSpawnNumber(3, in: window))
        #expect(display.selectedView() === brigadoon)
        #expect(!client.selectSpawnNumber(4, in: window))

        #expect(client.toggleSpawnList(in: window))
        #expect(display.isViewListCollapsed())
        #expect(try #require(fixture.coordinator.controllers[.main]?.display).isViewListCollapsed)
        #expect(client.toggleSpawnList(in: window))
        #expect(!display.isViewListCollapsed())
    }
}

/// What a spawn view holds that a move must not lose.
struct SpawnViewState: Equatable, Sendable, CustomStringConvertible {
    var token: String
    var linesReceived: Int
    var output: String
    var outputSelection: NSRange
    /// The output's scroll position.
    var scrollY: CGFloat
    /// The output's width. Text rewraps at a new width, which moves the
    /// scroll position, so scrolling is compared only at the same width.
    var width: CGFloat
    /// The output's visible height.
    var height: CGFloat
    var input: String
    var inputSelection: NSRange

    /// Lays out the whole output first. NSTextView lays text out lazily, so
    /// without this the document's height, and whether the view is scrolled
    /// to the end, depend on how much layout has happened.
    @MainActor
    init(_ view: SpikeSpawnView) {
        Self.settle(view)
        token = view.token
        linesReceived = Int(view.linesReceived)
        output = view.outputView.string
        outputSelection = view.outputView.selectedRange()
        scrollY = view.outputScrollView.contentView.bounds.minY
        width = view.outputScrollView.frame.width
        height = view.outputScrollView.contentView.bounds.height
        input = view.inputView.string
        inputSelection = view.inputView.selectedRange()
    }

    @MainActor
    static func settle(_ view: SpikeSpawnView) {
        view.layoutSubtreeIfNeeded()
        if let container = view.outputView.textContainer {
            view.outputView.layoutManager?.ensureLayout(for: container)
        }
    }

    var description: String {
        "token \(token.prefix(8)), \(linesReceived) lines, output selection \(outputSelection), scrolled to \(scrollY), size \(width)×\(height), input \"\(input)\" \(inputSelection)"
    }
}

/// Stage 8: a spawn's content keeps its view instance and state as it moves.
@MainActor
@Suite(.cleansUpWindows)
final class BridgeContentTests {
    private let fixture = BridgeFixture()
    private var store: LayoutStore { fixture.store }

    /// Opens a world and a spawn, focuses the spawn, and gives its view state:
    /// scrolled output with a selection, and unsent input with a selection.
    private func prepareSpawn() throws -> SpikeSpawn {
        fixture.open("Avalon")
        let spawn = fixture.open("Avalon:chat")
        try fixture.makeKey(spawn)
        fixture.client.focusSpawn(atPath: "Avalon:chat")
        let view = spawn.spawnView
        for line in 1...200 {
            fixture.client.sendLine("Line \(line)", toPath: "Avalon:chat")
        }
        SpawnViewState.settle(view)
        view.outputView.setSelectedRange(NSRange(location: 10, length: 5))
        view.outputView.scrollToEndOfDocument(nil)
        view.inputView.string = "unsent text"
        view.inputView.setSelectedRange(NSRange(location: 7, length: 4))
        return spawn
    }

    /// Checks the spawn after a change: the same view instance with the same
    /// state as before the change, in `window`, and its input has keyboard
    /// focus. Returns the state now, for the next change.
    @discardableResult
    private func expectKept(
        _ spawn: SpikeSpawn,
        _ view: SpikeSpawnView,
        _ state: SpawnViewState,
        in window: NSWindow,
        checksScroll: Bool = true,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> SpawnViewState {
        #expect(spawn.spawnView === view, sourceLocation: sourceLocation)
        #expect(spawn.view() === view, sourceLocation: sourceLocation)
        #expect(view.window === window, sourceLocation: sourceLocation)
        view.layoutSubtreeIfNeeded()
        var now = SpawnViewState(view)
        if !checksScroll {
            // A rebuilt display or a collapsing list lays the content out at
            // other sizes on the way, which moves the text view's scroll
            // position by a few points even when the final size is the
            // same. Keeping output pinned through a resize is the content's
            // job, as Atlantis's spawn does by watching its frame.
            now.scrollY = state.scrollY
            now.width = state.width
            now.height = state.height
        }
        #expect(now == state, sourceLocation: sourceLocation)
        try fixture.makeKey(spawn)
        fixture.client.focusSpawn(atPath: spawn.viewPath())
        #expect(window.firstResponder === view.inputView, sourceLocation: sourceLocation)
        return SpawnViewState(view)
    }

    @Test("A spawn view keeps its instance and state through moves, style switches, and collapsing the view list")
    func stateSurvives() throws {
        let spawn = try prepareSpawn()
        let view = spawn.spawnView
        var state = SpawnViewState(view)
        let id = fixture.id(spawn)
        let main = try fixture.window(of: spawn)

        // Move to a new window, as Move to New Window does.
        fixture.coordinator.move(id, .newWindow(topLeft: nil))
        let other = try fixture.window(of: spawn)
        #expect(other !== main)
        state = try expectKept(spawn, view, state, in: other)

        // Back to the first window, as a drop on it does.
        fixture.coordinator.move(id, .window(.main))
        state = try expectKept(spawn, view, state, in: main)

        // Every display style.
        for style in [DisplayStyle.tabbed, .outline, .source] {
            store.setDisplayStyle(style)
            state = try expectKept(spawn, view, state, in: main, checksScroll: false)
        }

        // Hide and show the view list.
        fixture.client.toggleSpawnList(in: main)
        state = try expectKept(spawn, view, state, in: main, checksScroll: false)
        fixture.client.toggleSpawnList(in: main)
        try expectKept(spawn, view, state, in: main, checksScroll: false)

        #expect(spawn.closeCount == 0)
    }

    @Test("A drag that ends over another window moves the spawn view there with its state")
    func dragKeepsState() async throws {
        let spawn = try prepareSpawn()
        let view = spawn.spawnView
        let state = SpawnViewState(view)
        let id = fixture.id(spawn)
        let brigadoon = fixture.open("Brigadoon")
        fixture.coordinator.move(fixture.id(brigadoon), .newWindow(topLeft: nil))
        let targetID = try fixture.windowID(of: brigadoon)
        let target = try #require(fixture.coordinator.controllers[targetID]?.window as? ContainerWindow)

        let pasteboard = NSPasteboard(name: NSPasteboard.Name("LayoutSpikeTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        try #require(pasteboard.writeObjects([try #require(fixture.coordinator.drag.pasteboardItem(for: id))]))
        let drag = fixture.coordinator.drag
        drag.sessionBegan()
        #expect(target.performDragOperation(FakeDraggingInfo(pasteboard: pasteboard)))
        drag.sessionEnded(dragging: id, at: CGPoint(x: 400, y: 400), event: nil)

        let deadline = Date.now.addingTimeInterval(5)
        while store.windowID(containing: id) != targetID, Date.now < deadline {
            await Task.yield()
            spinRunLoop(0.01)
        }
        #expect(store.windowID(containing: id) == targetID)
        try expectKept(spawn, view, state, in: target)
    }

    @Test("A move or style switch adds the view to its new window once, at most after one removal")
    func windowMoveCallbacks() throws {
        let spawn = try prepareSpawn()
        let view = spawn.spawnView
        view.clearWindowMoveLog()

        fixture.coordinator.move(fixture.id(spawn), .newWindow(topLeft: nil))
        let moveLog = view.windowMoveLog
        view.clearWindowMoveLog()
        store.setDisplayStyle(.tabbed)
        let styleLog = view.windowMoveLog

        // A move either reparents the view straight into the new window or
        // takes it out of the old one first, depending on which window the
        // coordinator updates first. A style switch always takes it out,
        // because the old display is torn down.
        let direct = ["will:window", "did:window"]
        #expect(moveLog == direct || moveLog == ["will:nil", "did:nil"] + direct, "\(moveLog)")
        #expect(styleLog == ["will:nil", "did:nil"] + direct)
    }
}
