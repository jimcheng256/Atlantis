import AppKit
import LayoutModel

/// Supplies the toolbar for each container window (W3).
///
/// The host app implements this, as Atlantis's main controller does for
/// Lemuria today. Use the window ID as the toolbar identifier so each window's
/// customized configuration is saved under its own name.
///
/// A toolbar holds its delegate weakly, and container windows do not retain
/// the provider, so the host must keep the provider alive.
@MainActor
public protocol ToolbarProviding: AnyObject {
    /// The window's toolbar, or `nil` for none.
    func makeToolbar(for windowID: WindowID) -> NSToolbar?
}
