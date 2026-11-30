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
    /// Observers in registration order, so delivery order is deterministic.
    private var observers: [(id: Int, handler: @MainActor ([LayoutEvent]) -> Void)] = []
    private var nextObserverID = 0

    public init(placeholderWeight: @escaping PlaceholderWeight = { _ in LayoutStore.defaultPlaceholderWeight }) {
        self.placeholderWeight = placeholderWeight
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

    // MARK: Commands

    /// Opens a real view in `windowID`, creating the window's state if needed.
    /// Missing ancestors get placeholders (H2), and a matching placeholder is
    /// replaced (H3).
    @discardableResult
    public func addView(_ record: ViewRecord, to windowID: WindowID) -> [LayoutEvent] {
        if registry[record.id] != nil || self.windowID(containing: record.id) != nil {
            return publish([.rejected(.duplicateID(record.id))])
        }
        if let existing = registry.first(where: { $0.value.path == record.path }) {
            return publish([.rejected(.duplicatePath(record.path, existing: existing.key))])
        }

        var events: [LayoutEvent] = []
        var window = windows[windowID] ?? {
            events.append(.windowCreated(windowID))
            windowIDs.append(windowID)
            return WindowState(id: windowID)
        }()

        let node = Node(record: record, sequence: takeSequence())
        events += window.insert(node) { path in makePlaceholder(at: path) }
        windows[windowID] = window
        registry[record.id] = Registration(windowID: windowID, path: record.path, order: node.sequence)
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
