/// Reads and writes the layout preferences and remembered mappings under
/// Lemuria's key names, so existing Atlantis settings keep working.
///
/// Window frames, sidebar widths, and expansion state use AppKit's native
/// autosave instead. Stage 7 imports Lemuria's keys for those.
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
