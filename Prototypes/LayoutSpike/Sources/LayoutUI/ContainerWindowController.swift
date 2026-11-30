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
}

/// Owns one container window: the window that hosts a display style and the
/// views assigned to it.
@MainActor
public final class ContainerWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation,
    NSToolbarItemValidation, LayoutCommandHandling
{
    /// Lemuria's default content rect for a new window (W2).
    public static let defaultContentRect = NSRect(x: 200, y: 300, width: 800, height: 600)

    public let windowID: WindowID
    public weak var delegate: (any ContainerWindowControllerDelegate)?
    public private(set) var display: (any DisplayController)?
    /// Set while the store closes the window, so the close is not routed back
    /// to the store as a request.
    private var isClosingFromStore = false

    /// - Parameter display: The display style's controller, or `nil` for an
    ///   empty window.
    public init(windowID: WindowID, toolbarProvider: (any ToolbarProviding)?, display: (any DisplayController)? = nil) {
        self.windowID = windowID
        self.display = display

        let window = NSWindow(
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
        // so restore the default frame before applying any autosaved one.
        window.setFrame(window.frameRect(forContentRect: Self.defaultContentRect), display: false)

        super.init(window: window)
        window.delegate = self
        windowFrameAutosaveName = AutosaveNames.frame(windowID)
        // The window now has its final frame, so the display can restore its
        // own autosaved layout.
        display?.beginAutosaving()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ContainerWindowController is created in code.")
    }

    /// Replaces the display, as when the style changes (D4), keeping the
    /// window's frame. Setting a content view controller resizes the window
    /// to its view, so the frame is restored afterward, before the new
    /// display restores its own layout.
    public func replaceDisplay(_ newDisplay: any DisplayController) {
        guard let window else { return }
        // Both sidebar styles use the same autosave names. The old split
        // view may still have a save pending, which would overwrite the new
        // display's restored layout.
        display?.endAutosaving()
        let frame = window.frame
        display = newDisplay
        window.contentViewController = newDisplay
        window.setFrame(frame, display: true)
        newDisplay.beginAutosaving()
    }

    /// Closes the window because the store closed it (W5, W6).
    public func closeFromStore() {
        isClosingFromStore = true
        close()
        isClosingFromStore = false
    }

    // MARK: Window delegate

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

    // MARK: Validation

    public func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        isEnabled(menuItem.action)
    }

    public func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        isEnabled(item.action)
    }

    /// Close View needs a selection. Previous and Next View need a view to
    /// move to: any view when nothing is selected, or another view.
    func isEnabled(_ action: Selector?) -> Bool {
        let state = delegate?.windowState(for: self)
        let viewCount = state?.viewsInDisplayOrder.count ?? 0
        switch action {
        case LayoutCommand.closeView:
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
