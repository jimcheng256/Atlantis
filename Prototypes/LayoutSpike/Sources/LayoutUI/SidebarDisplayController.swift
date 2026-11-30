import AppKit
import LayoutModel

/// The source and outline styles (D1, D2): a native sidebar beside the
/// content. Both styles save the sidebar's width and row expansion under the
/// same keys, so they carry over when the style changes (D4).
@MainActor
public final class SidebarDisplayController: NSSplitViewController, DisplayController {
    public let style: DisplayStyle
    public let contentHost = ContentHost()
    let sidebar: SidebarViewController
    private let windowID: WindowID
    private let defaults: LayoutDefaults
    private var sidebarItem: NSSplitViewItem?
    /// Saving starts once the saved width is applied, because earlier layout
    /// passes report the default width, and stops at teardown, because
    /// teardown layout passes report widths the user never chose.
    private var isSavingLayout = false

    /// Lemuria's default sidebar width.
    public static let defaultSidebarWidth: CGFloat = 200

    /// - Parameter style: `.source` or `.outline`.
    public init(windowID: WindowID, style: DisplayStyle = .source, context: DisplayContext = DisplayContext()) {
        precondition(style != .tabbed, "The tabbed style uses TabbedDisplayController.")
        self.windowID = windowID
        self.style = style
        defaults = context.defaults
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

    // MARK: Layout state

    /// Applies the saved sidebar width (D1). Called once the window has its
    /// final frame, because a width set against a smaller size can be undone
    /// by later layout. The collapse state is the store's.
    public func restoreLayoutState() {
        _ = view
        view.layoutSubtreeIfNeeded()
        if let width = defaults.sidebarWidth(for: windowID), sidebarItem?.isCollapsed == false {
            splitView.setPosition(width, ofDividerAt: 0)
            view.layoutSubtreeIfNeeded()
        }
        isSavingLayout = true
        sidebar.isSavingExpansion = true
    }

    /// Saves the sidebar width now. Row expansion is saved as it changes.
    public func saveLayoutState() {
        saveSidebarWidth()
    }

    public func finishLayoutState() {
        saveSidebarWidth()
        isSavingLayout = false
        sidebar.isSavingExpansion = false
    }

    /// Saves the width synchronously whenever the divider moves (D1).
    override public func splitViewDidResizeSubviews(_ notification: Notification) {
        super.splitViewDidResizeSubviews(notification)
        saveSidebarWidth()
    }

    private func saveSidebarWidth() {
        guard isSavingLayout, let sidebarItem, !sidebarItem.isCollapsed, sidebarWidth > 0 else { return }
        defaults.setSidebarWidth(sidebarWidth, for: windowID)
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
