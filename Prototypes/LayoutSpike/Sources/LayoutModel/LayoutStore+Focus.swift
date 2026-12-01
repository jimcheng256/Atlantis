import Foundation

/// Selection, focus, activity, titles, and navigation.
extension LayoutStore {
    // MARK: Queries

    /// A window's title (W1): its custom name or the app name, then the
    /// selected view. A nested view also names its world. Returns `nil` for a
    /// window that is not open.
    public func title(for windowID: WindowID) -> String? {
        guard let window = windows[windowID] else { return nil }
        let name = defaults.customName(for: windowID) ?? appName
        guard let selected = window.selectedViewID, let path = registry[selected]?.path else {
            return name
        }
        if path.isTopLevel {
            return "\(name) - \(path.name)"
        }
        return "\(name) - \(path.components[0]) (\(path.name))"
    }

    /// A node's activity count. With `includingDescendants`, the count
    /// includes every descendant, through placeholders (Y3).
    public func activityCount(for id: ViewID, includingDescendants: Bool) -> Int {
        guard let node = node(withID: id) else { return 0 }
        let nodes = includingDescendants ? node.preorder : [node]
        return nodes.reduce(0) { $0 + (activityCounts[$1.id] ?? 0) }
    }

    /// Whether a node, or with `includingDescendants` any descendant, has
    /// activity (Y3).
    public func hasActivity(_ id: ViewID, includingDescendants: Bool) -> Bool {
        activityCount(for: id, includingDescendants: includingDescendants) > 0
    }

    /// The number of views with activity, which Atlantis shows as its Dock
    /// badge (Y2).
    public var activeViewCount: Int {
        activeViewIDs.count
    }

    // MARK: Focus

    /// Reports which window is key. Pass `nil` when a window that is not a
    /// container window becomes key (V4). An ID that is not open counts as
    /// `nil`.
    @discardableResult
    public func setKeyWindow(_ windowID: WindowID?) -> [LayoutEvent] {
        keyWindowID = windowID.flatMap { windows[$0] == nil ? nil : $0 }
        return finish([])
    }

    /// Reports whether the app is active (V4, Y1).
    @discardableResult
    public func setAppActive(_ isActive: Bool) -> [LayoutEvent] {
        isAppActive = isActive
        return finish([])
    }

    // MARK: Selection

    /// Selects a real view in its window and asks for that window to become
    /// key if it is not (V2). Focus follows when the window is key (V3).
    @discardableResult
    public func selectView(_ id: ViewID) -> [LayoutEvent] {
        guard let windowID = registry[id]?.windowID else {
            let error: LayoutError = node(withID: id) == nil ? .unknownView(id) : .notSelectable(id)
            return publish([.rejected(error)])
        }
        var events = changeSelection(in: windowID, to: id)
        if keyWindowID != windowID {
            events.append(.keyWindowRequested(windowID))
        }
        return finish(events)
    }

    /// Selects the next real view in a window, wrapping at the end (V6). The
    /// display may pass its visible order, such as rows without the children
    /// of collapsed parents. The window is not asked to become key.
    @discardableResult
    public func selectNextView(in windowID: WindowID, displayOrder: [ViewID]? = nil) -> [LayoutEvent] {
        step(in: windowID, displayOrder: displayOrder, by: 1)
    }

    /// Selects the previous real view in a window, wrapping at the start (V6).
    @discardableResult
    public func selectPreviousView(in windowID: WindowID, displayOrder: [ViewID]? = nil) -> [LayoutEvent] {
        step(in: windowID, displayOrder: displayOrder, by: -1)
    }

    /// Selects the view whose activity began earliest (V7). Does nothing when
    /// no view has activity.
    @discardableResult
    public func selectNextActiveView() -> [LayoutEvent] {
        guard let first = activeViewIDs.first else { return [] }
        return selectView(first)
    }

    // MARK: Activity

    /// Records output on a real view (Y1). Output on the focused view does
    /// not count, and clears any activity the view has, as in Lemuria.
    @discardableResult
    public func recordActivity(for id: ViewID) -> [LayoutEvent] {
        guard registry[id] != nil else {
            return publish([.rejected(.unknownView(id))])
        }
        if id == focusedViewID {
            return finish(clearActivity(for: id))
        }
        let count = (activityCounts[id] ?? 0) + 1
        activityCounts[id] = count
        var events: [LayoutEvent] = [.activityCountChanged(id, count)]
        if count == 1 {
            activeViewIDs.append(id)
            events.append(.activityStarted(id))
        }
        return finish(events)
    }

    // MARK: View list

    /// Hides or shows a window's sidebar or tab bar (D1, D3). Reports the
    /// change only when the state changes.
    @discardableResult
    public func setViewListCollapsed(_ collapsed: Bool, in windowID: WindowID) -> [LayoutEvent] {
        guard var window = windows[windowID] else {
            return publish([.rejected(.unknownWindow(windowID))])
        }
        guard window.isViewListCollapsed != collapsed else { return [] }
        window.isViewListCollapsed = collapsed
        windows[windowID] = window
        defaults.setViewListCollapsed(collapsed, for: windowID)
        return finish([.viewListCollapsedChanged(windowID, collapsed)])
    }

    // MARK: Display style

    /// Changes the display style for every window (D4) and stores it in
    /// `lemuria.display.style`. Reports the change only when it changes.
    @discardableResult
    public func setDisplayStyle(_ style: DisplayStyle) -> [LayoutEvent] {
        guard defaults.displayStyle != style else { return [] }
        defaults.displayStyle = style
        return finish([.displayStyleChanged(style)])
    }

    // MARK: Window names

    /// Sets a window's custom name, or clears it when `name` is `nil` or
    /// blank (W1).
    @discardableResult
    public func renameWindow(_ windowID: WindowID, to name: String?) -> [LayoutEvent] {
        guard windows[windowID] != nil else {
            return publish([.rejected(.unknownWindow(windowID))])
        }
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.setCustomName(trimmed?.isEmpty == false ? trimmed : nil, for: windowID)
        return finish([])
    }

    // MARK: Helpers

    private func changeSelection(in windowID: WindowID, to id: ViewID) -> [LayoutEvent] {
        guard var window = windows[windowID], window.selectedViewID != id else { return [] }
        window.selectedViewID = id
        windows[windowID] = window
        return [.selectionChanged(windowID, id)]
    }

    /// The view that Next or Previous View would select in a window, without
    /// selecting it (V6), as Lemuria's display answers `nextView` and
    /// `previousView`. Returns `nil` for an unknown window or one with no
    /// real views.
    public func adjacentView(in windowID: WindowID, displayOrder: [ViewID]? = nil, forward: Bool) -> ViewID? {
        guard let window = windows[windowID] else { return nil }
        let realViews = Set(window.viewsInDisplayOrder.map(\.id))
        let order = (displayOrder ?? window.viewsInDisplayOrder.map(\.id)).filter(realViews.contains)
        guard !order.isEmpty else { return nil }
        let offset = forward ? 1 : -1
        if let selected = window.selectedViewID, let index = order.firstIndex(of: selected) {
            return order[(index + offset + order.count) % order.count]
        }
        return forward ? order[0] : order[order.count - 1]
    }

    private func step(in windowID: WindowID, displayOrder: [ViewID]?, by offset: Int) -> [LayoutEvent] {
        guard windows[windowID] != nil else {
            return publish([.rejected(.unknownWindow(windowID))])
        }
        guard let next = adjacentView(in: windowID, displayOrder: displayOrder, forward: offset > 0) else { return [] }
        return finish(changeSelection(in: windowID, to: next))
    }
}
