import AppKit
import LayoutModel

/// Keeps one container window for each window in the layout store, and
/// sends the windows' commands back to the store.
///
/// The coordinator observes the store. It applies each command's events in a
/// fixed order: create windows, reload their view lists, apply collapse and
/// selection changes, set titles, close emptied windows, show new windows,
/// then activate and focus. Content moves into its new window before an
/// emptied window closes.
@MainActor
public final class WindowCoordinator: ContainerWindowControllerDelegate {
    public typealias ContentProvider = @MainActor (ViewID) -> NSViewController?

    public let store: LayoutStore
    public private(set) var controllers: [WindowID: ContainerWindowController] = [:]

    private let toolbarProvider: (any ToolbarProviding)?
    private let content: ContentProvider
    private let viewInformation: @MainActor (ViewRecord) -> String?
    private let activate: @MainActor (NSWindow) -> Void
    private var observer: LayoutStore.ObserverToken?

    /// - Parameters:
    ///   - content: The content controller for a real view. The host keeps
    ///     each controller for the life of its view (V5).
    ///   - viewInformation: The host's explanation of closing a real view,
    ///     as Lemuria's `closeInfoString` supplies (V1).
    ///   - activate: Makes a window key (V2). Tests replace it.
    public init(
        store: LayoutStore,
        toolbarProvider: (any ToolbarProviding)?,
        content: @escaping ContentProvider,
        viewInformation: @escaping @MainActor (ViewRecord) -> String? = { _ in nil },
        activate: @escaping @MainActor (NSWindow) -> Void = { $0.makeKeyAndOrderFront(nil) }
    ) {
        self.store = store
        self.toolbarProvider = toolbarProvider
        self.content = content
        self.viewInformation = viewInformation
        self.activate = activate
        observer = store.addObserver { [weak self] events in self?.apply(events) }
        apply(store.windowIDs.map(LayoutEvent.windowCreated))
    }

    // MARK: Applying events

    private func apply(_ events: [LayoutEvent]) {
        var created: [WindowID] = []
        var reloaded: Set<WindowID> = []
        var collapsed: [WindowID: Bool] = [:]
        var selected: Set<WindowID> = []
        var titled: Set<WindowID> = []
        var closed: [WindowID] = []
        var activated: [WindowID] = []
        var focused: ViewID?
        var focusChanged = false
        var newStyle: DisplayStyle?
        var activityChanged = false

        for event in events {
            switch event {
            case .windowCreated(let id):
                created.append(id)
                reloaded.insert(id)
                selected.insert(id)
                titled.insert(id)
            case .nodeInserted(let id, _, _, _), .placeholderReplaced(let id, _, _, _), .nodeRemoved(let id, _, _),
                .childrenReordered(let id, _), .viewUpdated(let id, _):
                reloaded.insert(id)
            case .viewListCollapsedChanged(let id, let isCollapsed):
                collapsed[id] = isCollapsed
            case .selectionChanged(let id, _):
                selected.insert(id)
            case .titleChanged(let id, _):
                titled.insert(id)
            case .windowClosed(let id):
                closed.append(id)
            case .keyWindowRequested(let id):
                activated.append(id)
            case .viewFocused(let id):
                focused = id
                focusChanged = true
            case .viewUnfocused:
                focusChanged = true
            case .displayStyleChanged(let style):
                newStyle = style
            case .activityCountChanged, .activityStarted, .activityCleared:
                activityChanged = true
            default:
                break
            }
        }

        for id in created where controllers[id] == nil {
            controllers[id] = makeController(for: id)
        }
        if let newStyle {
            for (id, controller) in controllers where controller.display?.style != newStyle {
                switchDisplay(of: controller, to: newStyle)
                reloaded.insert(id)
                selected.insert(id)
            }
        }
        for id in reloaded {
            guard let state = store.window(id) else { continue }
            controllers[id]?.display?.reload(from: state)
        }
        for (id, isCollapsed) in collapsed {
            controllers[id]?.display?.setViewListCollapsed(isCollapsed)
        }
        for id in selected {
            showSelection(in: id)
        }
        if activityChanged {
            for controller in controllers.values {
                controller.display?.refreshActivity()
            }
        }
        for id in titled {
            if let title = store.title(for: id) {
                controllers[id]?.window?.title = title
            }
        }
        for id in closed {
            controllers.removeValue(forKey: id)?.closeFromStore()
        }
        for id in created {
            show(id)
        }
        for id in activated {
            if let window = controllers[id]?.window {
                activate(window)
            }
        }
        if focusChanged {
            if let focused, let focusable = content(focused) as? FocusableContent {
                focusable.focus()
            }
            // V3: toolbar items follow the focused view.
            for controller in controllers.values {
                controller.window?.toolbar?.validateVisibleItems()
            }
        }
    }

    private func makeController(for id: WindowID) -> ContainerWindowController {
        let display = makeDisplay(store.defaults.displayStyle, for: id)
        let controller = ContainerWindowController(windowID: id, toolbarProvider: toolbarProvider, display: display)
        controller.delegate = self
        return controller
    }

