import AppKit
import LayoutModel
@testable import LayoutUI
import Testing
@testable import LayoutSpike

extension CoordinatorFixture {
    /// A window's sidebar rows, top to bottom. Placeholders are marked with
    /// `*`, as in the model tests.
    func rows(_ id: WindowID) throws -> [String] {
        let outline = try display(id).sidebar.outlineView
        return (0..<outline.numberOfRows).compactMap { row in
            (outline.item(atRow: row) as? SidebarViewController.Item).map { ($0.node.isPlaceholder ? "*" : "") + $0.node.path.rawValue }
        }
    }

    /// A pasteboard carrying a dragged view, as a row or tab writes it.
    func dragPasteboard(for id: ViewID) throws -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("LayoutSpikeTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString(id.rawValue, forType: DragController.pasteboardType)
        try #require(pasteboard.writeObjects([item]))
        return pasteboard
    }
}

/// Moves through the coordinator, as drops and menu commands make them.
@MainActor
@Suite(.cleansUpWindows)
final class DetachTests {
    private let fixture = CoordinatorFixture()
    private var store: LayoutStore { fixture.store }
    private var coordinator: WindowCoordinator { fixture.coordinator }
    private let source = uniqueWindowID()
    private let other = uniqueWindowID()

    @Test("G3, H2: moving a child to another window creates a placeholder parent there and selects the child")
    func moveChild() throws {
        fixture.open("Avalon", in: source)
        let chat = fixture.open("Avalon:chat", in: source)
        fixture.open("Brigadoon", in: other)
        let chatView = try #require(fixture.content(for: chat)).view

        coordinator.move(chat, .window(other))

        #expect(try fixture.rows(other) == ["*Avalon", "Avalon:chat", "Brigadoon"])
        #expect(try fixture.rows(source) == ["Avalon"])
        #expect(store.window(other)?.selectedViewID == chat)
        #expect(try fixture.display(other).contentHost.shownController?.view === chatView)
        #expect(fixture.activated.last === (try fixture.controller(other).window))
    }

    @Test("H3: moving the parent after its child replaces the placeholder, and the emptied source closes")
    func moveParentReplacesPlaceholder() throws {
        let avalon = fixture.open("Avalon", in: source)
        let chat = fixture.open("Avalon:chat", in: source)
        fixture.open("Brigadoon", in: other)
        coordinator.move(chat, .window(other))
        let sourceWindow = try #require(try fixture.controller(source).window)

        coordinator.move(avalon, .window(other))

        #expect(try fixture.rows(other) == ["Avalon", "Avalon:chat", "Brigadoon"])
        #expect(coordinator.controllers[source] == nil)
        #expect(!sourceWindow.isVisible)
        #expect(store.window(other)?.selectedViewID == avalon)
    }

    @Test("G4, G6: moving to a new window at a drop point keeps the source's size, and the emptied source closes")
    func moveToNewWindowAtPoint() throws {
        let avalon = fixture.open("Avalon", in: source)
        let sourceWindow = try #require(try fixture.controller(source).window)
        let sourceSize = sourceWindow.frame.size
        let screen = try #require(NSScreen.main).visibleFrame
        let drop = CGPoint(x: screen.minX + 150, y: screen.maxY - 150)

        coordinator.move(avalon, .newWindow(topLeft: drop))

        let target = try #require(store.windowID(containing: avalon))
        #expect(target != source)
        #expect(target.rawValue.hasPrefix("lemuria_window:"))
        let window = try #require(try fixture.controller(target).window)
        #expect(window.frame.size == sourceSize)
        #expect(window.frame.minX == drop.x)
        #expect(window.frame.maxY == drop.y)
        #expect(fixture.defaults.windowFrame(named: target.rawValue) == window.frameDescriptor)
        #expect(coordinator.controllers[source] == nil)
        #expect(!sourceWindow.isVisible)
        #expect(fixture.activated.last === window)
    }

