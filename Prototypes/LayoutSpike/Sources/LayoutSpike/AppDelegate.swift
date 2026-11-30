import AppKit
import LayoutModel
import LayoutUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let session = SpikeSession(userDefaults: SpikeDefaults.shared)
    /// Toolbars hold their delegate weakly, so the app delegate owns the provider.
    private let toolbarProvider = MockToolbarProvider()
    /// Fills the View menu's Move to Window submenu.
    private var moveToWindowMenu: MoveMenu?
    private lazy var controlPanelModel = ControlPanelModel(session: session, onResetDefaults: SpikeDefaults.reset)
    private lazy var controlPanel = ControlPanelWindowController(model: controlPanelModel)
    /// Created after the session, so the session's observer prepares each
    /// view's content before the coordinator shows it.
    private lazy var coordinator = WindowCoordinator(
        store: session.store,
        toolbarProvider: toolbarProvider,
        content: { [session] in session.content.controller(for: $0) },
        viewInformation: { [session] in session.closeInformation(for: $0) }
    )

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Container windows host their own views, so turn off the system's
        // automatic window tabbing and its Window menu items.
        NSWindow.allowsAutomaticWindowTabbing = false
        let menus = MainMenu.make(appName: ProcessInfo.processInfo.processName)
        NSApp.mainMenu = menus.main
        NSApp.windowsMenu = menus.windows
        NSApp.servicesMenu = menus.services
        moveToWindowMenu = menus.moveToWindow
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidBecomeKey(_:)),
            name: NSWindow.didBecomeKeyNotification,
            object: nil
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = coordinator
        controlPanel.showWindow(nil)
        // `-openSampleViews YES` on the command line opens the sample views.
        if UserDefaults.standard.bool(forKey: "openSampleViews") {
            session.openSampleViews()
        }
        // `-importLemuriaLayout <plist>` imports an export of Atlantis's
        // defaults, as the control panel's Import Lemuria Layout does.
        if let path = UserDefaults.standard.string(forKey: "importLemuriaLayout") {
            controlPanelModel.importLemuriaLayout(from: URL(filePath: path))
        }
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
}
