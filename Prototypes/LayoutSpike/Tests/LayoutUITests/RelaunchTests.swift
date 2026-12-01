import AppKit
import LayoutModel
@testable import LayoutUI
import Testing
@testable import LayoutSpike

/// What a relaunch should restore for one window: its views, frame, sidebar
/// width and collapse, expanded rows, and title.
struct WindowSnapshot: Equatable {
    var outline: [String]
    var frame: NSRect
    /// Rounded to whole points, and `nil` while the view list is collapsed.
    var sidebarWidth: Int?
    var isViewListCollapsed: Bool
    var expandedPaths: [String]
    var title: String
}

extension CoordinatorFixture {
    /// Every open window's restorable state, by window ID.
    func snapshot() throws -> [WindowID: WindowSnapshot] {
        var windows: [WindowID: WindowSnapshot] = [:]
        for id in store.windowIDs {
            let state = try #require(store.window(id))
            let window = try #require(try controller(id).window)
            let display = try self.display(id)
            display.view.layoutSubtreeIfNeeded()
            windows[id] = WindowSnapshot(
                outline: state.allNodes.map { ($0.isPlaceholder ? "*" : "") + $0.path.rawValue },
                frame: window.frame,
                sidebarWidth: display.isViewListCollapsed ? nil : Int(display.sidebarWidth.rounded()),
                isViewListCollapsed: display.isViewListCollapsed,
                expandedPaths: state.allNodes.filter { display.sidebar.isExpanded($0.id) }.map(\.path.rawValue),
                title: window.title
            )
        }
        return windows
    }
}

/// Compares snapshots window by window, so a failure names the window and
/// shows both states.
@MainActor
func expectSame(
    _ after: [WindowID: WindowSnapshot],
    _ before: [WindowID: WindowSnapshot],
    sourceLocation: SourceLocation = #_sourceLocation
) {
    #expect(Set(after.keys) == Set(before.keys), sourceLocation: sourceLocation)
    for (id, window) in before {
        #expect(after[id] == window, "Window \(id)", sourceLocation: sourceLocation)
    }
}

/// Stage 7: Simulate Relaunch restores each view's window and each window's
/// layout from the saved defaults alone.
@MainActor
@Suite(.cleansUpWindows)
final class RelaunchTests {
    private let temporary = TemporaryDefaults()
    private lazy var session = SpikeSession(userDefaults: temporary.userDefaults)
    private lazy var fixture = CoordinatorFixture(session: session)
    private var store: LayoutStore { session.store }

    init() {
        _ = NSApplication.shared
    }

    /// Opens the sample views, moves one to a new window, and changes every
    /// kind of layout state that a relaunch should restore.
    private func arrangeLayout(policy: GroupingPolicy) throws {
        session.defaults.grouping = policy
        _ = fixture
        session.openSampleViews()
        // A7, A6: a window created by a move, and a remembered mapping.
        store.moveSubtree("spike:Avalon:chat", to: .newWindow)
        let chatWindow = try #require(store.windowID(containing: "spike:Avalon:chat"))
        store.renameWindow(chatWindow, to: "Chat")

        let worldWindow = try #require(store.windowID(containing: "spike:Avalon"))
        try fixture.display(worldWindow).sidebar.expand("spike:Avalon")
        let brigadoonWindow = try #require(store.windowID(containing: "spike:Gandalf@Brigadoon"))
        try fixture.controller(brigadoonWindow).toggleViewList(nil)

        for (index, id) in store.windowIDs.enumerated() {
            let offset = CGFloat(index * 30)
            let window = try #require(try fixture.controller(id).window)
            window.setFrame(NSRect(x: 120 + offset, y: 100 + offset, width: 760 + offset, height: 520), display: true)
            let display = try fixture.display(id)
            if !display.isViewListCollapsed {
                display.splitView.setPosition(210 + offset, ofDividerAt: 0)
                display.view.layoutSubtreeIfNeeded()
            }
        }
    }

    @Test("A1, A7, W1, W2, D1: a relaunch reopens every view in its window, with the window's layout", arguments: GroupingPolicy.allCases)
    func roundTrip(policy: GroupingPolicy) throws {
        try arrangeLayout(policy: policy)
        let before = try fixture.snapshot()
        let content = try #require(session.content.controller(for: "spike:Avalon"))
        let controllers = fixture.coordinator.controllers

        session.simulateRelaunch()

        expectSame(try fixture.snapshot(), before)
        #expect(Set(fixture.coordinator.controllers.keys) == Set(controllers.keys))
        for (id, controller) in fixture.coordinator.controllers {
            #expect(controller !== controllers[id], "Window \(id) was not closed and reopened.")
        }
        #expect(session.content.controller(for: "spike:Avalon") === content)
        #expect(store.viewRecordsInOpenOrder.map(\.path.rawValue) == SpikeSession.samplePaths)
    }

    @Test("Relaunching twice gives the same layout, so restoring does not change what is saved")
    func repeatedRelaunch() throws {
        try arrangeLayout(policy: .automatic)
        let before = try fixture.snapshot()

        session.simulateRelaunch()
        session.simulateRelaunch()

        expectSame(try fixture.snapshot(), before)
    }

