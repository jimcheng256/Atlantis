import AppKit
import LayoutModel
import LayoutUI
import SwiftUI

/// Drives the control panel from the live store. It stands in for Atlantis,
/// which adds views and sends them output in the real app.
///
/// `@Observable` needs macOS 14, so this uses `ObservableObject`. Every store
/// event is logged, and the log change refreshes the views that read the
/// store.
@MainActor
final class ControlPanelModel: ObservableObject {
    struct LogEntry: Identifiable, Hashable {
        let id: Int
        let date: Date
        let text: String
    }

    struct PendingConfirmation: Identifiable {
        let id = UUID()
        let confirmation: LayoutConfirmation
        let text: ConfirmationText
    }

    /// One node in the inspector's tree.
    struct NodeSummary: Identifiable, Hashable {
        let id: ViewID
        let path: ViewPath
        let isPlaceholder: Bool
        let isLive: Bool
        let ownActivity: Int
        let totalActivity: Int
        let isSelected: Bool
        let isFocused: Bool
        /// `nil` for a leaf, as `OutlineGroup` expects.
        let children: [NodeSummary]?
    }

    struct WindowSummary: Identifiable, Hashable {
        let id: WindowID
        let title: String
        let isKey: Bool
        let isViewListCollapsed: Bool
        let selectedPath: ViewPath?
        let nodes: [NodeSummary]
    }

    static let logLimit = 500

    let session: SpikeSession
    @Published private(set) var log: [LogEntry] = []
    @Published var pendingConfirmation: PendingConfirmation?
    /// The latest refused command, in words.
    @Published var message: String?
    @Published var trafficRate = 2 {
        didSet {
            if session.isTrafficRunning {
                session.startTraffic(linesPerSecond: trafficRate)
            }
        }
    }

    private var nextLogID = 0
    private let onResetDefaults: @MainActor () -> Void

    init(session: SpikeSession, onResetDefaults: @escaping @MainActor () -> Void) {
        self.session = session
        self.onResetDefaults = onResetDefaults
        session.store.addObserver { [weak self] events in self?.append(events) }
    }

    private var store: LayoutStore { session.store }

    // MARK: Views

    var views: [Node] { session.openViews }

    /// Opens a world's main view at `World` or, with a character,
    /// `Character@World`, as Atlantis names them.
    @discardableResult
    func addWorld(_ world: String, character: String) -> Bool {
        let world = world.trimmingCharacters(in: .whitespaces)
        let character = character.trimmingCharacters(in: .whitespaces)
        return addView(character.isEmpty ? world : "\(character)@\(world)")
    }

    /// Opens a view at a path such as `Avalon:chat`.
    @discardableResult
    func addView(_ pathString: String) -> Bool {
        guard let path = ViewPath(pathString.trimmingCharacters(in: .whitespaces)) else {
            message = String(localized: "Enter a path such as Avalon or Avalon:chat, without empty parts.")
            return false
        }
        let events = store.addView(ViewRecord(id: ViewID(rawValue: "spike:\(path.rawValue)"), path: path))
        return handle(events)
    }

    func setWeight(_ weight: Int, for id: ViewID) {
        handle(store.setWeight(weight, for: id))
    }

    func setLive(_ isLive: Bool, for id: ViewID) {
        handle(store.setLive(isLive, for: id))
    }

    func sendOutput(to id: ViewID) {
        session.sendOutput("Output at \(Date.now.formatted(date: .omitted, time: .standard))", to: id)
    }

    func select(_ id: ViewID) {
        handle(store.selectView(id))
    }

    func requestClose(_ id: ViewID) {
        handle(store.requestCloseView(id))
    }

    func requestCloseWindow(_ id: WindowID) {
        handle(store.requestCloseWindow(id))
    }

    func renameWindow(_ id: WindowID, to name: String) {
        handle(store.renameWindow(id, to: name))
    }

