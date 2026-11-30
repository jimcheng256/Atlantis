/// Close requests and window closing (V1, W6).
extension LayoutStore {
    /// Whether a node or any real view below it is live, as Lemuria's
    /// `isLive` is for views and placeholders.
    public func isLive(_ id: ViewID) -> Bool {
        node(withID: id).map(isLive) ?? false
    }

    /// Asks to close a view or placeholder and its subtree (V1). The view
    /// closes at once if it is not live or `lemuria.askViewClose` is set.
    /// Otherwise the result is a confirmation request, and the store does not
    /// change until `removeView(_:)` confirms it.
    @discardableResult
    public func requestCloseView(_ id: ViewID) -> [LayoutEvent] {
        guard let node = node(withID: id) else {
            return publish([.rejected(.unknownView(id))])
        }
        if defaults.skipsViewCloseConfirmation || !isLive(node) {
            return removeView(id)
        }
        return publish([.confirmationNeeded(.closeView(id))])
    }

    /// Asks to close a window (W6). The window closes at once unless a
    /// top-level node is live. Otherwise the result is a confirmation request,
    /// and `closeWindow(_:)` confirms it.
    @discardableResult
    public func requestCloseWindow(_ windowID: WindowID) -> [LayoutEvent] {
        guard let window = windows[windowID] else {
            return publish([.rejected(.unknownWindow(windowID))])
        }
        if window.roots.contains(where: isLive) {
            return publish([.confirmationNeeded(.closeWindow(windowID))])
        }
        return closeWindow(windowID)
    }

    /// Closes a window and every view in it, without asking (W6).
    @discardableResult
    public func closeWindow(_ windowID: WindowID) -> [LayoutEvent] {
        guard let window = windows[windowID] else {
            return publish([.rejected(.unknownWindow(windowID))])
        }
        var events: [LayoutEvent] = []
        for root in window.roots {
            events += closeSubtree(root.id, updatesSelection: false) ?? []
        }
        // The settle pass closes the now empty window (W5).
        return finish(events)
    }

    private func isLive(_ node: Node) -> Bool {
        node.preorder.contains { !$0.isPlaceholder && $0.isLiveSelf }
    }
}
