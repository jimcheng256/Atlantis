/// Reads and writes the layout preferences and remembered mappings under
/// Lemuria's key names, so existing Atlantis settings keep working.
///
/// It also holds the window layer's layout state: window frames, sidebar
/// widths, view-list collapse, and expanded rows. The prototype saves these
/// itself, synchronously, instead of using AppKit's autosave, whose saves
/// are deferred. Stage 7 imports Lemuria's keys for them.
@MainActor
public struct LayoutDefaults {
    public enum Key {
        public static let grouping = "lemuria.window.behavior"
        public static let displayStyle = "lemuria.display.style"
        /// Stored inverted: `true` turns dragging off.
        public static let draggingDisabled = "lemuria.dragging.disabled"
        public static let smallIcons = "lemuria.display.smallicons"
        public static let trafficIcon = "lemuria.display.trafficIcon"
        /// Despite its name, `true` skips the view close confirmation (V1).
        public static let skipViewCloseConfirmation = "lemuria.askViewClose"

        /// A1: the window a view was last placed in, when it differs from the
        /// policy's choice. The path keeps its exact case.
        public static func rememberedWindow(for path: ViewPath) -> String {
            "lemuria.viewWindow.\(path.rawValue)"
        }

        /// W1: a window's custom name.
        public static func customName(for windowID: WindowID) -> String {
            "lemuria.windowName.\(windowID.rawValue)"
        }

        /// W2: a window's frame, as `NSWindow.frameDescriptor`.
        public static func windowFrame(named name: String) -> String {
            "layout.windowFrame.\(name)"
        }

        /// D1: a window's sidebar width while it is shown.
        public static func sidebarWidth(for windowID: WindowID) -> String {
            "layout.sidebarWidth.\(windowID.rawValue)"
        }

        /// D1, D3: whether a window's sidebar or tab bar is hidden.
        public static func viewListCollapsed(for windowID: WindowID) -> String {
            "layout.viewListCollapsed.\(windowID.rawValue)"
        }

        /// D1: the paths of a window's expanded rows.
        public static func expandedPaths(for windowID: WindowID) -> String {
            "layout.expandedPaths.\(windowID.rawValue)"
        }
    }

    private let store: any KeyValueStoring

    /// Uses `store`, such as `UserDefaults.standard`. The default keeps
    /// everything in memory.
    public init(_ store: any KeyValueStoring = InMemoryKeyValueStore()) {
        self.store = store
    }

    // MARK: Preferences

    public var grouping: GroupingPolicy {
        get { store.string(forKey: Key.grouping).flatMap(GroupingPolicy.init(rawValue:)) ?? .automatic }
        nonmutating set { store.set(newValue.rawValue, forKey: Key.grouping) }
    }

    public var displayStyle: DisplayStyle {
        get { store.string(forKey: Key.displayStyle).flatMap(DisplayStyle.init(rawValue:)) ?? .source }
        nonmutating set { store.set(newValue.rawValue, forKey: Key.displayStyle) }
    }

    public var isDraggingEnabled: Bool {
        get { !store.bool(forKey: Key.draggingDisabled) }
        nonmutating set { store.set(!newValue, forKey: Key.draggingDisabled) }
    }

    public var usesSmallIcons: Bool {
        get { store.bool(forKey: Key.smallIcons) }
        nonmutating set { store.set(newValue, forKey: Key.smallIcons) }
    }

    public var showsTrafficIcon: Bool {
        get { store.bool(forKey: Key.trafficIcon) }
        nonmutating set { store.set(newValue, forKey: Key.trafficIcon) }
    }

    public var skipsViewCloseConfirmation: Bool {
        get { store.bool(forKey: Key.skipViewCloseConfirmation) }
        nonmutating set { store.set(newValue, forKey: Key.skipViewCloseConfirmation) }
    }

    // MARK: Remembered mappings and window names

    public func rememberedWindow(for path: ViewPath) -> WindowID? {
        store.string(forKey: Key.rememberedWindow(for: path)).map(WindowID.init(rawValue:))
    }

    /// Stores a mapping, or removes it when `windowID` is `nil`.
    public func setRememberedWindow(_ windowID: WindowID?, for path: ViewPath) {
        let key = Key.rememberedWindow(for: path)
        if let windowID {
            store.set(windowID.rawValue, forKey: key)
        } else {
            store.removeObject(forKey: key)
        }
    }

    // MARK: Layout state

    public func windowFrame(named name: String) -> String? {
        store.string(forKey: Key.windowFrame(named: name))
    }

    /// Stores a frame descriptor, or removes it when `frame` is `nil`.
    public func setWindowFrame(_ frame: String?, named name: String) {
        set(frame, forKey: Key.windowFrame(named: name))
    }

    public func sidebarWidth(for windowID: WindowID) -> Double? {
        store.object(forKey: Key.sidebarWidth(for: windowID)) as? Double
    }

    public func setSidebarWidth(_ width: Double, for windowID: WindowID) {
        store.set(width, forKey: Key.sidebarWidth(for: windowID))
    }

    public func isViewListCollapsed(for windowID: WindowID) -> Bool {
        store.bool(forKey: Key.viewListCollapsed(for: windowID))
    }

    public func setViewListCollapsed(_ collapsed: Bool, for windowID: WindowID) {
        store.set(collapsed, forKey: Key.viewListCollapsed(for: windowID))
    }

    /// The expanded rows' paths. Paths of rows that are not open stay saved,
    /// so a row that arrives later can expand.
    public func expandedPaths(for windowID: WindowID) -> Set<String> {
        Set(store.object(forKey: Key.expandedPaths(for: windowID)) as? [String] ?? [])
    }

    public func setExpandedPaths(_ paths: Set<String>, for windowID: WindowID) {
        store.set(paths.sorted(), forKey: Key.expandedPaths(for: windowID))
    }

    private func set(_ value: String?, forKey key: String) {
        if let value {
            store.set(value, forKey: key)
        } else {
            store.removeObject(forKey: key)
        }
    }

    // MARK: Window names

    public func customName(for windowID: WindowID) -> String? {
        store.string(forKey: Key.customName(for: windowID))
    }

    /// Stores a custom name, or removes it when `name` is `nil`.
    public func setCustomName(_ name: String?, for windowID: WindowID) {
        let key = Key.customName(for: windowID)
        if let name {
            store.set(name, forKey: key)
        } else {
            store.removeObject(forKey: key)
        }
    }
}