    func confirm(_ pending: PendingConfirmation) {
        pendingConfirmation = nil
        switch pending.confirmation {
        case .closeView(let id): handle(store.removeView(id))
        case .closeWindow(let id): handle(store.closeWindow(id))
        }
    }

    // MARK: Traffic

    var isTrafficRunning: Bool {
        get { session.isTrafficRunning }
        set {
            objectWillChange.send()
            if newValue {
                session.startTraffic(linesPerSecond: trafficRate)
            } else {
                session.stopTraffic()
            }
        }
    }

    var trafficLinesSent: Int { session.trafficLinesSent }

    // MARK: Preferences

    var grouping: GroupingPolicy {
        get { session.defaults.grouping }
        set { objectWillChange.send(); session.defaults.grouping = newValue }
    }

    /// Changing the style rebuilds every window's display (D4).
    var displayStyle: DisplayStyle {
        get { session.defaults.displayStyle }
        set { objectWillChange.send(); session.store.setDisplayStyle(newValue) }
    }

    var isDraggingEnabled: Bool {
        get { session.defaults.isDraggingEnabled }
        set { objectWillChange.send(); session.defaults.isDraggingEnabled = newValue }
    }

    var usesSmallIcons: Bool {
        get { session.defaults.usesSmallIcons }
        set { objectWillChange.send(); session.defaults.usesSmallIcons = newValue }
    }

    var showsTrafficIcon: Bool {
        get { session.defaults.showsTrafficIcon }
        set { objectWillChange.send(); session.defaults.showsTrafficIcon = newValue }
    }

    var skipsViewCloseConfirmation: Bool {
        get { session.defaults.skipsViewCloseConfirmation }
        set { objectWillChange.send(); session.defaults.skipsViewCloseConfirmation = newValue }
    }

    // MARK: Relaunch and import

    /// The result of the last relaunch or import.
    @Published private(set) var relaunchStatus: String?

    func simulateRelaunch() {
        objectWillChange.send()
        session.simulateRelaunch()
        relaunchStatus = String(localized: "Reopened \(store.viewCount) views from the saved layout.")
    }

    /// Imports Lemuria's layout from an export of Atlantis's defaults and
    /// relaunches. Each skipped key is listed in the event log.
    func importLemuriaLayout(from url: URL) {
        objectWillChange.send()
        do {
            let summary = try session.importLemuriaLayout(from: url)
            relaunchStatus = Self.describe(summary)
            appendLog(summary.skipped.sorted { $0.key < $1.key }.map { "Skipped \($0.key): \($0.value)" })
        } catch {
            relaunchStatus = String(localized: "Could not read \(url.lastPathComponent): \(error.localizedDescription)")
        }
    }

    static func describe(_ summary: LegacyLayoutImport.Summary) -> String {
        String(localized: """
            Imported \(summary.preferences) preferences, \(summary.rememberedWindows) remembered windows, \
            \(summary.windowNames) window names, \(summary.windowFrames) frames, \(summary.sidebarWidths) sidebar widths \
            (\(summary.collapsedViewLists) collapsed), and \(summary.expandedRows) expanded rows. \
            Skipped \(summary.skipped.count) keys.
            """)
    }

    func resetDefaults() {
        objectWillChange.send()
        onResetDefaults()
    }

    // MARK: Inspector

    var isAppActive: Bool { store.isAppActive }
    var keyWindowID: WindowID? { store.keyWindowID }
    var focusedPath: ViewPath? { store.focusedViewID.flatMap { store.record(for: $0)?.path } }
    var dockBadge: Int { store.activeViewCount }
    var activityOrder: [ViewPath] { store.activeViewIDs.compactMap { store.record(for: $0)?.path } }

