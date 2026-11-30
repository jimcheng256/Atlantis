import Foundation

/// Imports Lemuria's layout state from an export of Atlantis's defaults
/// domain, such as `defaults export net.riverdark.Atlantis file.plist`.
///
/// It only reads the export. It writes to the ``LayoutDefaults`` it is
/// applied to:
///
/// - Preferences, remembered mappings (A1), and window names (W1), which the
///   prototype reads under Lemuria's own keys, are copied as they are.
/// - Frames (W2) are copied under Lemuria's keys, and the prototype's saved
///   frame for the window is removed. Converting Lemuria's content size to a
///   frame needs the window's chrome, so a container window does it when it
///   opens. See ``LayoutDefaults/legacyWindowFrame(for:)``.
/// - Sidebar widths, view-list collapse, and expanded rows (D1) are mapped to
///   the prototype's `layout.*` keys.
///
/// Keys outside Lemuria's are ignored. Lemuria keys that cannot be used are
/// listed in the summary with the reason.
@MainActor
public struct LegacyLayoutImport {
    public enum ReadError: Error, Equatable {
        /// The file is a property list, but not a dictionary.
        case notADictionary
    }

    /// What an import wrote, and which Lemuria keys it skipped.
    public struct Summary: Equatable, Sendable {
        public var preferences = 0
        public var rememberedWindows = 0
        public var windowNames = 0
        public var windowFrames = 0
        public var sidebarWidths = 0
        public var collapsedViewLists = 0
        public var expandedRows = 0
        /// Skipped keys, each with the reason.
        public var skipped: [String: String] = [:]

        public init() {}
    }

    /// `RDNestedViewListMinimumWidth`. Lemuria raises a split view width below
    /// it, and restores an outline width below it at the default width.
    public static let minimumSidebarWidth = 120.0

    enum Prefix {
        static let rememberedWindow = "lemuria.viewWindow."
        static let windowName = "lemuria.windowName."
        static let windowFrame = ["lemuria.windowPos.x.", "lemuria.windowPos.y.", "lemuria.windowSize.width.", "lemuria.windowSize.height."]
        static let outlineWidth = "lemuria.outlineView.width."
        /// RBSplitView's autosave key for a window's vertical split, which
        /// Lemuria restores after the outline width, so its width wins.
        static let splitView = "RBSplitView V "
        static let itemExpanded = "lemuria.itemExpanded."
    }

    /// The preference keys the prototype shares with Lemuria, and how each
    /// value is checked.
    private static let preferenceKeys: [String: (Any) -> Any?] = [
        LayoutDefaults.Key.grouping: { ($0 as? String).flatMap(GroupingPolicy.init(rawValue:))?.rawValue },
        LayoutDefaults.Key.displayStyle: { ($0 as? String).flatMap(DisplayStyle.init(rawValue:))?.rawValue },
        LayoutDefaults.Key.draggingDisabled: boolean,
        LayoutDefaults.Key.smallIcons: boolean,
        LayoutDefaults.Key.trafficIcon: boolean,
        LayoutDefaults.Key.skipViewCloseConfirmation: boolean,
    ]

    /// The export's values.
    public let values: [String: Any]

    public init(values: [String: Any]) {
        self.values = values
    }

