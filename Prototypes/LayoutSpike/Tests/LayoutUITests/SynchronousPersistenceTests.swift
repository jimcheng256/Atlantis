import AppKit
import LayoutModel
@testable import LayoutUI
import Testing
@testable import LayoutSpike

/// The synchronous persistence pattern: layout state is saved by the
/// prototype's own code when it changes and at teardown, and AppKit's
/// deferred autosave is never used.
@MainActor
@Suite(.cleansUpWindows)
final class SynchronousPersistenceTests {
    private let fixture = CoordinatorFixture()
    private var store: LayoutStore { fixture.store }
    private let windowID = uniqueWindowID()

    @Test("No AppKit autosave keys appear in the standard defaults, even after deferred work has had time to run")
    func noAppKitAutosave() throws {
        let world = fixture.open("Avalon", in: windowID)
        fixture.open("Avalon:chat", in: windowID)
        let controller = try fixture.controller(windowID)
        let window = try #require(controller.window)
        window.setFrame(NSRect(x: 150, y: 150, width: 950, height: 650), display: true)
        try fixture.display(windowID).splitView.setPosition(240, ofDividerAt: 0)
        try fixture.display(windowID).sidebar.expand(world)
        controller.toggleViewList(nil)
        controller.toggleViewList(nil)
        store.setDisplayStyle(.outline)
        store.setDisplayStyle(.tabbed)
        store.setDisplayStyle(.source)
        store.closeWindow(windowID)

        spinRunLoop(0.5)

        #expect(standardDefaultsKeys(mentioning: windowID).isEmpty)
    }

    @Test("Closing a window saves its latest layout synchronously, with no run-loop pass")
    func teardownSavesSynchronously() throws {
        fixture.open("Avalon", in: windowID)
        let controller = try fixture.controller(windowID)
        let window = try #require(controller.window)
        let display = try fixture.display(windowID)
        window.setFrame(NSRect(x: 160, y: 170, width: 980, height: 640), display: true)
        display.splitView.setPosition(275, ofDividerAt: 0)
        display.view.layoutSubtreeIfNeeded()
        let width = display.sidebarWidth
        let frame = window.frameDescriptor

        store.closeWindow(windowID)

        #expect(fixture.defaults.sidebarWidth(for: windowID) == Double(width))
        #expect(fixture.defaults.windowFrame(named: windowID.rawValue) == frame)
    }

    @Test("D4: a divider moved just before a style switch carries over to the new display")
    func dividerCarriesOverStyleSwitch() throws {
        fixture.open("Avalon", in: windowID)
        let display = try fixture.display(windowID)
        display.splitView.setPosition(290, ofDividerAt: 0)
        display.view.layoutSubtreeIfNeeded()
        let width = display.sidebarWidth

        store.setDisplayStyle(.outline)

        let outline = try fixture.display(windowID)
        #expect(outline !== display)
        #expect(abs(outline.sidebarWidth - width) < 1)
    }

    @Test("D1: a window saved collapsed reopens collapsed at its saved size, without shrinking again")
    func collapsedWindowKeepsSize() throws {
        fixture.open("Avalon", in: windowID)
        let controller = try fixture.controller(windowID)
        controller.toggleViewList(nil)
        let collapsedWidth = try #require(controller.window).frame.width
        store.closeWindow(windowID)

        fixture.open("Avalon", in: windowID)

        let reopened = try fixture.controller(windowID)
        #expect(reopened.restoredFrame)
        #expect(try fixture.display(windowID).isViewListCollapsed)
        #expect(try #require(reopened.window).frame.width == collapsedWidth)
    }

    @Test("A3: a new scattered window at the default frame shrinks around its collapsed sidebar")
    func newCollapsedWindowShrinks() throws {
        fixture.defaults.grouping = .scattered
        let id = fixture.open("Avalon")
        let controller = try fixture.controller(WindowAssignment.scatteredWindowID(for: id))

        #expect(!controller.restoredFrame)
        #expect(try #require(controller.window).frame.width < ContainerWindowController.defaultContentRect.width)
    }
}
