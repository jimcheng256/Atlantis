import AppKit
import LayoutModel

/// The prototype's pattern for layout state that should survive a window
/// closing or a relaunch, such as frames, sidebar widths, and expanded rows.
///
/// AppKit's autosave (`setFrameAutosaveName(_:)`, `NSSplitView.autosaveName`,
/// and `NSOutlineView.autosaveExpandedItems`) defers some saves to a later
/// run-loop pass, even after a window closes. A deferred save can land after
/// teardown, overwrite newer state, or write to defaults a test has already
/// cleaned. So the prototype does not use AppKit's autosave for layout
/// state. Instead, a view controller that owns such state:
///
/// - Restores it in ``restoreLayoutState()``, once its window has its final
///   frame, because layout restored against a smaller size can be undone by
///   later layout.
/// - Saves it synchronously to ``LayoutDefaults`` as soon as it changes,
///   through ``saveLayoutState()``.
/// - Calls ``finishLayoutState()`` before its window closes or it is
///   replaced. That saves one last time and then stops saving, because
///   teardown itself resizes views, and a save during teardown would record
///   the teardown layout instead of the user's.
@MainActor
public protocol LayoutStatePersisting: AnyObject {
    /// Restores saved layout. Called once, after the window has its final
    /// frame.
    func restoreLayoutState()
    /// Saves layout now, unless saving has finished.
    func saveLayoutState()
    /// Saves layout one last time, then stops saving. Called before the
    /// window closes or the controller is replaced.
    func finishLayoutState()
}

/// Saves and restores a window's frame by name, synchronously (W2).
@MainActor
public struct WindowFramePersistence {
    public let name: String
    public let defaults: LayoutDefaults

    public init(name: String, defaults: LayoutDefaults) {
        self.name = name
        self.defaults = defaults
    }

    /// Applies the saved frame. Returns whether there was one.
    @discardableResult
    public func restore(_ window: NSWindow) -> Bool {
        guard let descriptor = defaults.windowFrame(named: name) else { return false }
        window.setFrame(from: descriptor)
        return true
    }

    public func save(_ window: NSWindow) {
        defaults.setWindowFrame(window.frameDescriptor, named: name)
    }
}