    /// Reads an exported defaults domain.
    public init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url)
        guard let values = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw ReadError.notADictionary
        }
        self.init(values: values)
    }

    /// Writes the export's layout state to `defaults`.
    @discardableResult
    public func apply(to defaults: LayoutDefaults) -> Summary {
        var summary = Summary()
        var handled: Set<String> = []

        importPreferences(to: defaults, &summary, &handled)
        importMappingsAndNames(to: defaults, &summary, &handled)
        importFrames(to: defaults, &summary, &handled)
        importSidebars(to: defaults, &summary, &handled)
        importExpansion(to: defaults, &summary, &handled)

        for key in values.keys where key.hasPrefix("lemuria.") && !handled.contains(key) {
            summary.skipped[key] = "Not used by the prototype."
        }
        return summary
    }

    // MARK: Kinds of keys

    private func importPreferences(to defaults: LayoutDefaults, _ summary: inout Summary, _ handled: inout Set<String>) {
        for (key, check) in Self.preferenceKeys {
            guard let value = values[key] else { continue }
            handled.insert(key)
            if let checked = check(value) {
                defaults.store.set(checked, forKey: key)
                summary.preferences += 1
            } else {
                summary.skipped[key] = "Unknown value \(value)."
            }
        }
    }

    private func importMappingsAndNames(to defaults: LayoutDefaults, _ summary: inout Summary, _ handled: inout Set<String>) {
        for (key, value) in values {
            if let rest = key.dropping(prefix: Prefix.rememberedWindow) {
                handled.insert(key)
                guard let path = ViewPath(rest), let window = value as? String, !window.isEmpty else {
                    summary.skipped[key] = "Not a view path and a window ID."
                    continue
                }
                defaults.setRememberedWindow(WindowID(rawValue: window), for: path)
                summary.rememberedWindows += 1
            } else if let rest = key.dropping(prefix: Prefix.windowName) {
                handled.insert(key)
                guard let name = value as? String else {
                    summary.skipped[key] = "Not a window name."
                    continue
                }
                defaults.setCustomName(name, for: WindowID(rawValue: rest))
                summary.windowNames += 1
            }
        }
    }

    private func importFrames(to defaults: LayoutDefaults, _ summary: inout Summary, _ handled: inout Set<String>) {
        for windowID in windowIDs(withPrefixes: Prefix.windowFrame) {
            let keys = Prefix.windowFrame.map { $0 + windowID.rawValue }
            handled.formUnion(keys)
            let numbers = keys.map { LayoutDefaults.number(values[$0]) ?? 0 }
            let frame = LegacyWindowFrame(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
            guard frame.origin != nil || frame.contentSize != nil else {
                for key in keys where values[key] != nil {
                    summary.skipped[key] = "Lemuria ignores a position or size with a zero or missing value."
                }
                continue
            }
            defaults.setLegacyWindowFrame(frame, for: windowID)
            defaults.setWindowFrame(nil, named: windowID.rawValue)
            summary.windowFrames += 1
        }
    }

    private func importSidebars(to defaults: LayoutDefaults, _ summary: inout Summary, _ handled: inout Set<String>) {
        let windows = windowIDs(withPrefixes: [Prefix.splitView, Prefix.outlineWidth])
        for windowID in windows {
            let splitKey = Prefix.splitView + windowID.rawValue
            let outlineKey = Prefix.outlineWidth + windowID.rawValue
            handled.formUnion([splitKey, outlineKey])

            if let state = values[splitKey] {
                if let sidebar = Self.sidebarState(fromSplitView: state) {
                    defaults.setSidebarWidth(max(sidebar.width, Self.minimumSidebarWidth), for: windowID)
                    defaults.setViewListCollapsed(sidebar.isCollapsed, for: windowID)
                    summary.sidebarWidths += 1
                    summary.collapsedViewLists += sidebar.isCollapsed ? 1 : 0
                    continue
                }
                summary.skipped[splitKey] = "Not a two-pane split view state."
            }
            guard let width = values[outlineKey].flatMap(LayoutDefaults.number) else {
                if values[outlineKey] != nil {
                    summary.skipped[outlineKey] = "Not a width."
                }
                continue
            }
            guard width >= Self.minimumSidebarWidth else {
                summary.skipped[outlineKey] = "Below Lemuria's minimum, so the default width applies."
                continue
            }
            defaults.setSidebarWidth(width, for: windowID)
            summary.sidebarWidths += 1
        }
    }

    /// Lemuria's key joins the window ID and the view path with a period, and
    /// both can contain periods. A key is matched to the longest window ID
    /// that other keys in the export name.
    private func importExpansion(to defaults: LayoutDefaults, _ summary: inout Summary, _ handled: inout Set<String>) {
        let known = knownWindowIDs().sorted { $0.rawValue.count > $1.rawValue.count }
        var expanded: [WindowID: Set<String>] = [:]
        for (key, value) in values {
            guard let rest = key.dropping(prefix: Prefix.itemExpanded) else { continue }
            handled.insert(key)
            guard Self.boolean(value) as? Bool == true else { continue }
            let match = known.lazy.compactMap { windowID in
                rest.dropping(prefix: windowID.rawValue + ".").flatMap(ViewPath.init).map { (windowID, $0) }
            }.first
            guard let (windowID, path) = match else {
                summary.skipped[key] = "No other key names this row's window."
                continue
            }
            expanded[windowID, default: []].insert(path.rawValue)
            summary.expandedRows += 1
        }
        for (windowID, paths) in expanded {
            defaults.setExpandedPaths(paths, for: windowID)
        }
    }

    // MARK: Helpers

    /// The window IDs in keys that start with any of `prefixes`.
    private func windowIDs(withPrefixes prefixes: [String]) -> [WindowID] {
        let ids = values.keys.flatMap { key in prefixes.compactMap { key.dropping(prefix: $0) } }
        return Set(ids).filter { !$0.isEmpty }.sorted().map(WindowID.init(rawValue:))
    }

    /// Every window ID the export names outside the expansion keys, and the
    /// main window.
    private func knownWindowIDs() -> Set<WindowID> {
        var ids = Set(windowIDs(withPrefixes: Prefix.windowFrame + [Prefix.outlineWidth, Prefix.splitView, Prefix.windowName]))
        ids.insert(.main)
        for (key, value) in values where key.hasPrefix(Prefix.rememberedWindow) {
            if let window = value as? String {
                ids.insert(WindowID(rawValue: window))
            }
        }
        return ids
    }

    /// Parses RBSplitView's saved state: the subview count, then each
    /// subview's width, negative when collapsed, and suffixed with `H` when
    /// hidden. Returns the first subview's width, rounded down as RBSplitView
    /// does, and whether it is collapsed.
    static func sidebarState(fromSplitView value: Any) -> (width: Double, isCollapsed: Bool)? {
        guard let string = value as? String else { return nil }
        let parts = string.split(separator: " ").map(String.init)
        guard parts.count == 3, Int(parts[0]) == 2,
            let dimension = Double(parts[1].hasSuffix("H") ? String(parts[1].dropLast()) : parts[1])
        else {
            return nil
        }
        return (abs(dimension).rounded(.down), dimension <= 0)
    }

    /// A Boolean value, as `boolForKey:` reads one: a number, or a string
    /// such as `YES` or `1`.
    nonisolated static func boolean(_ value: Any) -> Any? {
        switch value {
        case let number as NSNumber: return number.boolValue
        case let string as String:
            switch string.lowercased() {
            case "yes", "true", "1": return true
            case "no", "false", "0": return false
            default: return nil
            }
        default: return nil
        }
    }
}

extension String {
    /// The rest of the string after `prefix`, or `nil` if it does not start
    /// with `prefix`.
    fileprivate func dropping(prefix: String) -> String? {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : nil
    }
}
