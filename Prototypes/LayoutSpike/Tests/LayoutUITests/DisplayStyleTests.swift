import AppKit
import LayoutModel
@testable import LayoutUI
import Testing
@testable import LayoutSpike

extension CoordinatorFixture {
    func tabbed(_ id: WindowID) throws -> TabbedDisplayController {
        try #require(try controller(id).display as? TabbedDisplayController)
    }

    func anyDisplay(_ id: WindowID) throws -> any DisplayController {
        try #require(try controller(id).display)
    }
}

@MainActor
@Suite(.cleansUpWindows)
final class TabbedStyleTests {
    private let fixture = CoordinatorFixture()
    private var store: LayoutStore { fixture.store }
    private let windowID = uniqueWindowID()

    init() {
        fixture.defaults.displayStyle = .tabbed
    }

    @Test("D3: one tab per real view, in tree order, without placeholders")
    func tabOrder() throws {
        let chat = fixture.open("Avalon:chat", in: windowID)
        let notepad = fixture.open("Avalon:Notepad", in: windowID)
        let brigadoon = fixture.open("Brigadoon", in: windowID)

        let strip = try fixture.tabbed(windowID).strip
        #expect(strip.tabs.map(\.id) == [notepad, chat, brigadoon])
        #expect(strip.tabs.map(\.name) == ["Notepad", "chat", "Brigadoon"])
        #expect(strip.tabs.filter(\.isSelected).map(\.id) == [chat])
    }

    @Test("D3: closing a tab with its close button selects the previous tab, or the next when it was first", arguments: [
        ("Avalon", "Brigadoon"),
        ("Brigadoon", "Avalon"),
        ("Dunsinane", "Camelot"),
    ])
    func closeTab(closed: String, expected: String) throws {
        for name in ["Avalon", "Brigadoon", "Camelot", "Dunsinane"] {
            fixture.open(name, in: windowID)
        }
        let closedID = ViewID(rawValue: "test:\(closed)")
        store.selectView(closedID)
        let strip = try fixture.tabbed(windowID).strip

        strip.close(closedID)

        #expect(!strip.tabs.map(\.id).contains(closedID))
        #expect(strip.tabs.filter(\.isSelected).map(\.id) == [ViewID(rawValue: "test:\(expected)")])
    }

    @Test("D3, V1: a live tab's close button asks first")
    func closeLiveTab() throws {
        let avalon = fixture.open("Avalon", in: windowID, live: true)
        let window = try #require(try fixture.controller(windowID).window)

        try fixture.tabbed(windowID).strip.close(avalon)

        #expect(window.attachedSheet != nil)
        #expect(store.record(for: avalon) != nil)
    }

    @Test("D3: choosing a tab selects its view")
    func chooseTab() throws {
        fixture.open("Avalon", in: windowID)
        let brigadoon = fixture.open("Brigadoon", in: windowID)

        try fixture.tabbed(windowID).strip.choose(brigadoon)

        #expect(store.window(windowID)?.selectedViewID == brigadoon)
        #expect(try fixture.tabbed(windowID).contentHost.shownViewID == brigadoon)
    }

    @Test("D3: collapsing the view list hides the tab bar without resizing the window")
    func collapseHidesStrip() throws {
        fixture.open("Avalon", in: windowID)
        let controller = try fixture.controller(windowID)
        let width = try #require(controller.window).frame.width

        controller.toggleViewList(nil)

        #expect(try fixture.tabbed(windowID).isViewListCollapsed)
        #expect(try #require(controller.window).frame.width == width)
        controller.toggleViewList(nil)
        #expect(try !fixture.tabbed(windowID).isViewListCollapsed)
    }

    @Test("D3, Y4: each tab shows its view's own count")
    func tabCounts() throws {
        fixture.open("Avalon", in: windowID)
        let chat = fixture.open("Avalon:chat", in: windowID)

        store.recordActivity(for: chat)
        store.recordActivity(for: chat)

        let tab = try #require(try fixture.tabbed(windowID).strip.tabs.first { $0.id == chat })
        #expect(tab.count == 2)
    }
}

@MainActor
@Suite(.cleansUpWindows)
final class SidebarActivityTests {
    private let fixture = CoordinatorFixture()
    private var store: LayoutStore { fixture.store }
    private let windowID = uniqueWindowID()

    /// Opens Avalon with a chat child, then records one line on Avalon and
    /// two on its chat. Avalon is selected but not focused, so all count.
    private func openWorldWithActivity() -> (world: ViewID, chat: ViewID) {
        let world = fixture.open("Avalon", in: windowID)
        let chat = fixture.open("Avalon:chat", in: windowID)
        store.recordActivity(for: world)
        store.recordActivity(for: chat)
        store.recordActivity(for: chat)
        return (world, chat)
    }