    @Test("A relaunch closes no live view's session and asks for no confirmation")
    func relaunchWithLiveViews() throws {
        _ = fixture
        store.addView(ViewRecord(id: "spike:Avalon", path: path("Avalon"), isLiveSelf: true))
        var confirmations = 0
        store.addObserver { events in
            for case .confirmationNeeded in events { confirmations += 1 }
        }

        session.simulateRelaunch()

        #expect(confirmations == 0)
        #expect(store.record(for: "spike:Avalon")?.isLiveSelf == true)
    }
}

/// Checks that a window shows a Lemuria frame as Atlantis did: the frame's
/// origin where Lemuria saved it, and Lemuria's content size below the title
/// bar and toolbar.
@MainActor
func expectLegacyFrame(_ window: NSWindow, _ legacy: NSRect, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(window.frame.origin == legacy.origin, sourceLocation: sourceLocation)
    #expect(window.contentLayoutRect.size == legacy.size, sourceLocation: sourceLocation)
    #expect(window.frame.height > legacy.height, sourceLocation: sourceLocation)
}

/// Stage 7: windows open with Lemuria's saved layout when the prototype has
/// none of its own.
@MainActor
@Suite(.cleansUpWindows)
final class LegacyLayoutTests {
    private let fixture = CoordinatorFixture()
    private let windowID = uniqueWindowID()

    private func importing(_ values: [String: Any]) {
        LegacyLayoutImport(values: values).apply(to: fixture.defaults)
    }

    @Test("W2: a window without a saved frame opens at Lemuria's frame and saves it as its own")
    func legacyFrame() throws {
        importing([
            "lemuria.windowPos.x.\(windowID.rawValue)": 140.0,
            "lemuria.windowPos.y.\(windowID.rawValue)": 120.0,
            "lemuria.windowSize.width.\(windowID.rawValue)": 760.0,
            "lemuria.windowSize.height.\(windowID.rawValue)": 480.0,
        ])

        fixture.open("Avalon", in: windowID)

        let controller = try fixture.controller(windowID)
        let window = try #require(controller.window)
        #expect(controller.restoredFrame)
        expectLegacyFrame(window, NSRect(x: 140, y: 120, width: 760, height: 480))
        #expect(fixture.defaults.windowFrame(named: windowID.rawValue) == window.frameDescriptor)
    }

    @Test("W2: a legacy frame is saved as the window's own even when it matches the default frame")
    func legacyFrameMatchingDefault() throws {
        // Measure the chrome on a window that has no legacy frame.
        let probe = uniqueWindowID()
        fixture.open("Probe", in: probe)
        let probeWindow = try #require(try fixture.controller(probe).window)
        let content = probeWindow.contentLayoutRect.size
        let origin = ContainerWindowController.defaultContentRect.origin
        fixture.defaults.setLegacyWindowFrame(
            LegacyWindowFrame(x: origin.x, y: origin.y, width: content.width, height: content.height),
            for: windowID
        )

        fixture.open("Avalon", in: windowID)

        let window = try #require(try fixture.controller(windowID).window)
        #expect(window.frame == probeWindow.frame)
        #expect(fixture.defaults.windowFrame(named: windowID.rawValue) == window.frameDescriptor)
    }

    @Test("W2: a legacy size alone opens at the default position")
    func legacySizeOnly() throws {
        fixture.defaults.setLegacyWindowFrame(LegacyWindowFrame(width: 700, height: 450), for: windowID)

        fixture.open("Avalon", in: windowID)

        let window = try #require(try fixture.controller(windowID).window)
        let origin = ContainerWindowController.defaultContentRect.origin
        expectLegacyFrame(window, NSRect(origin: origin, size: NSSize(width: 700, height: 450)))
    }

    @Test("W2: the window's own saved frame wins over Lemuria's")
    func ownFrameWins() throws {
        fixture.open("Avalon", in: windowID)
        let window = try #require(try fixture.controller(windowID).window)
        window.setFrame(NSRect(x: 180, y: 160, width: 820, height: 540), display: true)
        let saved = window.frameDescriptor
        fixture.store.closeWindow(windowID)
        fixture.defaults.setLegacyWindowFrame(LegacyWindowFrame(x: 40, y: 40, width: 600, height: 400), for: windowID)

        fixture.open("Avalon", in: windowID)

        #expect(try #require(try fixture.controller(windowID).window).frameDescriptor == saved)
    }

    @Test("D1: an imported sidebar width and expanded rows apply when the window opens")
    func legacySidebar() throws {
        importing([
            "RBSplitView V \(windowID.rawValue)": "2 236 600",
            "lemuria.outlineView.width.\(windowID.rawValue)": "200.000000",
            "lemuria.itemExpanded.\(windowID.rawValue).Avalon": true,
            "lemuria.itemExpanded.\(windowID.rawValue).Brigadoon": false,
        ])

        let avalon = fixture.open("Avalon", in: windowID)
        fixture.open("Avalon:chat", in: windowID)
        let brigadoon = fixture.open("Brigadoon", in: windowID)
        fixture.open("Brigadoon:ooc", in: windowID)

        let display = try fixture.display(windowID)
        display.view.layoutSubtreeIfNeeded()
        #expect(abs(display.sidebarWidth - 236) < 1)
        #expect(display.sidebar.isExpanded(avalon))
        #expect(!display.sidebar.isExpanded(brigadoon))
    }

