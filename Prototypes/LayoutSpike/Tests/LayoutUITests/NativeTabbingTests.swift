import AppKit
import LayoutModel
@testable import LayoutUI
import Testing

/// A store mirrored into native tab groups for one test.
@MainActor
final class NativeTabbingFixture {
    /// Live fixtures, with the test that created each.
    private static var live: [(test: Test.ID?, fixture: NativeTabbingFixture)] = []

    /// Cleans up the fixtures the finished test created.
    static func cleanUp(after test: Test.ID) {
        for (owner, fixture) in live where owner == nil || owner == test {
            fixture.coordinator.closeAll()
        }
        live.removeAll { $0.test == nil || $0.test == test }
    }

    let store = LayoutStore(defaults: LayoutDefaults(), appName: "Atlantis") { _ in 0 }
    private(set) var coordinator: NativeTabbingCoordinator!
    private(set) var contents: [ViewID: TestContent] = [:]

    init() {
        _ = NSApplication.shared
        // Merge All Windows takes every window with the identifier, so each
        // test has its own, and parallel tests' windows stay out.
        coordinator = NativeTabbingCoordinator(store: store, tabbingIdentifier: "LayoutSpikeTests.\(UUID().uuidString)") { [weak self] id in
            self?.content(for: id)
        }
        Self.live.append((Test.current?.id, self))
    }

    private func content(for id: ViewID) -> TestContent {
        if let content = contents[id] { return content }
        let content = TestContent()
        contents[id] = content
        return content
    }

    @discardableResult
    func open(_ pathString: String, in windowID: WindowID = .main) -> ViewID {
        let id = ViewID(rawValue: "test:\(pathString)")
        store.addView(ViewRecord(id: id, path: path(pathString)), to: windowID)
        return id
    }

    func window(_ id: ViewID) throws -> NSWindow {
        try #require(coordinator.windows[id])
    }

    /// Tab names in each group, by the store window its first tab belongs to.
    func tabs(_ windowID: WindowID) throws -> [String] {
        let first = try #require(store.window(windowID)?.viewsInDisplayOrder.first)
        return try window(first.id).tabGroup?.windows.map(\.tab.title) ?? []
    }

    /// Waits for the coordinator to reconcile a native change.
    func settle(until condition: () -> Bool) {
        let deadline = Date.now.addingTimeInterval(3)
        while !condition(), Date.now < deadline {
            spinRunLoop(0.02)
        }
    }
}

/// Stage 9: native window tabbing as the tabbed style.
@MainActor
@Suite(.cleansUpWindows)
final class NativeTabbingTests {
    private let fixture = NativeTabbingFixture()
    private var store: LayoutStore { fixture.store }

    @Test("D3: each store window is one tab group, with a tab per real view in display order and none for placeholders")
    func groups() throws {
        fixture.open("Avalon:chat")
        fixture.open("Avalon:ooc")
        fixture.open("Brigadoon")
        fixture.open("Zed", in: "other")

        #expect(try fixture.tabs(.main) == ["chat", "ooc", "Brigadoon"])
        #expect(try fixture.tabs("other") == ["Zed"])
        #expect(try fixture.window("test:Zed").tabGroup !== fixture.window("test:Brigadoon").tabGroup)
        #expect(try fixture.window("test:Brigadoon").title == "Atlantis - Avalon (chat)")
    }

    @Test("V2: selecting a tab selects its view, and selecting a view selects its tab")
    func selection() throws {
        let chat = fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        let group = try #require(try fixture.window(chat).tabGroup)

        group.selectedWindow = try fixture.window(brigadoon)
        #expect(store.window(.main)?.selectedViewID == brigadoon)

        store.selectView(chat)
        #expect(group.selectedWindow === (try fixture.window(chat)))
    }

    @Test("A7, A6: Move Tab to New Window makes a new store window, remembered for the view")
    func moveTabToNewWindow() throws {
        fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        let window = try fixture.window(brigadoon)
        let content = try #require(fixture.contents[brigadoon])

        window.moveTabToNewWindow(nil)
        fixture.settle { store.windowID(containing: brigadoon) != .main }

        let newWindow = try #require(store.windowID(containing: brigadoon))
        #expect(newWindow != .main)
        #expect(newWindow.rawValue.hasPrefix("lemuria_window:"))
        #expect(store.defaults.rememberedWindow(for: path("Brigadoon")) == newWindow)
        #expect(try fixture.tabs(.main) == ["Avalon"])
        // The content never left its own window.
        #expect(content.view.window === window)
    }

