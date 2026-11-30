import AppKit
import LayoutModel

/// A display style's view controller (D1 through D3).
@MainActor
public protocol DisplayController: NSViewController {
    var contentHost: ContentHost { get }
    /// Real views in the order Next and Previous View follow (V6).
    var displayOrder: [ViewID] { get }
    var isViewListCollapsed: Bool { get }
    /// Restores and starts saving the display's own layout. Called once the
    /// window has its final frame.
    func beginAutosaving()
    func reload(from window: WindowState)
    func select(_ id: ViewID?)
    /// Hides or shows the view list, resizing the window around it.
    func setViewListCollapsed(_ collapsed: Bool)
}

/// The source style (D1): a native sidebar beside the content.
@MainActor
public final class SourceDisplayController: NSSplitViewController, DisplayController {
    public let contentHost = ContentHost()
    let sidebar: SidebarViewController
    private let windowID: WindowID
    private var sidebarItem: NSSplitViewItem?

    /// Lemuria's default sidebar width.
    public static let defaultSidebarWidth: CGFloat = 200

    public init(windowID: WindowID) {
        self.windowID = windowID
        sidebar = SidebarViewController(windowID: windowID)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SourceDisplayController is created in code.")
    }

    override public func viewDidLoad() {
        super.viewDidLoad()
        sidebar.view.frame.size.width = Self.defaultSidebarWidth
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        // Wider than Lemuria's 25-point floor, which only applies when the
        // list expands from a narrow width.
        sidebarItem.minimumThickness = 120
        sidebarItem.canCollapse = true
        addSplitViewItem(sidebarItem)
        self.sidebarItem = sidebarItem

        let contentItem = NSSplitViewItem(viewController: contentHost)
        contentItem.minimumThickness = 300
        addSplitViewItem(contentItem)
    }

    /// Turns on the split view's autosave, which restores the saved sidebar
    /// width and collapse state at once (D1). The split view restores
    /// against its size at that moment, and later layout can undo the
    /// restore, so the window must already have its final frame.
    public func beginAutosaving() {
        _ = view
        guard splitView.autosaveName?.isEmpty ?? true else { return }
        splitView.autosaveName = AutosaveNames.sidebar(windowID)
    }

    public var displayOrder: [ViewID] { sidebar.visibleViewIDs }

    public var isViewListCollapsed: Bool {
        _ = view  // Loads the view. loadViewIfNeeded() needs macOS 14.
        return sidebarItem?.isCollapsed ?? false
    }

    /// The sidebar's width in the split view. Its view controller's view is
    /// inset within it, so this is wider than that view.
    public var sidebarWidth: CGFloat {
        splitView.arrangedSubviews.first?.frame.width ?? 0
    }

    public func reload(from window: WindowState) {
        sidebar.reload(from: window)
    }

    public func select(_ id: ViewID?) {
        sidebar.select(id)
    }

    /// Lemuria shrinks the window by the sidebar's width when the list
    /// collapses and grows it when the list expands (D1). Native collapse
    /// keeps the window's size and gives the space to the content, so this
    /// resizes the window by however much the content's width changed,
    /// leaving the content as it was.
    public func setViewListCollapsed(_ collapsed: Bool) {
        _ = view  // Loads the view. loadViewIfNeeded() needs macOS 14.
        guard let sidebarItem, sidebarItem.isCollapsed != collapsed else { return }
        guard let window = view.window else {
            sidebarItem.isCollapsed = collapsed
            return
        }
        view.layoutSubtreeIfNeeded()
        let contentWidth = contentHost.view.frame.width
        sidebarItem.isCollapsed = collapsed
        view.layoutSubtreeIfNeeded()
        resize(window, by: contentWidth - contentHost.view.frame.width)
    }

    private func resize(_ window: NSWindow, by delta: CGFloat) {
        var frame = window.frame
        frame.size.width = max(frame.size.width + delta, window.minSize.width)
        window.setFrame(frame, display: true)
        view.layoutSubtreeIfNeeded()
    }
}
