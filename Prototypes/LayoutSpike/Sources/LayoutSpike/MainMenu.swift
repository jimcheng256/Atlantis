import AppKit
import LayoutUI

/// Builds the standard main menu in code, because the executable has no
/// storyboard or nib.
@MainActor
enum MainMenu {
    struct Menus {
        let main: NSMenu
        let windows: NSMenu
        let services: NSMenu
        /// Fills the View menu's Move to Window submenu. The owner keeps it,
        /// because menus hold their delegates weakly.
        let moveToWindow: MoveMenu
    }

    static func make(appName: String) -> Menus {
        let services = NSMenu(title: String(localized: "Services"))
        let windows = windowMenu()
        let moveToWindow = MoveMenu.forResponderChain()

        let main = NSMenu(title: "Main Menu")
        for submenu in [appMenu(appName: appName, services: services), fileMenu(), editMenu(), viewMenu(moveToWindow: moveToWindow), windows] {
            let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
            item.submenu = submenu
            main.addItem(item)
        }
        return Menus(main: main, windows: windows, services: services, moveToWindow: moveToWindow)
    }

    private static func appMenu(appName: String, services: NSMenu) -> NSMenu {
        let menu = NSMenu(title: appName)
        menu.addItem(
            withTitle: String(localized: "About \(appName)"),
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        menu.addItem(.separator())
        let servicesItem = menu.addItem(withTitle: services.title, action: nil, keyEquivalent: "")
        servicesItem.submenu = services
        menu.addItem(.separator())
        menu.addItem(
            withTitle: String(localized: "Hide \(appName)"),
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        menu.addItem(
            withTitle: String(localized: "Hide Others"),
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        ).keyEquivalentModifierMask = [.command, .option]
        menu.addItem(
            withTitle: String(localized: "Show All"),
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        menu.addItem(.separator())
        menu.addItem(
            withTitle: String(localized: "Quit \(appName)"),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        return menu
    }

    private static func fileMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "File"))
        // Matches tabbed apps such as Terminal and Safari: Command-W closes
        // the selected view and Shift-Command-W closes the whole window.
        menu.addItem(withTitle: String(localized: "Close View"), action: LayoutCommand.closeView, keyEquivalent: "w")
        menu.addItem(
            withTitle: String(localized: "Close Window"),
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "W"
        )
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Edit"))
        menu.addItem(withTitle: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        menu.addItem(withTitle: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: String(localized: "Delete"), action: #selector(NSText.delete(_:)), keyEquivalent: "")
        menu.addItem(
            withTitle: String(localized: "Select All"),
            action: #selector(NSText.selectAll(_:)),
            keyEquivalent: "a"
        )
        return menu
    }

    private static func viewMenu(moveToWindow: MoveMenu) -> NSMenu {
        let menu = NSMenu(title: String(localized: "View"))
        menu.addItem(
            withTitle: String(localized: "Show Toolbar"),
            action: #selector(NSWindow.toggleToolbarShown(_:)),
            keyEquivalent: "t"
        ).keyEquivalentModifierMask = [.command, .option]
        menu.addItem(
            withTitle: String(localized: "Customize Toolbar…"),
            action: #selector(NSWindow.runToolbarCustomizationPalette(_:)),
            keyEquivalent: ""
        )
        menu.addItem(.separator())
        menu.addItem(
            withTitle: String(localized: "Toggle View List"),
            action: LayoutCommand.toggleViewList,
            keyEquivalent: "s"
        ).keyEquivalentModifierMask = [.command, .control]
        menu.addItem(
            withTitle: String(localized: "Previous View"),
            action: LayoutCommand.selectPreviousView,
            keyEquivalent: "{"
        )
        menu.addItem(
            withTitle: String(localized: "Next View"),
            action: LayoutCommand.selectNextView,
            keyEquivalent: "}"
        )
        // G9: the keyboard and VoiceOver path for detaching and reattaching
        // views.
        menu.addItem(.separator())
        menu.addItem(
            withTitle: String(localized: "Move to New Window"),
            action: LayoutCommand.moveViewToNewWindow,
            keyEquivalent: ""
        )
        let moveItem = menu.addItem(withTitle: String(localized: "Move to Window"), action: nil, keyEquivalent: "")
        moveItem.submenu = moveToWindow.makeMenu()
        // AppKit adds Enter Full Screen to the View menu itself. Adding it here
        // would show it twice.
        return menu
    }

    private static func windowMenu() -> NSMenu {
        let menu = NSMenu(title: String(localized: "Window"))
        menu.addItem(
            withTitle: String(localized: "Minimize"),
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        menu.addItem(withTitle: String(localized: "Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Rename Window…"), action: LayoutCommand.renameWindow, keyEquivalent: "")
        // Atlantis's Window menu calls this Unseen Activity (V7).
        menu.addItem(
            withTitle: String(localized: "Select Next Active View"),
            action: LayoutCommand.selectNextActiveView,
            keyEquivalent: ""
        )
        menu.addItem(
            withTitle: String(localized: "Control Panel"),
            action: #selector(AppDelegate.showControlPanel(_:)),
            keyEquivalent: "0"
        ).keyEquivalentModifierMask = [.command, .option]
        menu.addItem(.separator())
        menu.addItem(
            withTitle: String(localized: "Bring All to Front"),
            action: #selector(NSApplication.arrangeInFront(_:)),
            keyEquivalent: ""
        )
        return menu
    }
}
