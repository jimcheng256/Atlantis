import AppKit
import LayoutModel

/// Stage 9's experiment: the tabbed style with native window tabbing.
///
/// Each real view has its own `NSWindow`, and each of the store's windows is
/// one native tab group. The view's content never changes windows: a move
/// regroups the view's window instead.
///
/// The store stays the source of truth. The coordinator mirrors it into the
/// tab groups, and maps native changes back:
///
/// - Selecting a tab selects the view (V2).
/// - A tab dragged or moved out of its group becomes a new window, and one
///   dragged or merged into another group moves there (G3, G4). The store
///   then moves the whole subtree, so child tabs follow their parent.
/// - Reordering tabs is undone, because order follows weight (D3).
/// - Closing a tab requests the view's close (V1).
///
/// AppKit posts no public notification for tab changes, so the coordinator
/// observes each window's `tabGroup` and each group's `windows` and
/// `selectedWindow` with key-value observing, and reconciles after AppKit
/// finishes the change.
@MainActor
public final class NativeTabbingCoordinator: NSObject, NSWindowDelegate {
    public typealias ContentProvider = @MainActor (ViewID) -> NSViewController?

    public let store: LayoutStore
    /// Each real view's window.
    public private(set) var windows: [ViewID: NSWindow] = [:]
    /// The tabbing identifier every view window shares, so the user can drag
    /// a tab into any group. Merge All Windows takes every window in the app
    /// with this identifier.
    public let tabbingIdentifier: String

    private let content: ContentProvider
    private var observer: LayoutStore.ObserverToken?
    private var windowObservations: [ViewID: NSKeyValueObservation] = [:]
    private var groupObservations: [ObjectIdentifier: [NSKeyValueObservation]] = [:]
    private var accessories: [ViewID: NSTextField] = [:]
    /// The tab group each store window had at the last sync. A native change
    /// keeps a group object when tabs leave or join it, so the group that
    /// survives keeps its store window. Held strongly, so identity is safe.
    private var ownedGroups: [WindowID: NSWindowTabGroup] = [:]
    /// Set while the coordinator changes tab groups itself, so its own
    /// changes are not mapped back to the store.
    private var isSyncing = false
    private var reconcileScheduled = false

    public init(store: LayoutStore, tabbingIdentifier: String = "LayoutSpike.nativeTabbing", content: @escaping ContentProvider) {
        self.store = store
        self.tabbingIdentifier = tabbingIdentifier
        self.content = content
        super.init()
        observer = store.addObserver { [weak self] _ in self?.sync() }
        sync()
    }

    /// The store window that `window`'s view belongs to, if it is a view
    /// window.
    public func windowID(for window: NSWindow) -> WindowID? {
        viewID(for: window).flatMap(store.windowID(containing:))
    }

    public func viewID(for window: NSWindow) -> ViewID? {
        windows.first { $0.value === window }?.key
    }

    /// Closes every view window, for teardown. Observation stops first:
    /// changing tab groups from an observer while AppKit closes a tab
    /// corrupts AppKit's tab state.
    public func closeAll() {
        if let observer {
            store.removeObserver(observer)
        }
        observer = nil
        windowObservations.removeAll()
        groupObservations.removeAll()
        ownedGroups.removeAll()
        isSyncing = true
        for window in windows.values {
            window.close()
        }
        windows.removeAll()
    }

    // MARK: Store to tab groups

    /// Makes the tab groups match the store: one group per store window,
    /// tabs in display order, the store's selection selected, and a count
    /// on each tab.
    public func sync() {
        isSyncing = true
        defer { isSyncing = false }

        var open: Set<ViewID> = []
        ownedGroups.removeAll()
        for windowID in store.windowIDs {
            guard let state = store.window(windowID) else { continue }
            let views = state.viewsInDisplayOrder
            let viewWindows = views.map { window(for: $0) }
            open.formUnion(views.map(\.id))
            guard let anchor = viewWindows.first else { continue }
            if !anchor.isVisible {
                // With automatic tabbing on, a `.preferred` window ordered
                // front joins any group with its tabbing identifier. The
                // first window of a store window must open on its own, so
                // tabbing is allowed only once it is on screen.
                anchor.tabbingMode = .disallowed
                anchor.orderFront(nil)
                anchor.tabbingMode = .preferred
            }
            for window in viewWindows.dropFirst() where window.tabGroup !== anchor.tabGroup {
                window.tabGroup?.removeWindow(window)
                anchor.addTabbedWindow(window, ordered: .above)
            }
            if let group = anchor.tabGroup {
                for (index, window) in viewWindows.enumerated() where group.windows.firstIndex(of: window) != index {
                    group.removeWindow(window)
                    group.insertWindow(window, at: index)
                }
                if let selected = state.selectedViewID.flatMap({ windows[$0] }), group.selectedWindow !== selected {
                    group.selectedWindow = selected
                }
                observe(group)
                ownedGroups[windowID] = group
            }
            let title = store.title(for: windowID) ?? store.appName
            for (view, window) in zip(views, viewWindows) {
                window.title = title
                window.tab.title = view.name
                updateAccessory(for: view.id)
            }
        }
        for (id, window) in windows where !open.contains(id) {
            windows[id] = nil
            windowObservations[id] = nil
            accessories[id] = nil
            window.close()
        }
    }

