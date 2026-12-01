/// A change the store made, in the order it made it. The UI layer applies
/// these events, and tests assert on them.
public enum LayoutEvent: Hashable, Sendable {
    /// The store chose a window for a new view (A1 through A4). The window may
    /// be created next.
    case viewPlaced(ViewID, WindowID, WindowAssignment.Reason)
    case windowCreated(WindowID)
    /// A node and any children it carries were inserted. A placeholder created
    /// for a missing ancestor is inserted before the node below it.
    case nodeInserted(WindowID, ViewID, ViewPath, Node.Kind)
    /// A real view took a placeholder's place and adopted its children (H3).
    case placeholderReplaced(WindowID, placeholder: ViewID, view: ViewID, ViewPath)
    /// A node and its subtree left the window.
    case nodeRemoved(WindowID, ViewID, ViewPath)
    /// A real view was closed. Children close before their parents (H5).
    case viewClosed(ViewID, ViewPath)
    /// A node and its subtree moved between windows. The views stay open, so
    /// no `viewClosed` follows. Removal and insertion events follow.
    case subtreeMoved(ViewID, from: WindowID, to: WindowID)
    /// A remembered mapping was stored, or removed when the window is `nil`
    /// (A6).
    case rememberedWindowChanged(ViewPath, WindowID?)
    /// A real view's weight or live state changed.
    case viewUpdated(WindowID, ViewID)
    /// The children of `parent`, or the top level when it is `nil`, changed
    /// order.
    case childrenReordered(WindowID, parent: ViewPath?)
    /// A window closed because it has no nodes left (W5).
    case windowClosed(WindowID)
    /// A window's selected view changed, or it has none.
    case selectionChanged(WindowID, ViewID?)
    /// A window's title changed (W1).
    case titleChanged(WindowID, String)
    /// A window's sidebar or tab bar was hidden or shown (D1, D3).
    case viewListCollapsedChanged(WindowID, Bool)
    /// Every window's display style changed (D4).
    case displayStyleChanged(DisplayStyle)
    /// A view was selected in a window that is not key, so the UI should make
    /// that window key (V2). Focus follows once the UI reports it.
    case keyWindowRequested(WindowID)
    /// A view lost focus (V3).
    case viewUnfocused(ViewID)
    /// A view gained focus (V3).
    case viewFocused(ViewID)
    /// A view's own activity count changed (Y1).
    case activityCountChanged(ViewID, Int)
    /// A view's first counted activity (Y2). It follows the count change.
    case activityStarted(ViewID)
    /// A view's activity was cleared (Y2).
    case activityCleared(ViewID)
    /// A request needs the user's confirmation. The store changed nothing.
    case confirmationNeeded(LayoutConfirmation)
    /// A command was refused. The store did not change.
    case rejected(LayoutError)
}

/// A close that needs the user's confirmation. Confirm it with
/// `removeView(_:)` or `closeWindow(_:)`. To cancel, do nothing.
public enum LayoutConfirmation: Hashable, Sendable {
    /// V1: close a live view and its subtree.
    case closeView(ViewID)
    /// W6: close a window that holds a live top-level view.
    case closeWindow(WindowID)
}

public enum LayoutError: Error, Hashable, Sendable {
    /// A real view with this exact path is already open (H4).
    case duplicatePath(ViewPath, existing: ViewID)
    /// A view or placeholder with this ID already exists.
    case duplicateID(ViewID)
    /// No view or placeholder has this ID.
    case unknownView(ViewID)
    /// No open window has this ID.
    case unknownWindow(WindowID)
    /// Placeholders cannot be selected (H2).
    case notSelectable(ViewID)
}