    @Test("G9: Move to New Window offsets the new window from its source and leaves the rest behind")
    func moveToNewWindowFromMenu() throws {
        fixture.open("Avalon", in: source)
        let brigadoon = fixture.open("Brigadoon", in: source)
        store.selectView(brigadoon)
        let controller = try fixture.controller(source)
        let sourceFrame = try #require(controller.window).frame

        controller.moveViewToNewWindow(nil)

        let target = try #require(store.windowID(containing: brigadoon))
        let frame = try #require(try fixture.controller(target).window).frame
        #expect(frame.minX == sourceFrame.minX + WindowCoordinator.newWindowOffset)
        #expect(frame.maxY == sourceFrame.maxY - WindowCoordinator.newWindowOffset)
        #expect(frame.size == sourceFrame.size)
        #expect(try fixture.rows(source) == ["Avalon"])
    }

    @Test("G5: moving to the source window changes nothing")
    func moveToSource() throws {
        fixture.open("Avalon", in: source)
        let chat = fixture.open("Avalon:chat", in: source)
        var published: [[LayoutEvent]] = []
        store.addObserver { published.append($0) }
        let rows = try fixture.rows(source)

        coordinator.move(chat, .window(source))

        #expect(published.isEmpty)
        #expect(try fixture.rows(source) == rows)
        #expect(fixture.activated.isEmpty)
    }

    @Test("G2: with dragging disabled, rows, tabs, and windows refuse drags, and the move command still works")
    func draggingDisabled() throws {
        let avalon = fixture.open("Avalon", in: source)
        fixture.open("Brigadoon", in: other)
        let pasteboard = try fixture.dragPasteboard(for: avalon)
        defer { pasteboard.releaseGlobally() }
        fixture.defaults.isDraggingEnabled = false

        let sidebar = try fixture.display(source).sidebar
        let row = try #require(sidebar.outlineView.item(atRow: 0))
        #expect(sidebar.outlineView(sidebar.outlineView, pasteboardWriterForItem: row) == nil)
        #expect(coordinator.drag.pasteboardItem(for: avalon) == nil)
        #expect(coordinator.drag.operation(for: pasteboard, over: other) == [])
        #expect(!coordinator.drag.acceptDrop(from: pasteboard, on: other))

        coordinator.move(avalon, .window(other))

        #expect(store.windowID(containing: avalon) == other)
    }

    @Test("G1: any row can start a drag, including a placeholder, and the drag carries the node's ID")
    func rowsDrag() throws {
        fixture.open("Avalon:chat", in: source)
        let sidebar = try fixture.display(source).sidebar
        let outline = sidebar.outlineView

        let ids = try (0..<outline.numberOfRows).map { row -> ViewID in
            let item = try #require(outline.item(atRow: row) as? SidebarViewController.Item)
            let writer = try #require(sidebar.outlineView(outline, pasteboardWriterForItem: item) as? NSPasteboardItem)
            #expect(writer.string(forType: DragController.pasteboardType) == item.id.rawValue)
            return item.id
        }
        #expect(ids.count == 2)
        #expect(store.node(withID: ids[0])?.isPlaceholder == true)
    }

    @Test("G1, H5: moving a placeholder moves its views, and the placeholder left empty in the source goes away")
    func movePlaceholder() throws {
        fixture.open("Avalon:chat", in: source)
        fixture.open("Brigadoon", in: source)
        fixture.open("Camelot", in: other)
        let placeholder = try #require(store.window(source)?.roots.first { $0.isPlaceholder }).id

        coordinator.move(placeholder, .window(other))

        #expect(try fixture.rows(other) == ["*Avalon", "Avalon:chat", "Camelot"])
        #expect(try fixture.rows(source) == ["Brigadoon"])
    }
}

/// The drag rules, through the drag controller and a container window's
/// drag destination.
@MainActor
@Suite(.cleansUpWindows)
final class DragRuleTests {
    private let fixture = CoordinatorFixture()
    private var store: LayoutStore { fixture.store }
    private var drag: DragController { fixture.coordinator.drag }
    private let source = uniqueWindowID()
    private let other = uniqueWindowID()
    private let point = CGPoint(x: 400, y: 700)

