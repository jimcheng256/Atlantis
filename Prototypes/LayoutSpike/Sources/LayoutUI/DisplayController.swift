import AppKit
import LayoutModel

/// What a display needs from its host, beyond the window's tree.
@MainActor
public struct DisplayContext {
    /// Where the display saves its layout state (D1).
    public var defaults: LayoutDefaults
    /// A node's activity count, with or without its descendants (Y3).
    public var activityCount: @MainActor (ViewID, _ includingDescendants: Bool) -> Int
    /// Whether every row is small (`lemuria.display.smallicons`).
    public var usesSmallIcons: @MainActor () -> Bool
    /// Whether the outline style shows view icons (`lemuria.display.trafficIcon`).
    public var showsTrafficIcon: @MainActor () -> Bool
    /// The user selected a real view.
    public var select: @MainActor (ViewID) -> Void
    /// The user asked to close a view or placeholder, as with a tab's close
    /// button or the outline's hover close button.
    public var requestClose: @MainActor (ViewID) -> Void
    /// A key press the view list did not handle, for the selected view.
    public var forwardKey: @MainActor (NSEvent) -> Void
    /// Starts and ends drags of rows and tabs (G1, G2), or `nil` when the
    /// display cannot drag.
    public var drag: DragController?
    /// The other windows a view can move to (G9).
    public var moveTargets: @MainActor () -> [MoveTarget]
    /// Moves a view or placeholder with its subtree, as a drop does (G9).
    public var move: @MainActor (ViewID, MoveRequest) -> Void

    public init(
        defaults: LayoutDefaults = LayoutDefaults(),
        activityCount: @escaping @MainActor (ViewID, Bool) -> Int = { _, _ in 0 },
        usesSmallIcons: @escaping @MainActor () -> Bool = { false },
        showsTrafficIcon: @escaping @MainActor () -> Bool = { false },
        select: @escaping @MainActor (ViewID) -> Void = { _ in },
        requestClose: @escaping @MainActor (ViewID) -> Void = { _ in },
        forwardKey: @escaping @MainActor (NSEvent) -> Void = { _ in },
        drag: DragController? = nil,
        moveTargets: @escaping @MainActor () -> [MoveTarget] = { [] },
        move: @escaping @MainActor (ViewID, MoveRequest) -> Void = { _, _ in }
    ) {
        self.defaults = defaults
        self.activityCount = activityCount
        self.usesSmallIcons = usesSmallIcons
        self.showsTrafficIcon = showsTrafficIcon
        self.select = select
        self.requestClose = requestClose
        self.forwardKey = forwardKey
        self.drag = drag
        self.moveTargets = moveTargets
        self.move = move
    }
}

/// A display style's view controller (D1 through D3). It persists its layout
/// with the ``LayoutStatePersisting`` pattern.
@MainActor
public protocol DisplayController: NSViewController, LayoutStatePersisting {
    var style: DisplayStyle { get }
    var contentHost: ContentHost { get }
    /// Real views in the order Next and Previous View follow (V6).
    var displayOrder: [ViewID] { get }
    var isViewListCollapsed: Bool { get }
    func reload(from window: WindowState)
    func select(_ id: ViewID?)
    /// Shows the latest activity counts (Y4).
    func refreshActivity()
    /// Hides or shows the view list. With `resizesWindow`, a sidebar style
    /// resizes the window around the sidebar (D1).
    func setViewListCollapsed(_ collapsed: Bool, resizesWindow: Bool)
}

extension DisplayController {
    public func setViewListCollapsed(_ collapsed: Bool) {
        setViewListCollapsed(collapsed, resizesWindow: true)
    }
}

/// Creates the display for a style.
@MainActor
public enum DisplayFactory {
    public static func make(_ style: DisplayStyle, windowID: WindowID, context: DisplayContext) -> any DisplayController {
        switch style {
        case .source, .outline:
            SidebarDisplayController(windowID: windowID, style: style, context: context)
        case .tabbed:
            TabbedDisplayController(context: context)
        }
    }
}
