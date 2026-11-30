import AppKit
import LayoutModel

/// Handles a container window's commands. ``WindowCoordinator`` implements it
/// by sending commands to the layout store.
@MainActor
public protocol ContainerWindowControllerDelegate: AnyObject {
    /// The window's current state, or `nil` if the store has none.
    func windowState(for controller: ContainerWindowController) -> WindowState?
    func toggleViewList(in controller: ContainerWindowController)
    func selectAdjacentView(in controller: ContainerWindowController, forward: Bool)
    func closeSelectedView(in controller: ContainerWindowController)
    func rename(_ controller: ContainerWindowController, to name: String)
    /// The user asked to close the window, as with its close button.
    func requestClose(_ controller: ContainerWindowController)
    /// Whether the window accepts a dragged view (G3, G5).
    func dragOperation(for pasteboard: NSPasteboard, over controller: ContainerWindowController) -> NSDragOperation
    /// Accepts a dragged view dropped on the window (G3, G5, G7).
    func acceptDrop(from pasteboard: NSPasteboard, on controller: ContainerWindowController) -> Bool
    /// The other windows the selected view can move to (G9).
    func moveTargets(for controller: ContainerWindowController) -> [MoveTarget]
    /// Moves the selected view, as the Move to Window commands do (G9).
    func moveSelectedView(in controller: ContainerWindowController, _ request: MoveRequest)
}