    @Test("G3, G7: a drop a container window accepted moves the view there when the session ends")
    func dropOnWindow() throws {
        let avalon = fixture.open("Avalon", in: source)
        fixture.open("Brigadoon", in: other)
        let pasteboard = try fixture.dragPasteboard(for: avalon)
        defer { pasteboard.releaseGlobally() }
        drag.sessionBegan()

        #expect(drag.operation(for: pasteboard, over: other) == .move)
        #expect(drag.acceptDrop(from: pasteboard, on: other))
        // G7: nothing moves until the session ends.
        #expect(store.windowID(containing: avalon) == source)

        #expect(drag.outcome(dragging: avalon, endedAt: point, canceled: false) == .move(avalon, .window(other)))
        // The recorded drop is cleared.
        #expect(drag.outcome(dragging: avalon, endedAt: point, canceled: false) == .move(avalon, .newWindow(topLeft: point)))
    }

    @Test("G5: the source window accepts its own view, so the drop opens no new window")
    func dropOnSource() throws {
        let avalon = fixture.open("Avalon", in: source)
        let pasteboard = try fixture.dragPasteboard(for: avalon)
        defer { pasteboard.releaseGlobally() }
        drag.sessionBegan()

        #expect(drag.acceptDrop(from: pasteboard, on: source))

        #expect(drag.outcome(dragging: avalon, endedAt: point, canceled: false) == .move(avalon, .window(source)))
    }

    @Test("G4, G8: a drop outside every container window opens a new window there, and a canceled drag changes nothing")
    func dropOutside() throws {
        let avalon = fixture.open("Avalon", in: source)
        drag.sessionBegan()

        #expect(drag.outcome(dragging: avalon, endedAt: point, canceled: false) == .move(avalon, .newWindow(topLeft: point)))
        #expect(drag.outcome(dragging: avalon, endedAt: point, canceled: true) == .none)
    }

    @Test("G8: a drag that ends with Escape counts as canceled, and one that ends with the mouse does not")
    func cancelEvent() throws {
        let escape = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53
        ))
        let mouseUp = try #require(NSEvent.mouseEvent(
            with: .leftMouseUp, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 0
        ))

        #expect(DragController.isCancel(escape))
        #expect(!DragController.isCancel(mouseUp))
        #expect(!DragController.isCancel(nil))
    }

    @Test("A drag whose view closed before it ended changes nothing")
    func viewClosedDuringDrag() throws {
        let avalon = fixture.open("Avalon", in: source)
        fixture.open("Brigadoon", in: source)
        drag.sessionBegan()

        store.removeView(avalon)

        #expect(drag.outcome(dragging: avalon, endedAt: point, canceled: false) == .none)
    }

    @Test("G3, G7: a container window takes a drop through its drag destination, and the view moves after the session ends")
    func windowDestination() async throws {
        let avalon = fixture.open("Avalon", in: source)
        fixture.open("Brigadoon", in: other)
        let window = try #require(try fixture.controller(other).window as? ContainerWindow)
        let pasteboard = try fixture.dragPasteboard(for: avalon)
        defer { pasteboard.releaseGlobally() }
        let info = FakeDraggingInfo(pasteboard: pasteboard)
        drag.sessionBegan()

        #expect(window.draggingEntered(info) == .move)
        #expect(window.performDragOperation(info))
        drag.sessionEnded(dragging: avalon, at: point, event: nil)
        #expect(store.windowID(containing: avalon) == source)

        let deadline = Date.now.addingTimeInterval(2)
        while store.windowID(containing: avalon) == source, Date.now < deadline {
            await Task.yield()
            spinRunLoop(0.01)
        }
        #expect(store.windowID(containing: avalon) == other)
    }

    @Test("G1: a tab's drag carries its view, and dragging off refuses it (G2)")
    func tabDrag() throws {
        fixture.defaults.displayStyle = .tabbed
        let avalon = fixture.open("Avalon", in: source)
        let strip = try fixture.tabbed(source).strip

        let item = try #require(strip.pasteboardItem(for: avalon))
        #expect(item.string(forType: DragController.pasteboardType) == avalon.rawValue)

        fixture.defaults.isDraggingEnabled = false
        #expect(strip.pasteboardItem(for: avalon) == nil)
    }
}

