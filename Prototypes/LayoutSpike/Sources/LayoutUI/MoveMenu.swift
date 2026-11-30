import AppKit
import LayoutModel

/// Fills a Move to Window submenu with the other windows by title each time
/// it opens (G9). Each item's `representedObject` is its window's ID.
///
/// `NSMenu` holds its delegate weakly, so the menu's owner keeps this object.
@MainActor
public final class MoveMenu: NSObject, NSMenuDelegate {
    private let targets: @MainActor () -> [MoveTarget]
    private let action: Selector
    private weak var target: AnyObject?

    /// - Parameters:
    ///   - targets: The windows to list when the menu opens.
    ///   - action: Sent by each window's item.
    ///   - target: The items' target, or `nil` for the responder chain.
    public init(action: Selector, target: AnyObject? = nil, targets: @escaping @MainActor () -> [MoveTarget]) {
        self.action = action
        self.target = target
        self.targets = targets
    }

    /// The View menu's targets: the windows other than the one whose
    /// controller would handle Move to Window.
    public static func forResponderChain() -> MoveMenu {
        MoveMenu(action: LayoutCommand.moveViewToWindow) {
            let handler = NSApp.target(forAction: LayoutCommand.moveViewToWindow, to: nil, from: nil)
            return (handler as? ContainerWindowController)?.moveTargets ?? []
        }
    }

    /// Makes an empty submenu that this object fills.
    public func makeMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Move to Window"))
        menu.delegate = self
        return menu
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let targets = targets()
        guard !targets.isEmpty else {
            let empty = menu.addItem(withTitle: String(localized: "No Other Windows"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            return
        }
        for window in targets {
            let item = menu.addItem(withTitle: window.title, action: action, keyEquivalent: "")
            item.target = target
            item.representedObject = window.windowID.rawValue
        }
    }

    /// The window a Move to Window item names.
    public static func windowID(of sender: Any?) -> WindowID? {
        ((sender as? NSMenuItem)?.representedObject as? String).map(WindowID.init(rawValue:))
    }
}
