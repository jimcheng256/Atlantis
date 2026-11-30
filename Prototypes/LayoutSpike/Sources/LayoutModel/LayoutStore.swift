import Foundation

/// Owns every window's view tree and the registry of real views.
///
/// All changes go through commands. Each command returns the events it
/// produced and delivers the same events to observers synchronously, before
/// it returns. A refused command returns a single `.rejected` event and
/// changes nothing.
@MainActor
public final class LayoutStore {
    /// Supplies a placeholder's weight from its path (H6). Atlantis answers
    /// with the spawn's configured weight or the world's main view weight.
    public typealias PlaceholderWeight = @MainActor (ViewPath) -> Int

    /// Lemuria's placeholder weight when no delegate supplies one.
    public nonisolated static let defaultPlaceholderWeight = 1

    /// The prefix of generated placeholder IDs. Hosts must not use it.
    public nonisolated static let placeholderIDPrefix = "LayoutModel.placeholder:"

    public private(set) var windows: [WindowID: WindowState] = [:]
    /// Window IDs in creation order.
    public private(set) var windowIDs: [WindowID] = []

    private struct Registration {
        var windowID: WindowID
        let path: ViewPath
        let order: Int
    }

    /// Real views only. Placeholders live in their window's tree.
    private var registry: [ViewID: Registration] = [:]
    private var nextSequence = 0
    private var nextPlaceholderNumber = 0
    private let placeholderWeight: PlaceholderWeight
    private let makeWindowID: @MainActor () -> WindowID
    /// Observers in registration order, so delivery order is deterministic.
    private var observers: [(id: Int, handler: @MainActor ([LayoutEvent]) -> Void)] = []
    private var nextObserverID = 0

    /// The preferences and remembered mappings that assignment reads and moves
    /// update.
    public let defaults: LayoutDefaults

    /// - Parameters:
    ///   - defaults: Preferences and remembered mappings. The default keeps
    ///     them in memory.
    ///   - placeholderWeight: Supplies placeholder weights (H6).
    ///   - makeWindowID: Names windows created by moves (A7).
    public init(
        defaults: LayoutDefaults = LayoutDefaults(),
        placeholderWeight: @escaping PlaceholderWeight = { _ in LayoutStore.defaultPlaceholderWeight },
        makeWindowID: @escaping @MainActor () -> WindowID = LayoutStore.makeUniqueWindowID
    ) {
        self.defaults = defaults
        self.placeholderWeight = placeholderWeight
        self.makeWindowID = makeWindowID
    }

    /// A new `lemuria_window:` ID (A7).
    public static func makeUniqueWindowID() -> WindowID {
        WindowID(rawValue: "lemuria_window:\(UUID().uuidString)")
    }

    // MARK: Observation

    public struct ObserverToken: Hashable, Sendable {
        fileprivate let id: Int
    }

    /// Registers `handler` to receive each command's events after the store
    /// has changed. Observers are called in the order they were added.
    @discardableResult
    public func addObserver(_ handler: @escaping @MainActor ([LayoutEvent]) -> Void) -> ObserverToken {
        let id = nextObserverID
        nextObserverID += 1
        observers.append((id, handler))
        return ObserverToken(id: id)
    }

    public func removeObserver(_ token: ObserverToken) {
        observers.removeAll { $0.id == token.id }
    }

    // MARK: Queries

    public func window(_ id: WindowID) -> WindowState? {
        windows[id]
    }

    /// The window that holds a real view or a placeholder.
    public func windowID(containing id: ViewID) -> WindowID? {
        if let registration = registry[id] {
            return registration.windowID
        }
        return windowIDs.first { windows[$0]?.node(withID: id) != nil }
    }

    public func node(withID id: ViewID) -> Node? {
        windowID(containing: id).flatMap { windows[$0]?.node(withID: id) }
    }

    public func record(for id: ViewID) -> ViewRecord? {
        node(withID: id)?.record
    }

    /// Finds a real view by path in any window, ignoring case, as Lemuria's
    /// `viewByPath:` does (H7). When paths differ only by case, the view added
    /// first wins.
    public func view(matching path: ViewPath) -> ViewID? {
        let key = path.lookupKey
        return registry
            .filter { $0.value.path.lookupKey == key }
            .min { $0.value.order < $1.value.order }?
            .key
    }

    /// The number of open real views.
    public var viewCount: Int {
        registry.count
    }

    /// The window a new view would open in, under the current preferences.
    /// This query changes nothing and creates no windows.
    public func assignment(for record: ViewRecord) -> WindowAssignment {
        WindowAssignment.resolve(
            path: record.path,
            viewID: record.id,
            policy: defaults.grouping,
            snapshot: assignmentSnapshot()
        ) { defaults.rememberedWindow(for: $0) }
    }

