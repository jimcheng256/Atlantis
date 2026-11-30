import AppKit
import LayoutModel
import LayoutUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Toolbars hold their delegate weakly, so the app delegate owns the provider.
    private let toolbarProvider = MockToolbarProvider()
    private let controlPanelModel = ControlPanelModel(onResetDefaults: SpikeDefaults.reset)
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
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        openContainerWindow(.main)
        controlPanel.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    @objc func showControlPanel(_ sender: Any?) {
        controlPanel.showWindow(sender)
    }

    private func openContainerWindow(_ windowID: WindowID) {
        let controller = containerWindows[windowID]
            ?? ContainerWindowController(windowID: windowID, toolbarProvider: toolbarProvider)
        containerWindows[windowID] = controller
        controller.showWindow(nil)
        controlPanelModel.containerWindowIDs = containerWindows.keys.map(\.rawValue).sorted()
    }
}