    private func makeDisplay(_ style: DisplayStyle, for id: WindowID) -> any DisplayController {
        let context = DisplayContext(
            activityCount: { [store] viewID, includingDescendants in
                store.activityCount(for: viewID, includingDescendants: includingDescendants)
            },
            usesSmallIcons: { [store] in store.defaults.usesSmallIcons },
            showsTrafficIcon: { [store] in store.defaults.showsTrafficIcon },
            select: { [weak self] viewID in self?.store.selectView(viewID) },
            requestClose: { [weak self] viewID in self?.requestCloseView(viewID, in: id) },
            forwardKey: { [weak self] event in self?.forwardKey(event, from: id) }
        )
        return DisplayFactory.make(style, windowID: id, context: context)
    }

    /// D4: rebuilds a window's display in the new style. The content host
    /// takes the selected view's existing content (V5), the sidebar styles
    /// restore width and expansion from their shared autosave names, and the
    /// view list keeps the store's collapse state without resizing the
    /// window.
    private func switchDisplay(of controller: ContainerWindowController, to style: DisplayStyle) {
        let display = makeDisplay(style, for: controller.windowID)
        controller.replaceDisplay(display)
        if let state = store.window(controller.windowID) {
            display.setViewListCollapsed(state.isViewListCollapsed, resizesWindow: false)
        }
    }

    private func requestCloseView(_ viewID: ViewID, in windowID: WindowID) {
        guard let controller = controllers[windowID] else { return }
        confirmIfNeeded(store.requestCloseView(viewID), in: controller)
    }

    private func showSelection(in id: WindowID) {
        guard let controller = controllers[id], let display = controller.display, let state = store.window(id) else { return }
        let viewID = state.selectedViewID
        display.select(viewID)
        display.contentHost.show(viewID.flatMap(content), for: viewID)
        // Another window's host may have shown this content before a move.
        for other in controllers.values where other !== controller {
            other.display?.contentHost.releaseIfTaken()
        }
    }

    /// W4: a new window becomes key only if no window is key. A3: a window
    /// created collapsed hides its view list; otherwise its autosaved state
    /// applies and is reported to the store.
    private func show(_ id: WindowID) {
        guard let controller = controllers[id], let window = controller.window, let state = store.window(id) else { return }
        if NSApp.keyWindow == nil {
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFront(nil)
        }
        guard let display = controller.display else { return }
        if state.isViewListCollapsed {
            display.setViewListCollapsed(true)
        } else if display.isViewListCollapsed {
            // Report the restored state after this batch of events, rather
            // than changing the store while its observers run.
            Task { @MainActor [store] in
                store.setViewListCollapsed(true, in: id)
            }
        }
    }

    private func forwardKey(_ event: NSEvent, from id: WindowID) {
        guard let viewID = store.window(id)?.selectedViewID,
            let controller = content(viewID),
            let window = controllers[id]?.window
        else { return }
        (controller as? FocusableContent)?.focus()
        window.firstResponder?.keyDown(with: event)
    }

    // MARK: Container window delegate

    public func windowState(for controller: ContainerWindowController) -> WindowState? {
        store.window(controller.windowID)
    }

    public func toggleViewList(in controller: ContainerWindowController) {
        guard let state = store.window(controller.windowID) else { return }
        store.setViewListCollapsed(!state.isViewListCollapsed, in: controller.windowID)
    }

    public func selectAdjacentView(in controller: ContainerWindowController, forward: Bool) {
        let order = controller.display?.displayOrder
        if forward {
            store.selectNextView(in: controller.windowID, displayOrder: order)
        } else {
            store.selectPreviousView(in: controller.windowID, displayOrder: order)
        }
    }

    public func closeSelectedView(in controller: ContainerWindowController) {
        guard let selected = store.window(controller.windowID)?.selectedViewID else { return }
        confirmIfNeeded(store.requestCloseView(selected), in: controller)
    }

    public func rename(_ controller: ContainerWindowController, to name: String) {
        store.renameWindow(controller.windowID, to: name)
    }

    public func requestClose(_ controller: ContainerWindowController) {
        confirmIfNeeded(store.requestCloseWindow(controller.windowID), in: controller)
    }

    /// Shows a confirmation sheet when a request needs one (V1, W6).
    private func confirmIfNeeded(_ events: [LayoutEvent], in controller: ContainerWindowController) {
        guard let window = controller.window,
            let confirmation = events.lazy.compactMap({ event -> LayoutConfirmation? in
                if case .confirmationNeeded(let confirmation) = event { return confirmation }
                return nil
            }).first
        else { return }

        let text = ConfirmationText(for: confirmation, in: store, viewInformation: viewInformation)
        let alert = NSAlert()
        alert.messageText = text.message
        alert.informativeText = text.informativeText ?? ""
        alert.addButton(withTitle: text.confirmTitle).hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            switch confirmation {
            case .closeView(let id): self.store.removeView(id)
            case .closeWindow(let id): self.store.closeWindow(id)
            }
        }
    }
}