    @Test("Y4: the source style badge shows the own count when expanded and the total when collapsed")
    func sourceBadge() throws {
        let (world, chat) = openWorldWithActivity()
        let sidebar = try fixture.display(windowID).sidebar

        sidebar.expand(world)
        #expect(sidebar.cell(for: world)?.badge.count == 1)
        #expect(sidebar.cell(for: chat)?.badge.count == 2)
        #expect(sidebar.cell(for: chat)?.accessibilityValue() as? String == "2 unseen lines")

        sidebar.collapse(world)
        #expect(sidebar.cell(for: world)?.badge.count == 3)
        #expect(sidebar.cell(for: world)?.accessibilityValue() as? String == "3 unseen lines")
    }

    @Test("Y4: the badge clears when the view gains focus")
    func badgeClearsOnFocus() throws {
        let (world, _) = openWorldWithActivity()
        let sidebar = try fixture.display(windowID).sidebar
        sidebar.expand(world)

        store.setKeyWindow(windowID)

        #expect(sidebar.cell(for: world)?.badge.count == 0)
        #expect(sidebar.cell(for: world)?.badge.isHidden == true)
    }

    @Test("D2, Y4: the outline style shows red for own activity and yellow for a collapsed row's descendants")
    func outlineLights() throws {
        fixture.defaults.displayStyle = .outline
        let world = fixture.open("Avalon", in: windowID)
        let chat = fixture.open("Avalon:chat", in: windowID)
        store.recordActivity(for: chat)
        let sidebar = try fixture.display(windowID).sidebar

        sidebar.expand(world)
        #expect(sidebar.cell(for: world)?.light.light == ActivityLightButton.Light.none)
        #expect(sidebar.cell(for: chat)?.light.light == .own)
        #expect(sidebar.cell(for: chat)?.accessibilityValue() as? String == "Unseen activity")

        sidebar.collapse(world)
        #expect(sidebar.cell(for: world)?.light.light == .descendants)
        #expect(sidebar.cell(for: world)?.accessibilityValue() as? String == "Unseen activity in views below")

        store.recordActivity(for: world)
        #expect(sidebar.cell(for: world)?.light.light == .own, "Own activity takes precedence")
    }

    @Test("D2: hovering the light shows a close button, and clicking it requests a close")
    func outlineHoverClose() throws {
        fixture.defaults.displayStyle = .outline
        fixture.open("Avalon", in: windowID)
        let brigadoon = fixture.open("Brigadoon", in: windowID)
        let light = try #require(try fixture.display(windowID).sidebar.cell(for: brigadoon)?.light)
        #expect(light.image == nil)
        #expect(light.accessibilityLabel() == "Close Brigadoon")

        light.mouseEntered(with: try #require(Self.mouseEvent(.mouseEntered)))
        #expect(light.isHovering)
        #expect(light.image != nil)

        // `performClick(_:)` runs a nested event loop for the highlight, which
        // can run other tests' main-actor work in the middle of this one.
        // Sending the action exercises the same target and action.
        #expect(light.sendAction(light.action, to: light.target))

        #expect(store.record(for: brigadoon) == nil)
    }

    @Test("D2: the outline style shows view icons only with lemuria.display.trafficIcon")
    func outlineIcons() throws {
        fixture.defaults.displayStyle = .outline
        let world = fixture.open("Avalon", in: windowID)
        let sidebar = try fixture.display(windowID).sidebar
        #expect(sidebar.cell(for: world)?.imageView?.isHidden == true)

        fixture.defaults.showsTrafficIcon = true
        sidebar.refreshRows()

        #expect(sidebar.cell(for: world)?.imageView?.isHidden == false)
    }

    @Test("D2: every outline row is small, and source top-level rows are large")
    func rowSizes() throws {
        let world = fixture.open("Avalon", in: windowID)
        let source = try fixture.display(windowID).sidebar
        let sourceHeight = source.outlineView.rect(ofRow: source.outlineView.row(forItem: source.outlineView.item(atRow: 0))).height
        #expect(sourceHeight == 32)

        store.setDisplayStyle(.outline)
        let outline = try fixture.display(windowID).sidebar
        #expect(outline.mode == .outline)
        #expect(outline.outlineView.rect(ofRow: 0).height < 32)
        _ = world
    }

    private static func mouseEvent(_ type: NSEvent.EventType) -> NSEvent? {
        NSEvent.enterExitEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)
    }
}

@MainActor
@Suite(.cleansUpWindows)
final class NavigationInStylesTests {
    private let fixture = CoordinatorFixture()