/// Owns one container window: the window that hosts a display style and the
/// views assigned to it.
@MainActor
public final class ContainerWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation,
    NSToolbarItemValidation, LayoutCommandHandling, LayoutStatePersisting
{
    /// Lemuria's default content rect for a new window (W2).
    public static let defaultContentRect = NSRect(x: 200, y: 300, width: 800, height: 600)

    public let windowID: WindowID
    public weak var delegate: (any ContainerWindowControllerDelegate)?
    public private(set) var display: (any DisplayController)?
    /// Whether the window opened at a saved frame, its own or Lemuria's,
    /// rather than the default.
    public private(set) var restoredFrame = false
    private let frame: WindowFramePersistence
    private let defaults: LayoutDefaults
    /// Whether frame changes are saved. Stops at teardown.
    private var isSavingFrame = true
    /// Set while the store closes the window, so the close is not routed back
    /// to the store as a request.
    private var isClosingFromStore = false

    /// - Parameters:
    ///   - display: The display style's controller, or `nil` for an empty
    ///     window.
    ///   - defaults: Where the window saves its frame (W2).
    public init(
        windowID: WindowID,
        toolbarProvider: (any ToolbarProviding)?,
        display: (any DisplayController)? = nil,
        defaults: LayoutDefaults = LayoutDefaults()
    ) {
        self.windowID = windowID
        self.display = display
        frame = WindowFramePersistence(name: windowID.rawValue, defaults: defaults)
        self.defaults = defaults

        let window = ContainerWindow(
            contentRect: Self.defaultContentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        // Container windows manage their own views. Native window tabbing is
        // only explored behind a flag in stage 8.
        window.tabbingMode = .disallowed
        window.title = ProcessInfo.processInfo.processName
        window.toolbarStyle = .unified
        window.toolbar = toolbarProvider?.makeToolbar(for: windowID)
        window.contentViewController = display ?? EmptyContainerViewController()
        // Setting the content view controller sizes the window to its view,
        // so restore the default frame before applying any saved one.
        window.setFrame(window.frameRect(forContentRect: Self.defaultContentRect), display: false)

        super.init(window: window)
        window.delegate = self
        window.dropHandler = self
        window.registerForDraggedTypes([DragController.pasteboardType])
        restoredFrame = restoreFrame(window)
        // The window now has its final frame, so the display can restore its
        // own layout.
        display?.restoreLayoutState()
    }

    // MARK: Layout state

    public func restoreLayoutState() {
        guard let window else { return }
        restoredFrame = restoreFrame(window)
        display?.restoreLayoutState()
    }

    /// Applies the window's saved frame, or else Lemuria's (W2). Returns
    /// whether either existed.
    ///
    /// Lemuria saved the frame's origin and the content view's size, which
    /// was the area below the title bar and toolbar. Container windows use
    /// `.fullSizeContentView`, where `frameRect(forContentRect:)` adds
    /// nothing, so the frame adds the window's own chrome above
    /// `contentLayoutRect` instead. The window then covers the area Atlantis
    /// showed. The frame is saved at once, so the window's own frame is used
    /// from then on.
    private func restoreFrame(_ window: NSWindow) -> Bool {
        if frame.restore(window) {
            return true
        }
        guard let legacy = defaults.legacyWindowFrame(for: windowID) else { return false }
        var contentRect = Self.defaultContentRect
        if let origin = legacy.origin {
            contentRect.origin = NSPoint(x: origin.x, y: origin.y)
        }
        if let size = legacy.contentSize {
            contentRect.size = NSSize(width: size.width, height: size.height)
        }
        let chrome = window.frame.height - window.contentLayoutRect.height
        contentRect.size.height += chrome
        window.setFrame(contentRect, display: false)
        if isSavingFrame {
            frame.save(window)
        }
        return true
    }

    /// Saves the frame and the display's layout now (W2, D1).
    public func saveLayoutState() {
        if isSavingFrame, let window {
            frame.save(window)
        }
        display?.saveLayoutState()
    }

    public func finishLayoutState() {
        saveLayoutState()
        isSavingFrame = false
        display?.finishLayoutState()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ContainerWindowController is created in code.")
    }

    /// Places a window that a move created (G4), keeping it on the screen
    /// that holds its top-left corner, and saves the frame (W2).
    public func placeNewWindow(_ frame: NSRect) {
        guard let window else { return }
        let topLeft = NSPoint(x: frame.minX, y: frame.maxY)
        let screen = NSScreen.screens.first { $0.frame.contains(topLeft) } ?? window.screen ?? NSScreen.main
        window.setFrame(window.constrainFrameRect(frame, to: screen), display: false)
        if isSavingFrame {
            self.frame.save(window)
        }
    }

    /// Replaces the display, as when the style changes (D4), keeping the
    /// window's frame. Setting a content view controller resizes the window
    /// to its view, so the frame is restored afterward, before the new
    /// display restores its own layout.
    public func replaceDisplay(_ newDisplay: any DisplayController) {
        guard let window else { return }
        // Finish the old display's layout first, so the new one restores the
        // latest state, such as a divider just moved, and the old one cannot
        // save its teardown layout over it.
        display?.finishLayoutState()
        let frame = window.frame
        display = newDisplay
        window.contentViewController = newDisplay
        window.setFrame(frame, display: true)
        newDisplay.restoreLayoutState()
    }

    /// Closes the window because the store closed it (W5, W6), finishing
    /// its layout state first.
    public func closeFromStore() {
        finishLayoutState()
        isClosingFromStore = true
        close()
        isClosingFromStore = false
    }

    // MARK: Window delegate

    /// W2: the frame is saved synchronously whenever it changes.
    public func windowDidMove(_ notification: Notification) {
        if isSavingFrame, let window { frame.save(window) }
    }

    public func windowDidResize(_ notification: Notification) {
        if isSavingFrame, let window { frame.save(window) }
    }

    /// The close button asks the store, which may need confirmation (W6).
    /// The store's `windowClosed` event closes the window.
    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        if isClosingFromStore || delegate == nil {
            return true
        }
        delegate?.requestClose(self)
        return false
    }

    // MARK: Layout commands

    @objc public func toggleViewList(_ sender: Any?) {
        delegate?.toggleViewList(in: self)
    }

    @objc public func selectPreviousView(_ sender: Any?) {
        delegate?.selectAdjacentView(in: self, forward: false)
    }

    @objc public func selectNextView(_ sender: Any?) {
        delegate?.selectAdjacentView(in: self, forward: true)
    }

    @objc public func closeView(_ sender: Any?) {
        delegate?.closeSelectedView(in: self)
    }

    /// Asks for a custom name in a sheet (W1). An empty name restores the
    /// default title.
    @objc public func renameWindow(_ sender: Any?) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Rename Window")
        alert.informativeText = String(localized: "Leave the name empty to use the default title.")
        let field = NSTextField(string: "")
        field.placeholderString = String(localized: "Window Name")
        field.frame.size.width = 260
        field.setAccessibilityLabel(String(localized: "Window Name"))
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Rename"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            self.delegate?.rename(self, to: field.stringValue)
        }
    }

    // MARK: Moving views (G9)

    /// The other windows that the selected view can move to, for the Move to
    /// Window submenu.
    public var moveTargets: [MoveTarget] {
        delegate?.moveTargets(for: self) ?? []
    }

    @objc public func moveViewToNewWindow(_ sender: Any?) {
        delegate?.moveSelectedView(in: self, .newWindow(topLeft: nil))
    }

    @objc public func moveViewToWindow(_ sender: Any?) {
        guard let target = MoveMenu.windowID(of: sender) else { return }
        delegate?.moveSelectedView(in: self, .window(target))
    }

    // MARK: Drops (G3, G5)

    func dragOperation(for info: any NSDraggingInfo) -> NSDragOperation {
        delegate?.dragOperation(for: info.draggingPasteboard, over: self) ?? []
    }

    func acceptDrop(_ info: any NSDraggingInfo) -> Bool {
        delegate?.acceptDrop(from: info.draggingPasteboard, on: self) ?? false
    }

    // MARK: Validation

    public func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        isEnabled(menuItem.action)
    }

    public func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        isEnabled(item.action)
    }

    /// Close View and the move commands need a selection (G9). Previous and
    /// Next View need a view to move to: any view when nothing is selected,
    /// or another view.
    func isEnabled(_ action: Selector?) -> Bool {
        let state = delegate?.windowState(for: self)
        let viewCount = state?.viewsInDisplayOrder.count ?? 0
        switch action {
        case LayoutCommand.closeView, LayoutCommand.moveViewToNewWindow, LayoutCommand.moveViewToWindow:
            return state?.selectedViewID != nil
        case LayoutCommand.selectPreviousView, LayoutCommand.selectNextView:
            return state?.selectedViewID == nil ? viewCount > 0 : viewCount > 1
        case LayoutCommand.toggleViewList, LayoutCommand.renameWindow:
            return state != nil
        default:
            return true
        }
    }
}

/// A container window that accepts dragged views (G3, G5).
///
/// AppKit sends drag destination messages to a window registered for a
/// dragged type when no view under the pointer accepts it. `NSWindow` does
/// not declare the protocol, so this subclass adopts it and forwards to its
/// controller.
@MainActor
final class ContainerWindow: NSWindow, NSDraggingDestination {
    weak var dropHandler: ContainerWindowController?

    func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        dropHandler?.dragOperation(for: sender) ?? []
    }

    func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        dropHandler?.dragOperation(for: sender) ?? []
    }

    func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        dropHandler?.acceptDrop(sender) ?? false
    }
}
