import AppKit
import LayoutModel
import LayoutUI

/// Holds the live layout store and stands in for Atlantis: it owns each
/// view's mock content, sends output, and reports app and key-window changes
/// to the store.
@MainActor
final class SpikeSession {
    let store: LayoutStore
    let defaults: LayoutDefaults
    let userDefaults: UserDefaults
    let content = MockContentLibrary()

    /// The running traffic task. Internal so tests can check that stopping
    /// cancels it.
    private(set) var traffic: Task<Void, Never>?
    private(set) var trafficLinesSent = 0
    /// Set while a relaunch closes and reopens views, so their content, as a
    /// stand-in for their sessions, survives.
    private var keepsContent = false

    init(userDefaults: UserDefaults) {
        self.userDefaults = userDefaults
        defaults = LayoutDefaults(userDefaults)
        // Atlantis answers 0 for paths it has no configured weight for.
        store = LayoutStore(defaults: defaults, appName: ProcessInfo.processInfo.processName) { _ in 0 }
        store.addObserver { [weak self] _ in self?.syncContent() }
    }

    /// Every real view, in each window's display order.
    var openViews: [Node] {
        store.windowIDs.flatMap { store.window($0)?.viewsInDisplayOrder ?? [] }
    }

    /// Paths for a quick start: two worlds, one with a character, with
    /// spawns and a notepad.
    static let samplePaths = ["Avalon", "Avalon:chat", "Avalon:Notepad", "Gandalf@Brigadoon", "Gandalf@Brigadoon:ooc"]

    /// Opens the sample views that are not already open.
    func openSampleViews() {
        for string in Self.samplePaths {
            guard let path = ViewPath(string), store.view(matching: path) == nil else { continue }
            store.addView(ViewRecord(id: ViewID(rawValue: "spike:\(string)"), path: path))
        }
    }

    // MARK: Relaunch and import

    /// Simulates quitting and relaunching: closes every window, as quitting
    /// does, without ending the views' sessions, then opens the same views
    /// again in the order they were first opened. Assignment, frames, and
    /// sidebar state then come only from the saved defaults.
    ///
    /// - Parameter whileClosed: Runs after every window has closed and saved
    ///   its layout, and before the views reopen.
    func simulateRelaunch(whileClosed: () -> Void = {}) {
        let records = store.viewRecordsInOpenOrder
        keepsContent = true
        for windowID in store.windowIDs {
            store.closeWindow(windowID)
        }
        whileClosed()
        for record in records {
            store.addView(record)
        }
        keepsContent = false
        syncContent()
    }

    /// Replaces the prototype's saved layout with Lemuria's from an export of
    /// Atlantis's defaults domain, then relaunches so the views reopen as
    /// Atlantis would place them. The export is only read.
    @discardableResult
    func importLemuriaLayout(from url: URL) throws -> LegacyLayoutImport.Summary {
        let legacy = try LegacyLayoutImport(contentsOf: url)
        var summary = LegacyLayoutImport.Summary()
        simulateRelaunch {
            clearLayoutState()
            summary = legacy.apply(to: defaults)
        }
        return summary
    }

    /// Removes the saved layout state, preferences, and mappings, keeping
    /// the control panel's and toolbars' own state.
    private func clearLayoutState() {
        let prefixes = ["lemuria.", "layout."]
        for key in userDefaults.dictionaryRepresentation().keys where prefixes.contains(where: key.hasPrefix) {
            userDefaults.removeObject(forKey: key)
        }
    }

    // MARK: Output and traffic

    /// Appends a line to a view's output and records it as activity (Y1).
    func sendOutput(_ line: String, to id: ViewID) {
        content.controller(for: id)?.appendOutput(line)
        store.recordActivity(for: id)
    }

    var isTrafficRunning: Bool {
        traffic != nil
    }

    /// Sends a line to a random open view `linesPerSecond` times a second
    /// until stopped.
    func startTraffic(linesPerSecond: Int) {
        stopTraffic()
        let interval = Duration.seconds(1) / max(linesPerSecond, 1)
        traffic = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled else { return }
                self?.sendTrafficLine()
            }
        }
    }

    func stopTraffic() {
        traffic?.cancel()
        traffic = nil
    }

    /// Sends one line of traffic to a random open view, if any is open.
    func sendTrafficLine() {
        guard let view = openViews.randomElement() else { return }
        trafficLinesSent += 1
        sendOutput("Traffic line \(trafficLinesSent)", to: view.id)
    }

    // MARK: App and window state

    /// Reports a key window to the store. A window that is not a container
    /// window leaves no view focused (V4).
    func windowBecameKey(_ window: NSWindow) {
        let container = window.windowController as? ContainerWindowController
        store.setKeyWindow(container?.windowID)
    }

    func appActiveChanged(_ isActive: Bool) {
        store.setAppActive(isActive)
    }

    /// Lemuria's `closeInfoString` for Atlantis views: closing a world's main
    /// view disconnects it.
    func closeInformation(for record: ViewRecord) -> String? {
        record.path.isTopLevel
            ? String(localized: "Closing this view will disconnect this world, and close its other views.")
            : nil
    }

    // MARK: Helpers

    private func syncContent() {
        guard !keepsContent else { return }
        content.sync(openViewIDs: Set(openViews.map(\.id)))
    }
}

/// The mock content for each open view, created when the view opens and
/// dropped when it closes. Stage 4 hosts these in container windows.
@MainActor
final class MockContentLibrary {
    private var controllers: [ViewID: MockContentViewController] = [:]

    func controller(for id: ViewID) -> MockContentViewController? {
        controllers[id]
    }

    var count: Int {
        controllers.count
    }

    func sync(openViewIDs: Set<ViewID>) {
        for id in controllers.keys where !openViewIDs.contains(id) {
            controllers[id] = nil
        }
        for id in openViewIDs where controllers[id] == nil {
            controllers[id] = MockContentViewController()
        }
    }
}
