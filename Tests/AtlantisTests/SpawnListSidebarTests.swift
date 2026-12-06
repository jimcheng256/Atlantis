import AppKit
import XCTest
@testable import Atlantis

/// Covers the sidebar (spawn list) in the source and outline display styles.
/// Saved sidebar widths used to restore as unusable slivers, and a collapsed
/// sidebar had no visible way back.
final class SpawnListSidebarTests: XCTestCase {
    private let minimumWidth = RDNestedViewListMinimumWidth
    private let sidebarClasses: [RDNestedOutlineView.Type] = [RDNestedSourceView.self, RDNestedOutlineView.self]

    // MARK: - Restoring saved state

    @MainActor
    func testSavedSliverRestoresAtUsableWidth() throws {
        for sidebarClass in sidebarClasses {
            try withSidebar(sidebarClass, width: "7.000000", splitState: "2 10 1011") { _, sidebar in
                XCTAssertFalse(sidebar.isCollapsed(), "\(sidebarClass)")
                XCTAssertGreaterThanOrEqual(sidebar.frame.width, minimumWidth, "\(sidebarClass)")
                assertContentsFill(sidebar, "\(sidebarClass)")
            }
        }
    }

    @MainActor
    func testCollapsedSliverExpandsToUsableWidth() throws {
        for sidebarClass in sidebarClasses {
            try withSidebar(sidebarClass, width: "7.000000", splitState: "2 -10 1011") { view, sidebar in
                XCTAssertTrue(view.isViewListCollapsed(), "\(sidebarClass)")

                view.expandViewList()

                XCTAssertFalse(view.isViewListCollapsed(), "\(sidebarClass)")
                XCTAssertGreaterThanOrEqual(sidebar.frame.width, minimumWidth, "\(sidebarClass)")
                assertContentsFill(sidebar, "\(sidebarClass)")
            }
        }
    }

    // MARK: - Persisting state

    @MainActor
    func testCollapsingKeepsUsableSavedWidth() throws {
        for sidebarClass in sidebarClasses {
            let name = uniqueWindowName()
            defer { removeSavedState(name) }

            try withSidebar(sidebarClass, name: name) { view, sidebar in
                XCTAssertEqual(sidebar.frame.width, RDNestedViewListDefaultWidth, accuracy: 1, "\(sidebarClass)")
                view.collapseViewList()
                XCTAssertTrue(view.isViewListCollapsed(), "\(sidebarClass)")
            }

            let saved = UserDefaults.standard.string(forKey: widthKey(name))
            if let saved {
                XCTAssertGreaterThanOrEqual(CGFloat(Double(saved) ?? 0), minimumWidth, "\(sidebarClass) saved \(saved)")
            }

            try withSidebar(sidebarClass, name: name) { view, sidebar in
                XCTAssertTrue(view.isViewListCollapsed(), "\(sidebarClass)")
                view.expandViewList()
                // Expanding grows the window, so the width drifts proportionally.
                XCTAssertGreaterThanOrEqual(sidebar.frame.width, minimumWidth, "\(sidebarClass)")
                assertContentsFill(sidebar, "\(sidebarClass)")
            }
        }
    }

    // MARK: - Dragging

    @MainActor
    func testDraggingNarrowEitherCollapsesOrStopsAtUsableWidth() throws {
        for sidebarClass in sidebarClasses {
            for shrink: CGFloat in [-60, -150, -199] {
                try withSidebar(sidebarClass) { view, sidebar in
                    sidebar.changeDimension(by: shrink, mayCollapse: true, move: false)
                    view.adjustSubviews()

                    if !sidebar.isCollapsed() {
                        XCTAssertGreaterThanOrEqual(sidebar.frame.width, minimumWidth, "\(sidebarClass) by \(shrink)")
                        assertContentsFill(sidebar, "\(sidebarClass) by \(shrink)")
                    }
                }
            }
        }
    }

    // MARK: - Drawing

