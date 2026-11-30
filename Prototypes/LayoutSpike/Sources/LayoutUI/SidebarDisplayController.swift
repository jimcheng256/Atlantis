import AppKit
import LayoutModel

/// The source and outline styles (D1, D2): a native sidebar beside the
/// content. Both styles use the same autosave names, so the sidebar's width,
/// collapse state, and row expansion carry over when the style changes (D4).
@MainActor
public final class SidebarDisplayController: NSSplitViewController, DisplayController {
    public let style: DisplayStyle
    public let contentHost = ContentHost()
    let sidebar: SidebarViewController
    private let windowID: WindowID
    private var sidebarItem: NSSplitViewItem?

    /// Lemuria's default sidebar width.
    public static let defaultSidebarWidth: CGFloat = 200

    /// - Parameter style: `.source` or `.outline`.
    public init(windowID: WindowID, style: DisplayStyle = .source, context: DisplayContext = DisplayContext()) {
        precondition(style != .tabbed, "The tabbed style uses TabbedDisplayController.")
        self.windowID = windowID
        self.style = style
        sidebar = SidebarViewController(windowID: windowID, mode: style == .outline ? .outline : .source, context: context)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SidebarDisplayController is created in code.")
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

    public func endAutosaving() {
        _ = view
        splitView.autosaveName = nil
        sidebar.outlineView.autosaveExpandedItems = false
        sidebar.outlineView.autosaveName = nil
    }

    public var displayOrder: [ViewID] { sidebar.visibleViewIDs }

    public var isViewListCollapsed: Bool {
        // Accessing `view` loads it. `loadViewIfNeeded()` needs macOS 14.
        _ = view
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

    public func refreshActivity() {
        sidebar.refreshRows()
    }

    /// Lemuria shrinks the window by the sidebar's width when the list
    /// collapses and grows it when the list expands (D1). Native collapse
    /// keeps the window's size and gives the space to the content, so this
    /// resizes the window by however much the content's width changed,
    /// leaving the content as it was.
    public func setViewListCollapsed(_ collapsed: Bool, resizesWindow: Bool) {
        _ = view
        guard let sidebarItem, sidebarItem.isCollapsed != collapsed else { return }
        guard resizesWindow, let window = view.window else {
            sidebarItem.isCollapsed = collapsed
            return
        }
        view.layoutSubtreeIfNeeded()
        let contentWidth = contentHost.view.frame.width
        sidebarItem.isCollapsed = collapsed
        view.layoutSubtreeIfNeeded()
        var frame = window.frame
        frame.size.width = max(frame.size.width + contentWidth - contentHost.view.frame.width, window.minSize.width)
        window.setFrame(frame, display: true)
        view.layoutSubtreeIfNeeded()
    }
}
