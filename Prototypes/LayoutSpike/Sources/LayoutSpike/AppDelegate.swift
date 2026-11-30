import AppKit
import LayoutModel
import LayoutUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let session = SpikeSession(userDefaults: SpikeDefaults.shared)
    /// Toolbars hold their delegate weakly, so the app delegate owns the provider.
    private let toolbarProvider = MockToolbarProvider()
    private lazy var controlPanelModel = ControlPanelModel(session: session, onResetDefaults: SpikeDefaults.reset)
    private lazy var controlPanel = ControlPanelWindowController(model: controlPanelModel)
    private var containerWindows: [WindowID: ContainerWindowController] = [:]

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Container windows host their own views, so turn off the system's
        // automatic window tabbing and its Window menu items.
        NSWindow.allowsAutomaticWindowTabbing = false
        let menus = MainMenu.make(appName: ProcessInfo.processInfo.processName)
        NSApp.mainMenu = menus.main
        NSApp.windowsMenu = menus.windows
        NSApp.servicesMenu = menus.services
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidBecomeKey(_:)),
            name: NSWindow.didBecomeKeyNotification,
            object: nil
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Stage 4 replaces this fixed window with windows that follow the
        // store. Until then, making it key focuses lemuria_main's selection.
        openContainerWindow(.main)
        controlPanel.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        session.appActiveChanged(true)
    }

    func applicationDidResignActive(_ notification: Notification) {
        session.appActiveChanged(false)
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    // MARK: Commands

    @objc func showControlPanel(_ sender: Any?) {
        controlPanel.showWindow(sender)
    }

    /// V7. Atlantis calls this Unseen Activity.
    @objc func selectNextActiveView(_ sender: Any?) {
        session.store.selectNextActiveView()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == LayoutCommand.selectNextActiveView {
            return session.store.activeViewCount > 0
        }
        return true
    }

    // MARK: Helpers

    @objc private func windowDidBecomeKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        session.windowBecameKey(window)
    }

    private func openContainerWindow(_ windowID: WindowID) {
        let controller = containerWindows[windowID]
            ?? ContainerWindowController(windowID: windowID, toolbarProvider: toolbarProvider)
        containerWindows[windowID] = controller
        controller.showWindow(nil)
    }
}
