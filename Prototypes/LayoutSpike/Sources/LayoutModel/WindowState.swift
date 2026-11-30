/// One container window's view tree (H2).
///
/// Each window holds its own forest. A view's ancestors may be real views or
/// placeholders, and the same path can appear as a placeholder in one window
/// while the real view is open in another.
public struct WindowState: Hashable, Sendable, Identifiable {
    public let id: WindowID
    /// Top-level nodes in display order.
    public internal(set) var roots: [Node] = []
    /// Whether the sidebar or tab bar is hidden. A window created for a
    /// scattered view starts collapsed (A3).
    public internal(set) var isViewListCollapsed = false
    /// The selected real view, shown in the content area.
    public internal(set) var selectedViewID: ViewID?

    public init(id: WindowID) {
        self.id = id
    }

    // MARK: Queries

    /// Finds the node at exactly `path`. The comparison is case-sensitive, as
    /// Lemuria's lookup within a window is (H7).
    public func node(at path: ViewPath) -> Node? {
        var level = roots
        var found: Node?
        for step in path.lineage {
            guard let node = level.first(where: { $0.path == step }) else { return nil }
            found = node
            level = node.children
        }
        return found
    }

    public func node(withID id: ViewID) -> Node? {
        allNodes.first { $0.id == id }
    }

    /// Every node, parents before children, in display order.
    public var allNodes: [Node] {
        roots.flatMap(\.preorder)
    }

    /// Real views in display order, without placeholders.
    public var viewsInDisplayOrder: [Node] {
        allNodes.filter { !$0.isPlaceholder }
    }

    /// The number of nodes, including nested nodes and placeholders, as the
    /// automatic policy counts them (A4).
    public var nodeCount: Int {
        allNodes.count
    }

    public var isEmpty: Bool {
        roots.isEmpty
    }

    // MARK: Insertion

    /// Inserts `incoming` and any children it carries. Missing ancestors get
    /// placeholders (H2). A real view takes a matching placeholder's place and
    /// adopts its children (H3). Other matches merge their children.
    ///
    /// The caller must ensure that no real view in `incoming` duplicates a real
    /// view's path in this window.
    mutating func insert(_ incoming: Node, makePlaceholder: (ViewPath) -> Node) -> [LayoutEvent] {
        var events: [LayoutEvent] = []
        Self.insert(
            incoming,
            into: &roots,
            lineage: incoming.path.lineage[...],
            window: id,
            makePlaceholder: makePlaceholder,
            events: &events
        )
        return events
    }

    private static func insert(
        _ incoming: Node,
        into level: inout [Node],
        lineage: ArraySlice<ViewPath>,
        window: WindowID,
        makePlaceholder: (ViewPath) -> Node,
        events: inout [LayoutEvent]
    ) {
        guard let step = lineage.first else { return }
        let existingIndex = level.firstIndex { $0.path == step }

        if lineage.count == 1 {
            if let existingIndex {
                level[existingIndex] = merge(existing: level[existingIndex], incoming: incoming, window: window, events: &events)
            } else {
                level.append(incoming)
                events.append(.nodeInserted(window, incoming.id, incoming.path, incoming.kind))
            }
            level.sort(by: Node.precedes)
            return
        }

        let index: Int
        if let existingIndex {
            index = existingIndex
        } else {
            let placeholder = makePlaceholder(step)
            level.append(placeholder)
            events.append(.nodeInserted(window, placeholder.id, step, .placeholder))
            level.sort(by: Node.precedes)
            guard let sortedIndex = level.firstIndex(where: { $0.id == placeholder.id }) else { return }
            index = sortedIndex
        }
        insert(
            incoming,
            into: &level[index].children,
            lineage: lineage.dropFirst(),
            window: window,
            makePlaceholder: makePlaceholder,
            events: &events
        )
    }

