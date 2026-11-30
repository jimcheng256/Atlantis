/// The state that window assignment depends on, captured from the store so
/// the assignment itself is a pure function.
public struct AssignmentSnapshot: Hashable, Sendable {
    public struct OpenView: Hashable, Sendable {
        public var path: ViewPath
        public var windowID: WindowID

        public init(path: ViewPath, windowID: WindowID) {
            self.path = path
            self.windowID = windowID
        }
    }

    public struct OpenWindow: Hashable, Sendable {
        public var id: WindowID
        /// Every node, including nested nodes and placeholders (A4).
        public var nodeCount: Int

        public init(id: WindowID, nodeCount: Int) {
            self.id = id
            self.nodeCount = nodeCount
        }
    }

    /// Real views in the order they were added.
    public var openViews: [OpenView]
    /// Windows in creation order. Windows without nodes are not open, as
    /// Lemuria closes them (W5).
    public var openWindows: [OpenWindow]

    public init(openViews: [OpenView], openWindows: [OpenWindow]) {
        self.openViews = openViews
        self.openWindows = openWindows.filter { $0.nodeCount > 0 }
    }

    /// The window of the first-added real view whose path matches, ignoring
    /// case, as Lemuria's `viewByPath:` does (H7).
    public func windowOfOpenView(matching path: ViewPath) -> WindowID? {
        let key = path.lookupKey
        return openViews.first { $0.path.lookupKey == key }?.windowID
    }

    /// The open window with the most nodes. Ties go to the earliest created
    /// window (A8).
    public var mostPopulatedWindow: WindowID? {
        var best: OpenWindow?
        for window in openWindows where window.nodeCount > (best?.nodeCount ?? 0) {
            best = window
        }
        return best?.id
    }
}

/// Where a new or reopened view goes, and why (A1 through A4).
public struct WindowAssignment: Hashable, Sendable {
    public enum Reason: Hashable, Sendable {
        /// A1: the view's own remembered mapping.
        case rememberedMapping
        /// A2.
        case contained
        /// A3.
        case scattered
        /// A4: the nearest ancestor that is open as a real view.
        case openAncestor(ViewPath)
        /// A4: the nearest ancestor with a remembered mapping.
        case rememberedAncestor(ViewPath)
        /// A4: no ancestor resolved, so the most-populated window.
        case mostViews
        /// A4: nothing resolved and no window is open.
        case fallback
    }

    public let windowID: WindowID
    public let reason: Reason

    public init(windowID: WindowID, reason: Reason) {
        self.windowID = windowID
        self.reason = reason
    }

    /// A3: a window created for a scattered view starts with its view list
    /// collapsed.
    public var startsWithViewListCollapsed: Bool {
        reason == .scattered
    }

    /// The window a scattered view gets (A3).
    public static func scatteredWindowID(for viewID: ViewID) -> WindowID {
        WindowID(rawValue: "window:\(viewID.rawValue)")
    }

    /// Chooses a window for the view at `path`. This function has no side
    /// effects. The resulting window may not be open yet (A5).
    ///
    /// - Parameters:
    ///   - usesOwnMapping: Whether the view's own remembered mapping applies.
    ///     The remembered-mapping update after a move ignores it (A6).
    ///   - rememberedWindow: Looks up a remembered mapping by exact path.
    public static func resolve(
        path: ViewPath,
        viewID: ViewID,
        policy: GroupingPolicy,
        snapshot: AssignmentSnapshot,
        usesOwnMapping: Bool = true,
        rememberedWindow: (ViewPath) -> WindowID?
    ) -> WindowAssignment {
        if usesOwnMapping, let windowID = rememberedWindow(path) {
            return WindowAssignment(windowID: windowID, reason: .rememberedMapping)
        }

        switch policy {
        case .contained:
            return WindowAssignment(windowID: .main, reason: .contained)
        case .scattered:
            return WindowAssignment(windowID: scatteredWindowID(for: viewID), reason: .scattered)
        case .automatic:
            for ancestor in path.ancestors {
                if let windowID = snapshot.windowOfOpenView(matching: ancestor) {
                    return WindowAssignment(windowID: windowID, reason: .openAncestor(ancestor))
                }
                if let windowID = rememberedWindow(ancestor) {
                    return WindowAssignment(windowID: windowID, reason: .rememberedAncestor(ancestor))
                }
            }
            if let windowID = snapshot.mostPopulatedWindow {
                return WindowAssignment(windowID: windowID, reason: .mostViews)
            }
            return WindowAssignment(windowID: .main, reason: .fallback)
        }
    }
}
