import AppKit
import AtlantisStandIn
import LayoutModel
import LayoutUI

/// The Objective-C face of the layout store, shaped like Lemuria's
/// `RDNestedViewManager` as Atlantis uses it.
///
/// Descriptors are the views' identities: a descriptor's `viewUID` is its
/// `ViewID`, and its `view` is the content that moves between windows. The
/// store decides placement, focus, and activity. The bridge forwards the
/// results to descriptors and observers the way Lemuria did:
///
/// - `viewWasUnfocused` goes to the old view before the new one's
///   `viewWasFocused`, and `RDLemuriaViewSelectionDidChange` follows.
/// - Activity posts `RDLemuriaHasNewActivityNotification` when a view's first
///   unseen line arrives and `RDLemuriaHasNoActivityNotification` when it
///   clears.
/// - `close` goes to each view once it leaves every window, children before
///   parents.
@objc(RDNestedViewManager)
@MainActor
public final class NestedViewManager: NSObject, RDNestedViewManaging, ToolbarProviding {
    /// The manager Atlantis's call sites reach with
    /// `[RDNestedViewManager manager]`. Lemuria creates it on first use; here
    /// the host app creates it at launch and sets it.
    @objc(manager) public static var shared: NestedViewManager?

    public let store: LayoutStore
    public private(set) var coordinator: WindowCoordinator!
    public weak var delegate: (any RDNestedViewManagerDelegate)?

    private var descriptors: [ViewID: any RDNestedViewDescriptor] = [:]
    private var contents: [ViewID: DescriptorContent] = [:]
    /// The window whose toolbar is being requested, which Lemuria reports as
    /// the current window during the request.
    private var openingWindowID: WindowID?

