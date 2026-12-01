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
    /// The drag rules for every window's rows and tabs (G1 through G8).
    public private(set) lazy var drag = DragController(store: store) { [weak self] id, request in
        self?.move(id, request)
    }
    /// How far a window from Move to New Window sits from its source.
    static let newWindowOffset: CGFloat = 24

    private let toolbarProvider: (any ToolbarProviding)?
    private let content: ContentProvider
    private let viewInformation: @MainActor (ViewRecord) -> String?
    private let activate: @MainActor (NSWindow) -> Void
    private var observer: LayoutStore.ObserverToken?
    /// The frame for the window that the current move creates (G4).
    private var newWindowFrame: NSRect?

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
            let controller = makeController(for: id)
            controllers[id] = controller
            if let frame = newWindowFrame {
                newWindowFrame = nil
                controller.placeNewWindow(frame)
            }
        }
        if let newStyle {
            for (id, controller) in controllers where controller.display?.style != newStyle {
                switchDisplay(of: controller, to: newStyle)
                reloaded.insert(id)
                selected.insert(id)
            }
            // The rebuilt display took the content out of the window, which
            // dropped its keyboard focus, so the focused view takes it again.
            if !focusChanged, let current = store.focusedViewID {
                focused = current
                focusChanged = true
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
        let controller = ContainerWindowController(
            windowID: id,
            toolbarProvider: toolbarProvider,
            display: display,
            defaults: store.defaults
        )
        controller.delegate = self
        return controller
    }

    private func makeDisplay(_ style: DisplayStyle, for id: WindowID) -> any DisplayController {
        let context = DisplayContext(
            defaults: store.defaults,
            activityCount: { [store] viewID, includingDescendants in
                store.activityCount(for: viewID, includingDescendants: includingDescendants)
            },
            usesSmallIcons: { [store] in store.defaults.usesSmallIcons },
            showsTrafficIcon: { [store] in store.defaults.showsTrafficIcon },
            select: { [weak self] viewID in self?.store.selectView(viewID) },
            requestClose: { [weak self] viewID in self?.requestCloseView(viewID, in: id) },
            forwardKey: { [weak self] event in self?.forwardKey(event, from: id) },
            drag: drag,
            moveTargets: { [weak self] in self?.moveTargets(excluding: id) ?? [] },
            move: { [weak self] viewID, request in self?.move(viewID, request) }
        )
        return DisplayFactory.make(style, windowID: id, context: context)
    }

    /// D4: rebuilds a window's display in the new style. The content host
    /// takes the selected view's existing content (V5), the sidebar styles
    /// restore width and expansion from the same saved state, and the view
    /// list keeps the store's collapse state without resizing the window.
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

    /// W4: a new window becomes key only if no window is key. A collapsed
    /// view list hides at once (A3, D1). A window at the default frame
    /// shrinks around the sidebar, as Lemuria's new windows do. A window at
    /// a saved frame was saved collapsed, so it keeps its size.
    private func show(_ id: WindowID) {
        guard let controller = controllers[id], let window = controller.window, let state = store.window(id) else { return }
        if NSApp.keyWindow == nil {
            window.makeKeyAndOrderFront(nil)
        } else {
            window.orderFront(nil)
        }
        if state.isViewListCollapsed, let display = controller.display, !display.isViewListCollapsed {
            display.setViewListCollapsed(true, resizesWindow: !controller.restoredFrame)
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

    // MARK: Moving views

    /// Moves a view or placeholder with its subtree. Drops and the Move to
    /// Window commands both come here (G3, G4, G9). A new window takes the
    /// source window's size, with its top-left corner at the drop point, or
    /// offset from the source window for a menu command (G4).
    public func move(_ id: ViewID, _ request: MoveRequest) {
        switch request {
        case .window(let target):
            store.moveSubtree(id, to: .window(target))
        case .newWindow(let topLeft):
            let source = store.windowID(containing: id).flatMap { controllers[$0]?.window }
            newWindowFrame = source.map { Self.frame(nextTo: $0.frame, topLeft: topLeft) }
            defer { newWindowFrame = nil }
            store.moveSubtree(id, to: .newWindow)
        }
    }

    /// A frame the size of `source`, with its top-left corner at `topLeft`,
    /// or offset down and right from the source's corner.
    static func frame(nextTo source: NSRect, topLeft: CGPoint?) -> NSRect {
        let corner = topLeft ?? CGPoint(x: source.minX + newWindowOffset, y: source.maxY - newWindowOffset)
        return NSRect(x: corner.x, y: corner.y - source.height, width: source.width, height: source.height)
    }

    /// The open windows other than `windowID`, by title, in creation order
    /// (G9).
    public func moveTargets(excluding windowID: WindowID) -> [MoveTarget] {
        store.windowIDs.filter { $0 != windowID }.compactMap { id in
            store.title(for: id).map { MoveTarget(windowID: id, title: $0) }
        }
    }

    // MARK: Container window delegate

    public func dragOperation(for pasteboard: NSPasteboard, over controller: ContainerWindowController) -> NSDragOperation {
        drag.operation(for: pasteboard, over: controller.windowID)
    }

    public func acceptDrop(from pasteboard: NSPasteboard, on controller: ContainerWindowController) -> Bool {
        drag.acceptDrop(from: pasteboard, on: controller.windowID)
    }

    public func moveTargets(for controller: ContainerWindowController) -> [MoveTarget] {
        moveTargets(excluding: controller.windowID)
    }

    public func moveSelectedView(in controller: ContainerWindowController, _ request: MoveRequest) {
        guard let selected = store.window(controller.windowID)?.selectedViewID else { return }
        move(selected, request)
    }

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

    /// Asks to close a view or placeholder, as a close button does, with a
    /// confirmation sheet on its window when V1 needs one.
    public func requestCloseView(_ id: ViewID) {
        guard let windowID = store.windowID(containing: id) else { return }
        requestCloseView(id, in: windowID)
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
