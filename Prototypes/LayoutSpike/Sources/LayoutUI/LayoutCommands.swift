import AppKit

/// Layout commands sent through the responder chain by menus and toolbar items.
///
/// Senders use a `nil` target, so AppKit finds the first responder that
/// implements a command and disables the item when nothing does. Window and
/// display controllers adopt the methods they support in later stages.
@MainActor
@objc public protocol LayoutCommandHandling {
    @objc optional func toggleViewList(_ sender: Any?)
    @objc optional func selectPreviousView(_ sender: Any?)
    @objc optional func selectNextView(_ sender: Any?)
    @objc optional func closeView(_ sender: Any?)
    @objc optional func renameWindow(_ sender: Any?)
    /// V7. Atlantis calls this Unseen Activity in its Window menu.
    @objc optional func selectNextActiveView(_ sender: Any?)
    /// G9: moves the selected view, with its subtree, to a new window.
    @objc optional func moveViewToNewWindow(_ sender: Any?)
    /// G9: moves the selected view to the window that the sender, a menu
    /// item, names in its `representedObject`.
    @objc optional func moveViewToWindow(_ sender: Any?)
}

/// The selectors for ``LayoutCommandHandling``, for building menus and toolbars.
@MainActor
public enum LayoutCommand {
    public static let toggleViewList = #selector(LayoutCommandHandling.toggleViewList(_:))
    public static let selectPreviousView = #selector(LayoutCommandHandling.selectPreviousView(_:))
    public static let selectNextView = #selector(LayoutCommandHandling.selectNextView(_:))
    public static let closeView = #selector(LayoutCommandHandling.closeView(_:))
    public static let renameWindow = #selector(LayoutCommandHandling.renameWindow(_:))
    public static let selectNextActiveView = #selector(LayoutCommandHandling.selectNextActiveView(_:))
    public static let moveViewToNewWindow = #selector(LayoutCommandHandling.moveViewToNewWindow(_:))
    public static let moveViewToWindow = #selector(LayoutCommandHandling.moveViewToWindow(_:))
}