    /// The open views and windows that assignment reads. With `id`, the node
    /// and its subtree are left out, as if they were not open (A6).
    public func assignmentSnapshot(excludingSubtreeOf id: ViewID? = nil) -> AssignmentSnapshot {
        let excluded = Set(id.flatMap { node(withID: $0) }?.preorder.map(\.id) ?? [])
        let openViews = registry
            .filter { !excluded.contains($0.key) }
            .sorted { $0.value.order < $1.value.order }
            .map { AssignmentSnapshot.OpenView(path: $0.value.path, windowID: $0.value.windowID) }
        let openWindows = windowIDs.compactMap { windowID in
            windows[windowID].map { window in
                AssignmentSnapshot.OpenWindow(
                    id: windowID,
                    nodeCount: window.allNodes.count { !excluded.contains($0.id) }
                )
            }
        }
        return AssignmentSnapshot(openViews: openViews, openWindows: openWindows)
    }

    // MARK: Commands

    /// Opens a real view in the window the current preferences choose (A1
    /// through A4), creating that window if needed (A5).
    @discardableResult
    public func addView(_ record: ViewRecord) -> [LayoutEvent] {
        if let error = rejection(forNew: record) {
            return publish([.rejected(error)])
        }
        let assignment = assignment(for: record)
        var events: [LayoutEvent] = [.viewPlaced(record.id, assignment.windowID, assignment.reason)]
        insertNewView(record, into: assignment.windowID, startsCollapsed: assignment.startsWithViewListCollapsed, events: &events)
        return publish(events)
    }

    /// Opens a real view in `windowID`, bypassing assignment, and creates the
    /// window's state if needed. Missing ancestors get placeholders (H2), and
    /// a matching placeholder is replaced (H3).
    @discardableResult
    public func addView(_ record: ViewRecord, to windowID: WindowID) -> [LayoutEvent] {
        if let error = rejection(forNew: record) {
            return publish([.rejected(error)])
        }
        var events: [LayoutEvent] = []
        insertNewView(record, into: windowID, startsCollapsed: false, events: &events)
        return publish(events)
    }

    public enum MoveDestination: Hashable, Sendable {
        case window(WindowID)
        /// A new window with a new `lemuria_window:` ID (A7).
        case newWindow
    }

    /// Moves a view or placeholder, with its subtree, to another window. The
    /// views stay open. Empty placeholders left behind are removed, and
    /// matching nodes in the target merge (H3). Afterward, each moved real
    /// view's remembered mapping is updated (A6).
    ///
    /// Moving to the source window changes nothing and returns no events
    /// (G5). Moving to a window ID that is not open creates that window.
    /// The UI only moves to open windows or to a new window.
    @discardableResult
    public func moveSubtree(_ id: ViewID, to destination: MoveDestination) -> [LayoutEvent] {
        guard let source = windowID(containing: id), var sourceWindow = windows[source],
            let moved = sourceWindow.removeSubtree(withID: id)
        else {
            return publish([.rejected(.unknownView(id))])
        }
        let target: WindowID
        switch destination {
        case .window(let windowID): target = windowID
        case .newWindow: target = makeWindowID()
        }
        guard target != source else { return [] }

        var events: [LayoutEvent] = [
            .subtreeMoved(moved.id, from: source, to: target),
            .nodeRemoved(source, moved.id, moved.path),
        ]
        for placeholder in sourceWindow.collapseEmptyPlaceholders() {
            events.append(.nodeRemoved(source, placeholder.id, placeholder.path))
        }
        windows[source] = sourceWindow

        var targetWindow = takeWindow(target, startsCollapsed: false, events: &events)
        events += targetWindow.insert(moved) { path in makePlaceholder(at: path) }
        windows[target] = targetWindow

        let movedViews = moved.preorder.filter { !$0.isPlaceholder }
        for view in movedViews {
            registry[view.id]?.windowID = target
        }
        for view in movedViews {
            events += updateRememberedWindow(for: view, movedTo: target)
        }
        return publish(events)
    }

    /// Closes a real view or removes a placeholder, with its whole subtree.
    /// Placeholders left empty are removed too (H5).
    @discardableResult
    public func removeView(_ id: ViewID) -> [LayoutEvent] {
        guard let windowID = windowID(containing: id), var window = windows[windowID],
            let removed = window.removeSubtree(withID: id)
        else {
            return publish([.rejected(.unknownView(id))])
        }

        var events: [LayoutEvent] = []
        for node in removed.postorder where !node.isPlaceholder {
            registry[node.id] = nil
            events.append(.viewClosed(node.id, node.path))
        }
        events.append(.nodeRemoved(windowID, removed.id, removed.path))
        for placeholder in window.collapseEmptyPlaceholders() {
            events.append(.nodeRemoved(windowID, placeholder.id, placeholder.path))
        }
        windows[windowID] = window
        return publish(events)
    }