    private func window(for node: Node) -> NSWindow {
        if let window = windows[node.id] {
            return window
        }
        let window = NSWindow(
            contentRect: ContainerWindowController.defaultContentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.tabbingMode = .preferred
        window.tabbingIdentifier = tabbingIdentifier
        window.delegate = self
        if let controller = content(node.id) {
            window.contentViewController = controller
            window.setFrame(window.frameRect(forContentRect: ContainerWindowController.defaultContentRect), display: false)
        }
        windows[node.id] = window
        windowObservations[node.id] = window.observe(\.tabGroup, options: [.new]) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.nativeChange() }
        }
        return window
    }

    private func observe(_ group: NSWindowTabGroup) {
        let key = ObjectIdentifier(group)
        guard groupObservations[key] == nil else { return }
        groupObservations[key] = [
            group.observe(\.windows, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.nativeChange() }
            },
            // KVO's group parameter is not Sendable, so the handler finds
            // the group again by its identity.
            group.observe(\.selectedWindow, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.nativeSelection(inGroup: key) }
            },
        ]
    }

    /// Y4: the tab's accessory shows the view's count, including its
    /// descendants', because the tab bar has no tree to show them in.
    private func updateAccessory(for id: ViewID) {
        guard let window = windows[id] else { return }
        let count = store.activityCount(for: id, includingDescendants: true)
        let label = accessories[id] ?? NSTextField(labelWithString: "")
        accessories[id] = label
        label.stringValue = count > 0 ? "\(count)" : ""
        label.setAccessibilityLabel(count > 0 ? String(localized: "\(count) unseen lines") : nil)
        if window.tab.accessoryView !== label {
            window.tab.accessoryView = label
        }
    }

    // MARK: Tab groups to store

    private func nativeSelection(inGroup key: ObjectIdentifier) {
        guard !isSyncing,
            let group = currentGroups().first(where: { ObjectIdentifier($0) == key }),
            let selected = group.selectedWindow,
            let id = viewID(for: selected)
        else { return }
        if store.window(store.windowID(containing: id) ?? "")?.selectedViewID != id {
            store.selectView(id)
        }
    }

    /// Native changes arrive as several observations, such as a window's
    /// group and two groups' window lists, so they are reconciled once
    /// AppKit has finished. A run-loop block also runs in nested run loops,
    /// where a main-queue block waits for the current one to finish.
    private func nativeChange() {
        guard !isSyncing, !reconcileScheduled else { return }
        reconcileScheduled = true
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated {
                self?.reconcileScheduled = false
                self?.reconcile()
            }
        }
    }

    /// Maps the current tab groups back to store windows, then syncs.
    ///
    /// - A group holding views of several store windows was merged, or had
    ///   tabs dragged into it. Its views join the store window that owned
    ///   the group, or else the one with the most views in it.
    /// - A store window whose views are now in several groups had tabs moved
    ///   out. The group it owned keeps it, or else the one with the most of
    ///   its views, and each other group becomes a new store window (A7).
    public func reconcile() {
        var moved = false
        for group in currentGroups() {
            let ids = group.windows.compactMap(viewID(for:))
            let owners = ids.compactMap(store.windowID(containing:))
            guard Set(owners).count > 1, let target = owner(of: group) ?? majority(owners) else { continue }
            for id in ids where store.windowID(containing: id) != target {
                store.moveSubtree(id, to: .window(target))
                moved = true
            }
        }
        for windowID in store.windowIDs {
            let groups = currentGroups().filter { group in
                group.windows.contains { viewID(for: $0).flatMap(store.windowID(containing:)) == windowID }
            }
            guard groups.count > 1 else { continue }
            let sizes = groups.map { group in group.windows.filter { viewID(for: $0).flatMap(store.windowID(containing:)) == windowID }.count }
            let keep = groups.firstIndex { $0 === ownedGroups[windowID] } ?? sizes.indices.max { sizes[$0] < sizes[$1] } ?? 0
            for (index, group) in groups.enumerated() where index != keep {
                let ids = group.windows.compactMap(viewID(for:)).filter { store.windowID(containing: $0) == windowID }
                guard let first = ids.first else { continue }
                store.moveSubtree(first, to: .newWindow)
                if let newWindow = store.windowID(containing: first) {
                    for id in ids.dropFirst() where store.windowID(containing: id) == windowID {
                        store.moveSubtree(id, to: .window(newWindow))
                    }
                }
                moved = true
            }
        }
        // Undo reordering, and regroup subtrees that the store moved.
        if !moved {
            sync()
        }
    }

    private func currentGroups() -> [NSWindowTabGroup] {
        var seen: Set<ObjectIdentifier> = []
        var groups: [NSWindowTabGroup] = []
        for window in windows.values {
            guard let group = window.tabGroup, seen.insert(ObjectIdentifier(group)).inserted else { continue }
            groups.append(group)
        }
        return groups
    }

    private func owner(of group: NSWindowTabGroup) -> WindowID? {
        ownedGroups.first { $0.value === group }?.key
    }

    /// The most common store window, ties going to the earliest listed.
    private func majority(_ owners: [WindowID]) -> WindowID? {
        var counts: [WindowID: Int] = [:]
        for owner in owners {
            counts[owner, default: 0] += 1
        }
        return owners.max { counts[$0]! < counts[$1]! || (counts[$0]! == counts[$1]! && owners.firstIndex(of: $0)! > owners.firstIndex(of: $1)!) }
    }

    // MARK: Window delegate

    /// A tab's close button asks the store (V1), and the store's close
    /// closes the window. `close()` does not ask the delegate, so the
    /// store's own closes do not come back here. The experiment shows no
    /// confirmation sheet, so a live view stays open.
    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        if let id = viewID(for: sender) {
            store.requestCloseView(id)
        }
        return false
    }
}
