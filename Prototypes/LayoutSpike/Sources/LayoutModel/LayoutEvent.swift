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
    /// A command was refused. The store did not change.
    case rejected(LayoutError)
}

public enum LayoutError: Error, Hashable, Sendable {
    /// A real view with this exact path is already open (H4).
    case duplicatePath(ViewPath, existing: ViewID)
    /// A view or placeholder with this ID already exists.
    case duplicateID(ViewID)
    /// No view or placeholder has this ID.
    case unknownView(ViewID)
}