    /// Changes a real view's weight and sorts its siblings again (H6).
    @discardableResult
    public func setWeight(_ weight: Int, for id: ViewID) -> [LayoutEvent] {
        updateView(id) { $0.weight = weight }
    }

    /// Changes whether a real view itself is live.
    @discardableResult
    public func setLive(_ isLive: Bool, for id: ViewID) -> [LayoutEvent] {
        updateView(id) { $0.isLiveSelf = isLive }
    }

    /// Reads every placeholder's weight again and sorts every window, as
    /// Lemuria's `sortAllViews` does after weights change in preferences.
    @discardableResult
    public func refreshPlaceholderWeights() -> [LayoutEvent] {
        var events: [LayoutEvent] = []
        for windowID in windowIDs {
            guard var window = windows[windowID] else { continue }
            let reordered = window.refreshPlaceholderWeights { path in placeholderWeight(path) }
            windows[windowID] = window
            events += reordered.map { .childrenReordered(windowID, parent: $0) }
        }
        return publish(events)
    }

    // MARK: Helpers

    private func rejection(forNew record: ViewRecord) -> LayoutError? {
        if registry[record.id] != nil || windowID(containing: record.id) != nil {
            return .duplicateID(record.id)
        }
        if let existing = registry.first(where: { $0.value.path == record.path }) {
            return .duplicatePath(record.path, existing: existing.key)
        }
        return nil
    }

    private func insertNewView(
        _ record: ViewRecord,
        into windowID: WindowID,
        startsCollapsed: Bool,
        events: inout [LayoutEvent]
    ) {
        var window = takeWindow(windowID, startsCollapsed: startsCollapsed, events: &events)
        let node = Node(record: record, sequence: takeSequence())
        events += window.insert(node) { path in makePlaceholder(at: path) }
        windows[windowID] = window
        registry[record.id] = Registration(windowID: windowID, path: record.path, order: node.sequence)
    }

    /// Returns a window's state, creating it if it does not exist (A5).
    private func takeWindow(_ windowID: WindowID, startsCollapsed: Bool, events: inout [LayoutEvent]) -> WindowState {
        if let window = windows[windowID] {
            return window
        }
        events.append(.windowCreated(windowID))
        windowIDs.append(windowID)
        var window = WindowState(id: windowID)
        window.isViewListCollapsed = startsCollapsed
        return window
    }

    /// A6: forgets the mapping when the policy would choose `target` anyway,
    /// and otherwise remembers `target`. The policy ignores the view's own
    /// mapping and its own subtree, so it answers where the view would open if
    /// it were reopened now.
    private func updateRememberedWindow(for view: Node, movedTo target: WindowID) -> [LayoutEvent] {
        let policyChoice = WindowAssignment.resolve(
            path: view.path,
            viewID: view.id,
            policy: defaults.grouping,
            snapshot: assignmentSnapshot(excludingSubtreeOf: view.id),
            usesOwnMapping: false
        ) { defaults.rememberedWindow(for: $0) }
        let remembered: WindowID? = policyChoice.windowID == target ? nil : target
        guard defaults.rememberedWindow(for: view.path) != remembered else { return [] }
        defaults.setRememberedWindow(remembered, for: view.path)
        return [.rememberedWindowChanged(view.path, remembered)]
    }

    private func updateView(_ id: ViewID, _ change: (inout Node) -> Void) -> [LayoutEvent] {
        guard let windowID = registry[id]?.windowID, var window = windows[windowID],
            let reordered = window.update(id, change)
        else {
            return publish([.rejected(.unknownView(id))])
        }
        windows[windowID] = window
        var events: [LayoutEvent] = [.viewUpdated(windowID, id)]
        if reordered, let path = window.node(withID: id)?.path {
            events.append(.childrenReordered(windowID, parent: path.parent))
        }
        return publish(events)
    }

    private func makePlaceholder(at path: ViewPath) -> Node {
        let id = ViewID(rawValue: "\(Self.placeholderIDPrefix)\(nextPlaceholderNumber)")
        nextPlaceholderNumber += 1
        return Node(placeholderID: id, path: path, weight: placeholderWeight(path), sequence: takeSequence())
    }

    private func takeSequence() -> Int {
        defer { nextSequence += 1 }
        return nextSequence
    }

    private func publish(_ events: [LayoutEvent]) -> [LayoutEvent] {
        guard !events.isEmpty else { return events }
        for observer in observers {
            observer.handler(events)
        }
        return events
    }
}