    private static func merge(existing: Node, incoming: Node, window: WindowID, events: inout [LayoutEvent]) -> Node {
        switch (existing.kind, incoming.kind) {
        case (.placeholder, .view):
            events.append(.placeholderReplaced(window, placeholder: existing.id, view: incoming.id, incoming.path))
            var result = incoming
            result.children = mergeChildren(existing.children, adding: incoming.children, window: window, events: &events)
            return result
        case (.view, .placeholder), (.placeholder, .placeholder):
            var result = existing
            result.children = mergeChildren(existing.children, adding: incoming.children, window: window, events: &events)
            return result
        case (.view, .view):
            assertionFailure("Duplicate real path \(incoming.path). The store rejects duplicates before inserting.")
            return existing
        }
    }

    private static func mergeChildren(
        _ base: [Node],
        adding additions: [Node],
        window: WindowID,
        events: inout [LayoutEvent]
    ) -> [Node] {
        var result = base
        for addition in additions {
            if let index = result.firstIndex(where: { $0.path == addition.path }) {
                result[index] = merge(existing: result[index], incoming: addition, window: window, events: &events)
            } else {
                result.append(addition)
                events.append(.nodeInserted(window, addition.id, addition.path, addition.kind))
            }
        }
        result.sort(by: Node.precedes)
        return result
    }

    // MARK: Removal

    /// Removes the node with `id` and its subtree, and returns the removed
    /// node.
    mutating func removeSubtree(withID id: ViewID) -> Node? {
        Self.remove(id, from: &roots)
    }

    private static func remove(_ id: ViewID, from level: inout [Node]) -> Node? {
        if let index = level.firstIndex(where: { $0.id == id }) {
            return level.remove(at: index)
        }
        for index in level.indices {
            if let removed = remove(id, from: &level[index].children) {
                return removed
            }
        }
        return nil
    }

    /// Removes placeholders that have no children, repeating up the tree
    /// (H5). Returns the removed placeholders, deepest first.
    mutating func collapseEmptyPlaceholders() -> [Node] {
        var removed: [Node] = []
        roots = Self.collapse(roots, removed: &removed)
        return removed
    }

    private static func collapse(_ level: [Node], removed: inout [Node]) -> [Node] {
        level.compactMap { original in
            var node = original
            node.children = collapse(node.children, removed: &removed)
            if node.isPlaceholder && node.children.isEmpty {
                removed.append(node)
                return nil
            }
            return node
        }
    }

    // MARK: Updates and sorting

    /// Changes the node with `id`, then sorts its siblings again. Returns
    /// whether their order changed, or `nil` if there is no such node.
    mutating func update(_ id: ViewID, _ change: (inout Node) -> Void) -> Bool? {
        guard let path = node(withID: id)?.path else { return nil }
        return Self.modifyLevel(containing: path, in: &roots) { level in
            guard let index = level.firstIndex(where: { $0.id == id }) else { return false }
            let before = level.map(\.id)
            change(&level[index])
            level.sort(by: Node.precedes)
            return level.map(\.id) != before
        }
    }

    /// Reads every placeholder's weight again and sorts every level. Returns
    /// the parents whose children changed order, with `nil` for the top level.
    mutating func refreshPlaceholderWeights(_ weight: (ViewPath) -> Int) -> [ViewPath?] {
        var reordered: [ViewPath?] = []
        roots = Self.refresh(roots, parent: nil, weight: weight, reordered: &reordered)
        return reordered
    }

    private static func refresh(
        _ level: [Node],
        parent: ViewPath?,
        weight: (ViewPath) -> Int,
        reordered: inout [ViewPath?]
    ) -> [Node] {
        var nodes = level.map { original in
            var node = original
            if node.isPlaceholder {
                node.weight = weight(node.path)
            }
            node.children = refresh(node.children, parent: node.path, weight: weight, reordered: &reordered)
            return node
        }
        let before = nodes.map(\.id)
        nodes.sort(by: Node.precedes)
        if nodes.map(\.id) != before {
            reordered.append(parent)
        }
        return nodes
    }

    private static func modifyLevel<Result>(
        containing path: ViewPath,
        in level: inout [Node],
        depth: Int = 0,
        body: (inout [Node]) -> Result
    ) -> Result? {
        if path.components.count == depth + 1 {
            return body(&level)
        }
        let step = path.lineage[depth]
        guard let index = level.firstIndex(where: { $0.path == step }) else { return nil }
        return modifyLevel(containing: path, in: &level[index].children, depth: depth + 1, body: body)
    }
}