    /// Since macOS 14, views no longer clip drawing to their bounds by default. The content
    /// pane's background fill then covered the whole sidebar, which showed as plain gray.
    @MainActor
    func testSidebarDrawsAboveContentPane() throws {
        for sidebarClass in sidebarClasses {
            try withSidebarWindow(sidebarClass) { window, view, sidebar in
                for pane in view.subviews {
                    XCTAssertTrue(pane.clipsToBounds, "\(sidebarClass) \(type(of: pane))")
                }
                window.orderFrontRegardless()
                window.displayIfNeeded()

                let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: rep)
                let scale = CGFloat(rep.pixelsWide) / view.bounds.width
                @MainActor func color(at point: NSPoint) throws -> NSColor {
                    // Bitmap rows run from the top.
                    let y = view.isFlipped ? point.y : view.bounds.height - point.y
                    let pixel = rep.colorAt(x: Int(point.x * scale), y: Int(y * scale))
                    return try XCTUnwrap(pixel?.usingColorSpace(.sRGB), "\(sidebarClass) \(point)")
                }

                let midY = view.bounds.midY
                let background = try color(at: NSPoint(x: sidebar.frame.maxX + 200, y: midY))
                let list = try color(at: NSPoint(x: sidebar.frame.midX, y: midY))
                let bottomBarY: CGFloat = view.isFlipped ? view.bounds.maxY - 12 : 12
                let bottomBar = try color(at: NSPoint(x: sidebar.frame.midX, y: bottomBarY))

                // The list draws a light blue background; the content pane is the split view's gray.
                XCTAssertGreaterThan(list.blueComponent - list.redComponent, 0.02, "\(sidebarClass) list \(list)")
                XCTAssertGreaterThan(abs(list.redComponent - background.redComponent), 0.1, "\(sidebarClass) list \(list) vs \(background)")
                XCTAssertGreaterThan(abs(bottomBar.redComponent - background.redComponent), 0.1, "\(sidebarClass) bar \(bottomBar) vs \(background)")
            }
        }
    }

    // MARK: - Window menu

    @MainActor
    func testWindowMenuHasSpawnListItem() throws {
        let windowMenu = try XCTUnwrap(NSApp.windowsMenu)
        let item = try XCTUnwrap(windowMenu.items.first { $0.action == #selector(RDAtlantisMainController.toggleSpawnList(_:)) })
        XCTAssertTrue(item.target === RDPreferenceMainController())
        XCTAssertEqual(item.keyEquivalent, "s")
        XCTAssertEqual(item.keyEquivalentModifierMask, [.command, .control])
    }

    @MainActor
    func testWindowMenuRestoresCollapsedSidebar() throws {
        let controller = try XCTUnwrap(RDPreferenceMainController())
        let item = NSMenuItem(title: "", action: #selector(RDAtlantisMainController.toggleSpawnList(_:)), keyEquivalent: "")

        for sidebarClass in sidebarClasses {
            try withSidebarWindow(sidebarClass, width: "7.000000", splitState: "2 -10 1011") { window, view, sidebar in
                XCTAssertTrue(controller.validateSpawnListItem(item, for: window), "\(sidebarClass)")
                XCTAssertEqual(item.title, "Show Spawn List", "\(sidebarClass)")

                XCTAssertTrue(controller.toggleSpawnList(in: window), "\(sidebarClass)")
                XCTAssertFalse(view.isViewListCollapsed(), "\(sidebarClass)")
                XCTAssertGreaterThanOrEqual(sidebar.frame.width, minimumWidth, "\(sidebarClass)")
                assertContentsFill(sidebar, "\(sidebarClass)")

                XCTAssertTrue(controller.validateSpawnListItem(item, for: window), "\(sidebarClass)")
                XCTAssertEqual(item.title, "Hide Spawn List", "\(sidebarClass)")

                XCTAssertTrue(controller.toggleSpawnList(in: window), "\(sidebarClass)")
                XCTAssertTrue(view.isViewListCollapsed(), "\(sidebarClass)")
            }
        }
    }

    @MainActor
    func testWindowMenuIgnoresOtherWindows() throws {
        let controller = try XCTUnwrap(RDPreferenceMainController())
        let item = NSMenuItem(title: "", action: #selector(RDAtlantisMainController.toggleSpawnList(_:)), keyEquivalent: "")
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 200, height: 200), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false

        XCTAssertFalse(controller.validateSpawnListItem(item, for: window))
        XCTAssertFalse(controller.toggleSpawnList(in: window))
        XCTAssertFalse(controller.validateSpawnListItem(item, for: nil))
    }

    // MARK: - Helpers

    /// The list and its bottom bar must span the sidebar and stay inside it.
    /// A width check alone passed while the list was laid out off-screen.
    @MainActor
    private func assertContentsFill(_ sidebar: RBSplitSubview, _ message: String, line: UInt = #line) {
        let bounds = sidebar.bounds
        XCTAssertFalse(sidebar.subviews.isEmpty, message, line: line)
        for child in sidebar.subviews {
            let frame = child.frame
            let detail = "\(message): \(type(of: child)) \(frame) in \(bounds)"
            XCTAssertEqual(frame.width, bounds.width, accuracy: 1, detail, line: line)
            XCTAssertGreaterThan(frame.height, 0, detail, line: line)
            XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(frame), detail, line: line)
        }
    }

    @MainActor
    private func withSidebar(
        _ sidebarClass: RDNestedOutlineView.Type,
        name: String? = nil,
        width: String? = nil,
        splitState: String? = nil,
        _ body: (RDNestedOutlineView, RBSplitSubview) throws -> Void
    ) throws {
        try withSidebarWindow(sidebarClass, name: name, width: width, splitState: splitState) { _, view, sidebar in
            try body(view, sidebar)
        }
    }

    @MainActor
    private func withSidebarWindow(
        _ sidebarClass: RDNestedOutlineView.Type,
        name: String? = nil,
        width: String? = nil,
        splitState: String? = nil,
        _ body: (RDNestedViewWindow, RDNestedOutlineView, RBSplitSubview) throws -> Void
    ) throws {
        // Callers that pass a name reopen it and clean up themselves.
        let ownsState = name == nil
        let name = name ?? uniqueWindowName()
        if let width { UserDefaults.standard.set(width, forKey: widthKey(name)) }
        if let splitState { UserDefaults.standard.set(splitState, forKey: splitKey(name)) }
        defer { if ownsState { removeSavedState(name) } }

        let frame = NSRect(x: 0, y: 0, width: 1012, height: 500)
        let style = NSWindow.StyleMask([.titled, .resizable]).rawValue
        let window = try XCTUnwrap(RDNestedViewWindow(uid: name, contentRect: frame, styleMask: Int32(style), backing: .buffered, defer: false))
        window.isReleasedWhenClosed = false
        defer {
            window.close()
            UserDefaults.standard.removeObject(forKey: "NSWindow Frame \(name)")
        }

        let view = try XCTUnwrap(sidebarClass.init(frame: frame, forWindowID: name))
        window.setDisplay(view)
        view.adjustSubviews()
        let sidebar = try XCTUnwrap(view.subviews.first as? RBSplitSubview)
        try body(window, view, sidebar)
    }

    private func uniqueWindowName() -> String { "SidebarTests \(UUID().uuidString)" }
    private func widthKey(_ name: String) -> String { "lemuria.outlineView.width.\(name)" }
    private func splitKey(_ name: String) -> String { "RBSplitView V \(name)" }

    private func removeSavedState(_ name: String) {
        UserDefaults.standard.removeObject(forKey: widthKey(name))
        UserDefaults.standard.removeObject(forKey: splitKey(name))
        // Lemuria saves the frame of any nested window that resizes.
        for key in ["windowSize.width", "windowSize.height", "windowPos.x", "windowPos.y"] {
            UserDefaults.standard.removeObject(forKey: "lemuria.\(key).\(name)")
        }
    }
}