    @Test("D1: a collapsed imported view list opens collapsed at Lemuria's size, and expands to the imported width")
    func legacyCollapsedSidebar() throws {
        importing([
            "RBSplitView V \(windowID.rawValue)": "2 -180 600",
            "lemuria.windowPos.x.\(windowID.rawValue)": 150.0,
            "lemuria.windowPos.y.\(windowID.rawValue)": 130.0,
            "lemuria.windowSize.width.\(windowID.rawValue)": 600.0,
            "lemuria.windowSize.height.\(windowID.rawValue)": 450.0,
        ])

        fixture.open("Avalon", in: windowID)

        let controller = try fixture.controller(windowID)
        let window = try #require(controller.window)
        let display = try fixture.display(windowID)
        #expect(display.isViewListCollapsed)
        expectLegacyFrame(window, NSRect(x: 150, y: 130, width: 600, height: 450))

        controller.toggleViewList(nil)
        display.view.layoutSubtreeIfNeeded()

        #expect(!display.isViewListCollapsed)
        #expect(abs(display.sidebarWidth - 180) < 1)
    }
}

/// Stage 7: importing an export of Atlantis's defaults through the session.
@MainActor
@Suite(.cleansUpWindows)
final class LemuriaImportTests {
    private let temporary = TemporaryDefaults()
    private lazy var session = SpikeSession(userDefaults: temporary.userDefaults)
    private lazy var fixture = CoordinatorFixture(session: session)
    private var store: LayoutStore { session.store }
    private let export = TemporaryDefaults.directory.appending(path: "\(UUID().uuidString).plist")

    init() {
        _ = NSApplication.shared
    }

    deinit {
        try? FileManager.default.removeItem(at: export)
    }

    private func writeExport(_ values: [String: Any]) throws {
        try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0).write(to: export)
    }

    @Test("A1, W1, W2, D1: an import replaces the saved layout and reopens the views as Atlantis placed them")
    func importReopensViews() throws {
        _ = fixture
        session.openSampleViews()
        store.moveSubtree("spike:Gandalf@Brigadoon", to: .newWindow)
        let oldWindow = try #require(store.windowID(containing: "spike:Gandalf@Brigadoon"))
        temporary.userDefaults.set("kept", forKey: "NSToolbar Configuration spike-test")
        let content = try #require(session.content.controller(for: "spike:Avalon"))
        try writeExport([
            "lemuria.window.behavior": "contained",
            "lemuria.viewWindow.Avalon:chat": "lemuria_window:1",
            "lemuria.windowName.lemuria_window:1": "Chat",
            "lemuria.windowPos.x.lemuria_window:1": 160.0,
            "lemuria.windowPos.y.lemuria_window:1": 140.0,
            "lemuria.windowSize.width.lemuria_window:1": 640.0,
            "lemuria.windowSize.height.lemuria_window:1": 420.0,
            "RBSplitView V lemuria_main": "2 222 700",
            "lemuria.itemExpanded.lemuria_main.Avalon": true,
            "NSWindow Frame Other": "ignored",
        ])

        let summary = try session.importLemuriaLayout(from: export)

        #expect(summary.skipped.isEmpty)
        #expect(Set(store.windowIDs) == [.main, "lemuria_window:1"])
        #expect(store.windowID(containing: "spike:Avalon:chat") == "lemuria_window:1")
        #expect(store.windowID(containing: "spike:Gandalf@Brigadoon") == .main)
        #expect(session.defaults.rememberedWindow(for: path("Gandalf@Brigadoon")) == nil)
        #expect(fixture.coordinator.controllers[oldWindow] == nil)
        #expect(store.title(for: "lemuria_window:1") == "Chat - Avalon (chat)")

        let chat = try #require(try fixture.controller("lemuria_window:1").window)
        expectLegacyFrame(chat, NSRect(x: 160, y: 140, width: 640, height: 420))
        let main = try fixture.display(.main)
        main.view.layoutSubtreeIfNeeded()
        #expect(abs(main.sidebarWidth - 222) < 1)
        #expect(main.sidebar.isExpanded("spike:Avalon"))

        #expect(temporary.userDefaults.string(forKey: "NSToolbar Configuration spike-test") == "kept")
        #expect(temporary.userDefaults.object(forKey: "NSWindow Frame Other") == nil)
        #expect(session.content.controller(for: "spike:Avalon") === content)
    }

    @Test("A file that cannot be read changes nothing")
    func unreadableExport() throws {
        _ = fixture
        session.openSampleViews()
        session.defaults.grouping = .scattered
        let windows = store.windowIDs

        #expect(throws: (any Error).self) {
            try session.importLemuriaLayout(from: export)
        }

        #expect(store.windowIDs == windows)
        #expect(session.defaults.grouping == .scattered)
    }
}