    var windows: [WindowSummary] {
        store.windowIDs.compactMap { id in
            guard let window = store.window(id) else { return nil }
            return WindowSummary(
                id: id,
                title: store.title(for: id) ?? id.rawValue,
                isKey: store.keyWindowID == id,
                isViewListCollapsed: window.isViewListCollapsed,
                selectedPath: window.selectedViewID.flatMap { store.record(for: $0)?.path },
                nodes: window.roots.map { summary(of: $0, selected: window.selectedViewID) }
            )
        }
    }

    /// Remembered mappings, by path (A1).
    var rememberedMappings: [(path: String, window: String)] {
        let prefix = "lemuria.viewWindow."
        return session.userDefaults.dictionaryRepresentation()
            .compactMap { key, value in
                guard key.hasPrefix(prefix), let window = value as? String else { return nil }
                return (String(key.dropFirst(prefix.count)), window)
            }
            .sorted { $0.path < $1.path }
    }

    // MARK: Event log

    func clearLog() {
        log.removeAll()
    }

    // MARK: Helpers

    /// Shows a confirmation or a refusal from a command's events. Returns
    /// whether the command succeeded.
    @discardableResult
    private func handle(_ events: [LayoutEvent]) -> Bool {
        for event in events {
            switch event {
            case .rejected(let error):
                message = EventDescription.text(for: error)
                return false
            case .confirmationNeeded(let confirmation):
                let text = ConfirmationText(for: confirmation, in: store) { [session] in session.closeInformation(for: $0) }
                pendingConfirmation = PendingConfirmation(confirmation: confirmation, text: text)
            default:
                break
            }
        }
        message = nil
        return true
    }

    private func append(_ events: [LayoutEvent]) {
        appendLog(events.map(EventDescription.text(for:)))
    }

    private func appendLog(_ lines: [String]) {
        let now = Date.now
        for line in lines {
            log.append(LogEntry(id: nextLogID, date: now, text: line))
            nextLogID += 1
        }
        if log.count > Self.logLimit {
            log.removeFirst(log.count - Self.logLimit)
        }
    }

    private func summary(of node: Node, selected: ViewID?) -> NodeSummary {
        NodeSummary(
            id: node.id,
            path: node.path,
            isPlaceholder: node.isPlaceholder,
            isLive: store.isLive(node.id),
            ownActivity: store.activityCount(for: node.id, includingDescendants: false),
            totalActivity: store.activityCount(for: node.id, includingDescendants: true),
            isSelected: node.id == selected,
            isFocused: node.id == store.focusedViewID,
            children: node.children.isEmpty ? nil : node.children.map { summary(of: $0, selected: selected) }
        )
    }
}

/// Hosts the control panel. It is an ordinary window, not a container window,
/// so making it key leaves no view focused (V4).
@MainActor
final class ControlPanelWindowController: NSWindowController, NSWindowDelegate {
    /// The panel saves its frame synchronously, like container windows.
    private let frame: WindowFramePersistence

    init(model: ControlPanelModel) {
        frame = WindowFramePersistence(name: "ControlPanel", defaults: model.session.defaults)
        let window = NSWindow(contentViewController: NSHostingController(rootView: ControlPanelView(model: model)))
        window.title = String(localized: "Control Panel")
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 760, height: 560))
        window.contentMinSize = NSSize(width: 620, height: 420)
        super.init(window: window)
        window.delegate = self
        frame.restore(window)
    }

    func windowDidMove(_ notification: Notification) {
        if let window { frame.save(window) }
    }

    func windowDidResize(_ notification: Notification) {
        if let window { frame.save(window) }
    }

    /// The panel is reused after it closes, so saving resumes when it moves
    /// again. Closing does not resize it, so there is nothing to stop.
    func windowWillClose(_ notification: Notification) {
        if let window { frame.save(window) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ControlPanelWindowController is created in code.")
    }

    /// Command-W is Close View. The control panel has no views, so it closes
    /// the panel, as Command-W does in any other window.
    @objc func closeView(_ sender: Any?) {
        window?.performClose(sender)
    }
}
