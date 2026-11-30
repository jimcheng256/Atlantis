import AppKit
import LayoutModel

/// What a display needs from its host, beyond the window's tree.
@MainActor
public struct DisplayContext {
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

    public init(
        activityCount: @escaping @MainActor (ViewID, Bool) -> Int = { _, _ in 0 },
        usesSmallIcons: @escaping @MainActor () -> Bool = { false },
        showsTrafficIcon: @escaping @MainActor () -> Bool = { false },
        select: @escaping @MainActor (ViewID) -> Void = { _ in },
        requestClose: @escaping @MainActor (ViewID) -> Void = { _ in },
        forwardKey: @escaping @MainActor (NSEvent) -> Void = { _ in }
    ) {
        self.activityCount = activityCount
        self.usesSmallIcons = usesSmallIcons
        self.showsTrafficIcon = showsTrafficIcon
        self.select = select
        self.requestClose = requestClose
        self.forwardKey = forwardKey
    }
}

/// A display style's view controller (D1 through D3).
@MainActor
public protocol DisplayController: NSViewController {
    var style: DisplayStyle { get }
    var contentHost: ContentHost { get }
    /// Real views in the order Next and Previous View follow (V6).
    var displayOrder: [ViewID] { get }
    var isViewListCollapsed: Bool { get }
    /// Restores and starts saving the display's own layout. Called once the
    /// window has its final frame.
    func beginAutosaving()
    /// Stops saving the display's layout, as when another display replaces
    /// it, so a deferred save cannot overwrite the new display's state.
    func endAutosaving()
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
