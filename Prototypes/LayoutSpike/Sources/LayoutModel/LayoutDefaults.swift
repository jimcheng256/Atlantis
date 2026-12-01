import Foundation

/// Reads and writes the layout preferences and remembered mappings under
/// Lemuria's key names, so existing Atlantis settings keep working.
///
/// It also holds the window layer's layout state: window frames, sidebar
/// widths, view-list collapse, and expanded rows. The prototype saves these
/// itself, synchronously, instead of using AppKit's autosave, whose saves
/// are deferred. It reads Lemuria's saved frame when it has none of its own,
/// and ``LegacyLayoutImport`` maps Lemuria's other layout keys to its own.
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

        // Lemuria's layout keys, read when the prototype has no state of its
        // own and by ``LegacyLayoutImport``.

        /// W2: Lemuria's saved frame origin, where `axis` is `x` or `y`.
        public static func legacyWindowPosition(_ axis: String, for windowID: WindowID) -> String {
            "lemuria.windowPos.\(axis).\(windowID.rawValue)"
        }

        /// W2: Lemuria's saved content size, where `dimension` is `width` or
        /// `height`.
        public static func legacyWindowSize(_ dimension: String, for windowID: WindowID) -> String {
            "lemuria.windowSize.\(dimension).\(windowID.rawValue)"
        }
    }

    /// Internal so ``LegacyLayoutImport`` can copy values under Lemuria's
    /// keys as they are.
    let store: any KeyValueStoring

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

    /// The saved view-list state, or `nil` if none was saved.
    public func savedViewListCollapsed(for windowID: WindowID) -> Bool? {
        store.object(forKey: Key.viewListCollapsed(for: windowID)) as? Bool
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

    /// W2: Lemuria's saved frame for a window, used when the prototype has
    /// saved none. As in Lemuria, the position and the size each apply only
    /// when both of their values are nonzero. Returns `nil` when neither does.
    public func legacyWindowFrame(for windowID: WindowID) -> LegacyWindowFrame? {
        func value(_ key: String) -> Double {
            Self.number(store.object(forKey: key)) ?? 0
        }
        let frame = LegacyWindowFrame(
            x: value(Key.legacyWindowPosition("x", for: windowID)),
            y: value(Key.legacyWindowPosition("y", for: windowID)),
            width: value(Key.legacyWindowSize("width", for: windowID)),
            height: value(Key.legacyWindowSize("height", for: windowID))
        )
        return frame.origin == nil && frame.contentSize == nil ? nil : frame
    }

    /// Stores a legacy frame under Lemuria's keys, or removes them when
    /// `frame` is `nil`. A missing position or size is stored as zeros, as
    /// Lemuria reads them.
    public func setLegacyWindowFrame(_ frame: LegacyWindowFrame?, for windowID: WindowID) {
        let values: [(String, Double?)] = [
            (Key.legacyWindowPosition("x", for: windowID), frame?.origin?.x),
            (Key.legacyWindowPosition("y", for: windowID), frame?.origin?.y),
            (Key.legacyWindowSize("width", for: windowID), frame?.contentSize?.width),
            (Key.legacyWindowSize("height", for: windowID), frame?.contentSize?.height),
        ]
        for (key, value) in values {
            if frame == nil {
                store.removeObject(forKey: key)
            } else {
                store.set(value ?? 0, forKey: key)
            }
        }
    }

    /// Reads a number the way `floatForKey:` does: a number, or a string that
    /// parses as one.
    nonisolated static func number(_ value: Any?) -> Double? {
        switch value {
        case let number as NSNumber: number.doubleValue
        case let string as String: Double(string.trimmingCharacters(in: .whitespaces))
        default: nil
        }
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

/// W2: a window frame as Lemuria saved it: the window frame's origin and the
/// content view's size, each kept only when both of its values are nonzero.
public struct LegacyWindowFrame: Equatable, Sendable {
    public struct Point: Equatable, Sendable {
        public var x: Double
        public var y: Double
    }

    public struct Size: Equatable, Sendable {
        public var width: Double
        public var height: Double
    }

    /// The window frame's bottom-left corner.
    public var origin: Point?
    /// The content view's size, below the title bar and toolbar.
    public var contentSize: Size?

    /// Keeps the origin and size only where both of their values are
    /// nonzero, as Lemuria's `newWindowWithName:contentRect:` does.
    public init(x: Double = 0, y: Double = 0, width: Double = 0, height: Double = 0) {
        origin = x != 0 && y != 0 ? Point(x: x, y: y) : nil
        contentSize = width != 0 && height != 0 ? Size(width: width, height: height) : nil
    }
}