    /// - Parameters:
    ///   - tracksAppState: Follows key windows and app activation through
    ///     AppKit's notifications, as Lemuria does. Tests that report them
    ///     to the store themselves turn this off.
    ///   - activate: Makes a window key (V2). Tests replace it.
    public init(
        defaults: LayoutDefaults = LayoutDefaults(),
        appName: String = ProcessInfo.processInfo.processName,
        tracksAppState: Bool = true,
        activate: @escaping @MainActor (NSWindow) -> Void = { $0.makeKeyAndOrderFront(nil) }
    ) {
        // The store asks for placeholder weights while the bridge is still
        // being created, so the closure reaches the bridge through a link.
        let link = ManagerLink()
        store = LayoutStore(defaults: defaults, appName: appName) { path in
            link.manager?.placeholderWeight(for: path) ?? 0
        }
        super.init()
        link.manager = self

        // Runs before the coordinator focuses the new view, so the old view
        // hears it lost focus first.
        store.addObserver { [weak self] events in self?.applyBeforeWindows(events) }
        coordinator = WindowCoordinator(
            store: store,
            toolbarProvider: self,
            content: { [weak self] id in self?.content(for: id) },
            viewInformation: { [weak self] record in self?.descriptors[record.id]?.closeInfoString() },
            activate: activate
        )
        store.addObserver { [weak self] events in self?.applyAfterWindows(events) }

        if tracksAppState {
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(windowDidBecomeKey(_:)), name: NSWindow.didBecomeKeyNotification, object: nil)
            center.addObserver(self, selector: #selector(appDidBecomeActive(_:)), name: NSApplication.didBecomeActiveNotification, object: nil)
            center.addObserver(self, selector: #selector(appDidResignActive(_:)), name: NSApplication.didResignActiveNotification, object: nil)
        }
    }

    // MARK: Adding and closing views

    public func addView(_ view: any RDNestedViewDescriptor) {
        guard let path = ViewPath(view.viewPath()) else { return }
        let id = ViewID(rawValue: view.viewUID())
        guard descriptors[id] == nil else { return }
        // The coordinator asks for the content while the view is added.
        descriptors[id] = view
        let record = ViewRecord(id: id, path: path, weight: Int(view.viewWeight()), isLiveSelf: view.isLiveSelf())
        let events = store.addView(record)
        if events.contains(where: { if case .rejected = $0 { true } else { false } }) {
            descriptors[id] = nil
        }
    }

    public func removeView(_ view: any RDNestedViewDescriptor) {
        store.removeView(id(of: view))
    }

    public func viewRequestedClose(_ view: any RDNestedViewDescriptor) {
        syncLiveState()
        coordinator.requestCloseView(id(of: view))
    }

    // MARK: Selection and lookup

    public func selectView(_ view: any RDNestedViewDescriptor) {
        store.selectView(id(of: view))
    }

    public func selectNextActiveView() -> Bool {
        let hadActivity = store.activeViewCount > 0
        store.selectNextActiveView()
        return hadActivity
    }

    public func currentFocusedView() -> (any RDNestedViewDescriptor)? {
        store.focusedViewID.flatMap { descriptors[$0] }
    }

    /// Ignores case across windows, as Lemuria's lookup does (H7).
    public func view(byPath path: String) -> (any RDNestedViewDescriptor)? {
        ViewPath(path).flatMap(store.view(matching:)).flatMap { descriptors[$0] }
    }

    public func view(byUid uid: String) -> (any RDNestedViewDescriptor)? {
        descriptors[ViewID(rawValue: uid)]
    }

    // MARK: Activity

    /// Records a line of unseen activity (Y1). Atlantis only ever passes
    /// `YES`, and the store clears activity itself when a view gains focus,
    /// so `NO` is ignored.
    public func view(_ view: any RDNestedViewDescriptor, hasActivity activity: Bool) {
        guard activity else { return }
        store.recordActivity(for: id(of: view))
    }

    public func hasActivitySelf(_ view: any RDNestedViewDescriptor) -> Bool {
        store.hasActivity(id(of: view), includingDescendants: false)
    }

    public func activeViews() -> [any RDNestedViewDescriptor] {
        store.activeViewIDs.compactMap { descriptors[$0] }
    }

    // MARK: Windows

    public func currentWindowUID() -> String? {
        openingWindowID?.rawValue ?? windowUID(for: NSApp.mainWindow)
    }

    public func window(forUID windowUID: String) -> NSWindow? {
        coordinator.controllers[WindowID(rawValue: windowUID)]?.window
    }

    public func renameWindow(_ window: NSWindow, withTitle title: String?) {
        guard let id = windowID(for: window) else { return }
        store.renameWindow(id, to: title)
    }

    public func windowUID(for window: NSWindow?) -> String? {
        windowID(for: window)?.rawValue
    }

    public func display(for window: NSWindow?) -> (any RDNestedViewDisplaying)? {
        windowID(for: window).map { WindowDisplay(manager: self, windowID: $0) }
    }

    // MARK: Toolbars

    public func makeToolbar(for windowID: WindowID) -> NSToolbar? {
        openingWindowID = windowID
        defer { openingWindowID = nil }
        return delegate?.nestedWindowToolbar?(windowID.rawValue)
    }

    // MARK: For the display adapter

    func descriptor(for id: ViewID?) -> (any RDNestedViewDescriptor)? {
        id.flatMap { descriptors[$0] }
    }

    func displayOrder(in windowID: WindowID) -> [ViewID]? {
        coordinator.controllers[windowID]?.display?.displayOrder
    }

    // MARK: Store events

    private func applyBeforeWindows(_ events: [LayoutEvent]) {
        for case .viewUnfocused(let id) in events {
            descriptors[id]?.viewWasUnfocused()
        }
    }

    /// Lemuria clears a view's activity as it gains focus and posts the
    /// selection change last, so activity notifications go first.
    private func applyAfterWindows(_ events: [LayoutEvent]) {
        let center = NotificationCenter.default
        for event in events {
            switch event {
            case .activityStarted(let id):
                if let view = descriptors[id] {
                    center.post(name: .RDLemuriaHasNewActivity, object: view)
                }
            case .activityCleared(let id):
                if let view = descriptors[id] {
                    center.post(name: .RDLemuriaHasNoActivity, object: view)
                }
            case .viewClosed(let id, _):
                contents[id] = nil
                descriptors.removeValue(forKey: id)?.close()
            default:
                break
            }
        }
        for case .viewFocused(let id) in events {
            if let view = descriptors[id] {
                center.post(name: .RDLemuriaViewSelectionDidChange, object: view)
            }
        }
    }

    // MARK: AppKit state

    @objc private func windowDidBecomeKey(_ notification: Notification) {
        store.setKeyWindow(windowID(for: notification.object as? NSWindow))
    }

    @objc private func appDidBecomeActive(_ notification: Notification) {
        store.setAppActive(true)
    }

    @objc private func appDidResignActive(_ notification: Notification) {
        store.setAppActive(false)
    }

    // MARK: Helpers

    private func id(of view: any RDNestedViewDescriptor) -> ViewID {
        ViewID(rawValue: view.viewUID())
    }

    private func windowID(for window: NSWindow?) -> WindowID? {
        guard let window else { return nil }
        return coordinator.controllers.first { $0.value.window === window }?.key
    }

    private func content(for id: ViewID) -> NSViewController? {
        if let content = contents[id] {
            return content
        }
        guard let descriptor = descriptors[id] else { return nil }
        let content = DescriptorContent(descriptor: descriptor)
        contents[id] = content
        return content
    }

    private func placeholderWeight(for path: ViewPath) -> Int {
        Int(delegate?.weight?(forView: path.rawValue) ?? 0)
    }

    /// Lemuria asks descriptors whether they are live when a close is
    /// requested (V1), so the store's live state is refreshed first.
    private func syncLiveState() {
        for (id, descriptor) in descriptors where store.record(for: id)?.isLiveSelf != descriptor.isLiveSelf() {
            store.setLive(descriptor.isLiveSelf(), for: id)
        }
    }
}

/// Lets the store's placeholder weight closure reach the bridge, which does
/// not exist yet when the store is created.
@MainActor
private final class ManagerLink {
    weak var manager: NestedViewManager?
}

/// Hosts a descriptor's view as a window's content. The view is the
/// descriptor's own instance, so it moves between windows unchanged.
@MainActor
final class DescriptorContent: NSViewController, FocusableContent {
    let descriptor: any RDNestedViewDescriptor