    @Test("V6: Next View follows each style's order, skipping rows under a collapsed parent in the sidebar styles", arguments: [
        (DisplayStyle.source, "Brigadoon"),
        (.outline, "Brigadoon"),
        (.tabbed, "Avalon:chat"),
    ])
    func next(style: DisplayStyle, expected: String) throws {
        fixture.defaults.displayStyle = style
        let windowID = uniqueWindowID()
        let world = fixture.open("Avalon", in: windowID)
        fixture.open("Avalon:chat", in: windowID)
        fixture.open("Brigadoon", in: windowID)
        if let sidebar = (try fixture.controller(windowID).display as? SidebarDisplayController)?.sidebar {
            sidebar.collapse(world)
        }

        try fixture.controller(windowID).selectNextView(nil)

        #expect(fixture.store.window(windowID)?.selectedViewID == ViewID(rawValue: "test:\(expected)"))
    }

    @Test("V6: Previous View wraps in each style", arguments: DisplayStyle.allCases)
    func previousWraps(style: DisplayStyle) throws {
        fixture.defaults.displayStyle = style
        let windowID = uniqueWindowID()
        fixture.open("Avalon", in: windowID)
        let brigadoon = fixture.open("Brigadoon", in: windowID)

        try fixture.controller(windowID).selectPreviousView(nil)

        #expect(fixture.store.window(windowID)?.selectedViewID == brigadoon)
    }
}

@MainActor
@Suite(.cleansUpWindows)
final class StyleSwitchTests {
    private let fixture = CoordinatorFixture()
    private var store: LayoutStore { fixture.store }

    @Test("D4: switching styles with three windows open keeps each tree, selection, expansion, frame, and content view")
    func switchStyles() throws {
        let one = uniqueWindowID()
        let two = uniqueWindowID()
        let three = uniqueWindowID()
        let avalon = fixture.open("Avalon", in: one)
        fixture.open("Avalon:chat", in: one)
        let brigadoon = fixture.open("Brigadoon", in: two)
        fixture.open("Brigadoon:ooc", in: two)
        let camelot = fixture.open("Camelot:chat", in: three)
        try fixture.display(one).sidebar.expand(avalon)
        try fixture.display(two).sidebar.collapse(brigadoon)
        let windows = [one, two, three]
        let frames = try windows.map { try #require(try fixture.controller($0).window).frame }
        let selections = windows.map { store.window($0)?.selectedViewID }
        let contentViews = try selections.map { selection in
            let id = try #require(selection)
            return try #require(fixture.contents[id]).view
        }

        for style in [DisplayStyle.tabbed, .outline, .source] {
            store.setDisplayStyle(style)

            for (index, windowID) in windows.enumerated() {
                let display = try fixture.anyDisplay(windowID)
                #expect(display.style == style)
                #expect(try #require(try fixture.controller(windowID).window).frame == frames[index])
                #expect(store.window(windowID)?.selectedViewID == selections[index])
                #expect(display.contentHost.shownController?.view === contentViews[index])
                #expect(contentViews[index].window === (try fixture.controller(windowID).window))
            }
            let expected = store.window(one).map { $0.viewsInDisplayOrder.map(\.id) }
            if style == .tabbed {
                #expect(try fixture.tabbed(one).displayOrder == expected)
            } else {
                #expect(try fixture.display(one).sidebar.isExpanded(avalon))
                #expect(try !fixture.display(two).sidebar.isExpanded(brigadoon))
                #expect(try fixture.display(three).sidebar.visibleViewIDs == [camelot])
            }
        }
    }

    @Test("D4: a collapsed view list stays collapsed across styles without resizing the window")
    func collapsedAcrossStyles() throws {
        let windowID = uniqueWindowID()
        fixture.open("Avalon", in: windowID)
        let controller = try fixture.controller(windowID)
        controller.toggleViewList(nil)
        let frame = try #require(controller.window).frame

        store.setDisplayStyle(.tabbed)
        #expect(try fixture.tabbed(windowID).isViewListCollapsed)
        store.setDisplayStyle(.source)
        #expect(try fixture.display(windowID).isViewListCollapsed)
        #expect(try #require(controller.window).frame == frame)
    }
}

@MainActor
@Suite(.cleansUpWindows)
final class StyleSwitchFocusTests {
    private let fixture = CoordinatorFixture()
    private let windowID = uniqueWindowID()

    @Test("D4, V3: the focused view's content takes keyboard focus again after a style switch", arguments: [DisplayStyle.tabbed, .outline])
    func focusSurvivesStyleSwitch(style: DisplayStyle) throws {
        let avalon = fixture.open("Avalon", in: windowID)
        fixture.store.setKeyWindow(windowID)
        let content = try #require(fixture.contents[avalon])
        let window = try #require(try fixture.controller(windowID).window)
        #expect(window.firstResponder === content.textView)

        fixture.store.setDisplayStyle(style)

        #expect(content.focusCount == 2)
        #expect(window.firstResponder === content.textView)
    }
}
