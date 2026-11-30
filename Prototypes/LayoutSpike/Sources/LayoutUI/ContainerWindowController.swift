import AppKit
import LayoutModel

/// Owns one container window: the window that hosts a display style and the
/// views assigned to it.
///
/// Stage 0 shows an empty state. Later stages give it a display controller and
/// connect it to the layout store.
@MainActor
public final class ContainerWindowController: NSWindowController {
    /// Lemuria's default content rect for a new window (W2).
    public static let defaultContentRect = NSRect(x: 200, y: 300, width: 800, height: 600)

    public let windowID: WindowID

    public init(windowID: WindowID, toolbarProvider: (any ToolbarProviding)?) {
        self.windowID = windowID

        let window = NSWindow(
            contentRect: Self.defaultContentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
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
        window.contentViewController = EmptyContainerViewController()
        // Setting the content view controller sizes the window to its view,
        // so restore the default frame before applying any autosaved one.
        window.setFrame(window.frameRect(forContentRect: Self.defaultContentRect), display: false)

        super.init(window: window)
        windowFrameAutosaveName = windowID.rawValue
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ContainerWindowController is created in code.")
    }
}