    init(descriptor: any RDNestedViewDescriptor) {
        self.descriptor = descriptor
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("DescriptorContent is created in code.")
    }

    override func loadView() {
        view = descriptor.view()
    }

    /// The coordinator calls this when the view gains focus (V3).
    func focus() {
        descriptor.viewWasFocused()
    }
}

/// What Atlantis used of a window's Lemuria display, for one window.
@MainActor
final class WindowDisplay: NSObject, RDNestedViewDisplaying {
    private weak var manager: NestedViewManager?
    let windowID: WindowID

    init(manager: NestedViewManager, windowID: WindowID) {
        self.manager = manager
        self.windowID = windowID
    }

    private var state: WindowState? {
        manager?.store.window(windowID)
    }

    func selectedView() -> (any RDNestedViewDescriptor)? {
        manager?.descriptor(for: state?.selectedViewID)
    }

    func nextView() -> (any RDNestedViewDescriptor)? {
        adjacentView(forward: true)
    }

    func previousView() -> (any RDNestedViewDescriptor)? {
        adjacentView(forward: false)
    }

    func isViewListCollapsed() -> Bool {
        state?.isViewListCollapsed ?? false
    }

    func expandViewList() {
        manager?.store.setViewListCollapsed(false, in: windowID)
    }

    func collapseViewList() {
        manager?.store.setViewListCollapsed(true, in: windowID)
    }

    func realViewsFlattened() -> [any RDNestedViewDescriptor] {
        (state?.viewsInDisplayOrder ?? []).compactMap { manager?.descriptor(for: $0.id) }
    }

    private func adjacentView(forward: Bool) -> (any RDNestedViewDescriptor)? {
        guard let manager else { return nil }
        let id = manager.store.adjacentView(in: windowID, displayOrder: manager.displayOrder(in: windowID), forward: forward)
        return manager.descriptor(for: id)
    }
}