/// The Move to Window commands (G9).
@MainActor
@Suite(.cleansUpWindows)
final class MoveMenuTests {
    private let fixture = CoordinatorFixture()
    private var store: LayoutStore { fixture.store }
    private let source = uniqueWindowID()
    private let other = uniqueWindowID()

    @Test("G9: Move to Window lists the other windows by title, and choosing one moves the selected view")
    func viewMenu() throws {
        let avalon = fixture.open("Avalon", in: source)
        fixture.open("Camelot", in: source)
        store.selectView(avalon)
        fixture.open("Brigadoon", in: other)
        let controller = try fixture.controller(source)
        // Menus hold their delegates weakly, so keep the filler.
        let filler = MoveMenu(action: LayoutCommand.moveViewToWindow) { controller.moveTargets }
        let menu = filler.makeMenu()

        menu.delegate?.menuNeedsUpdate?(menu)

        #expect(menu.items.map(\.title) == ["Atlantis - Brigadoon"])
        controller.moveViewToWindow(menu.items.first)
        #expect(store.windowID(containing: avalon) == other)
    }

    @Test("G9: Move to Window says when there are no other windows")
    func noOtherWindows() throws {
        fixture.open("Avalon", in: source)
        let controller = try fixture.controller(source)
        // Menus hold their delegates weakly, so keep the filler.
        let filler = MoveMenu(action: LayoutCommand.moveViewToWindow) { controller.moveTargets }
        let menu = filler.makeMenu()

        menu.delegate?.menuNeedsUpdate?(menu)

        #expect(menu.items.map(\.title) == ["No Other Windows"])
        #expect(menu.items.first?.isEnabled == false)
    }

    @Test("G9: the sidebar's context menu moves the row it was opened for, including a placeholder")
    func contextMenu() throws {
        fixture.open("Avalon:chat", in: source)
        fixture.open("Brigadoon", in: source)
        fixture.open("Camelot", in: other)
        let sidebar = try fixture.display(source).sidebar
        let menu = NSMenu()

        sidebar.fillContextMenu(menu, forRow: 0)

        #expect(menu.items.map(\.title) == ["Move to New Window", "Move to Window"])
        let submenu = try #require(menu.items.last?.submenu)
        submenu.delegate?.menuNeedsUpdate?(submenu)
        #expect(submenu.items.map(\.title) == ["Atlantis - Camelot"])
        let item = try #require(submenu.items.first)
        #expect(NSApp.sendAction(try #require(item.action), to: item.target, from: item))
        #expect(try fixture.rows(other) == ["*Avalon", "Avalon:chat", "Camelot"])
        #expect(try fixture.rows(source) == ["Brigadoon"])
    }

    @Test("G9: the context menu is empty outside every row")
    func contextMenuOutsideRows() throws {
        fixture.open("Avalon", in: source)
        let menu = NSMenu()

        try fixture.display(source).sidebar.fillContextMenu(menu, forRow: -1)

        #expect(menu.items.isEmpty)
    }
}

/// Stands in for AppKit's dragging info in destination tests. AppKit marks
/// the protocol's members, but not the protocol, as main-actor isolated.
@MainActor
final class FakeDraggingInfo: NSObject, @preconcurrency NSDraggingInfo {
    let draggingPasteboard: NSPasteboard
    var draggingFormation: NSDraggingFormation = .default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1

    init(pasteboard: NSPasteboard) {
        draggingPasteboard = pasteboard
    }

    var draggingDestinationWindow: NSWindow? { nil }
    var draggingSourceOperationMask: NSDragOperation { .move }
    var draggingLocation: NSPoint { .zero }
    var draggedImageLocation: NSPoint { .zero }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 1 }
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }

    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}

    func enumerateDraggingItems(
        options enumOpts: NSDraggingItemEnumerationOptions = [],
        for view: NSView?,
        classes classArray: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
        using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}
}