    @Test("A7: the group a store window owned keeps it, even when more of its tabs left together")
    func ownerKeepsWindow() throws {
        let avalon = fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        let zed = fixture.open("Zed")
        let brigadoonWindow = try fixture.window(brigadoon)
        let zedWindow = try fixture.window(zed)

        // Two tabs leave before the coordinator reconciles.
        brigadoonWindow.moveTabToNewWindow(nil)
        zedWindow.tabGroup?.removeWindow(zedWindow)
        brigadoonWindow.addTabbedWindow(zedWindow, ordered: .above)
        fixture.settle { store.windowID(containing: brigadoon) != .main }

        #expect(store.windowID(containing: avalon) == .main)
        let newWindow = try #require(store.windowID(containing: brigadoon))
        #expect(newWindow != .main)
        #expect(store.windowID(containing: zed) == newWindow)
        #expect(try fixture.tabs(newWindow) == ["Brigadoon", "Zed"])
    }

    @Test("G3: merging all windows moves every view into the store window whose group survived")
    func mergeAll() throws {
        let avalon = fixture.open("Avalon")
        fixture.open("Brigadoon")
        let zed = fixture.open("Zed", in: "other")

        try fixture.window(zed).mergeAllWindows(nil)
        fixture.settle { store.windowIDs.count == 1 }

        let survivor = try #require(store.windowIDs.first)
        #expect(store.windowIDs == [survivor])
        #expect(store.windowID(containing: zed) == survivor)
        #expect(store.windowID(containing: avalon) == survivor)
        #expect(try fixture.tabs(survivor) == ["Avalon", "Brigadoon", "Zed"])
    }

    @Test("G3: a tab added to another group moves its view there")
    func tabIntoOtherGroup() throws {
        let avalon = fixture.open("Avalon")
        fixture.open("Brigadoon")
        let zed = fixture.open("Zed", in: "other")
        fixture.open("Yarrow", in: "other")
        let avalonWindow = try fixture.window(avalon)

        avalonWindow.tabGroup?.removeWindow(avalonWindow)
        try fixture.window(zed).addTabbedWindow(avalonWindow, ordered: .above)
        fixture.settle { store.windowID(containing: avalon) == "other" }

        #expect(store.windowID(containing: avalon) == "other")
        #expect(try fixture.tabs("other") == ["Avalon", "Yarrow", "Zed"])
    }

    @Test("D3: reordered tabs go back to the store's order")
    func reorderUndone() throws {
        let avalon = fixture.open("Avalon")
        fixture.open("Brigadoon")
        fixture.open("Zed")
        let group = try #require(try fixture.window(avalon).tabGroup)
        let avalonWindow = try fixture.window(avalon)

        group.removeWindow(avalonWindow)
        group.insertWindow(avalonWindow, at: 2)
        fixture.settle { (try? fixture.tabs(.main)) == ["Avalon", "Brigadoon", "Zed"] }

        #expect(try fixture.tabs(.main) == ["Avalon", "Brigadoon", "Zed"])
    }

    @Test("H5, G1: a world's tab moved out takes its spawns' tabs along, because the store moves the subtree")
    func subtreeFollows() throws {
        let avalon = fixture.open("Avalon")
        let chat = fixture.open("Avalon:chat")
        fixture.open("Brigadoon")

        try fixture.window(avalon).moveTabToNewWindow(nil)
        fixture.settle { store.windowID(containing: chat) != .main }

        let newWindow = try #require(store.windowID(containing: avalon))
        #expect(newWindow != .main)
        #expect(store.windowID(containing: chat) == newWindow)
        #expect(try fixture.window(chat).tabGroup === fixture.window(avalon).tabGroup)
        #expect(try fixture.tabs(.main) == ["Brigadoon"])
    }

    @Test("V1: closing a tab closes a view that is not live, and its window")
    func closeTab() throws {
        fixture.open("Avalon")
        let brigadoon = fixture.open("Brigadoon")
        let window = try fixture.window(brigadoon)

        #expect(!fixture.coordinator.windowShouldClose(window))

        #expect(store.record(for: brigadoon) == nil)
        #expect(!window.isVisible)
        #expect(try fixture.tabs(.main) == ["Avalon"])
    }

    @Test("Y4: each tab's accessory view shows the view's unseen count, including its spawns'")
    func accessoryCounts() throws {
        let avalon = fixture.open("Avalon")
        let chat = fixture.open("Avalon:chat")
        store.recordActivity(for: chat)
        store.recordActivity(for: chat)
        store.recordActivity(for: avalon)

        let avalonLabel = try #require(try fixture.window(avalon).tab.accessoryView as? NSTextField)
        let chatLabel = try #require(try fixture.window(chat).tab.accessoryView as? NSTextField)
        #expect(avalonLabel.stringValue == "3")
        #expect(chatLabel.stringValue == "2")
    }
}
