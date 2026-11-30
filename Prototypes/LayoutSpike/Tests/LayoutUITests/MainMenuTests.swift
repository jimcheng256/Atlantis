import AppKit
import LayoutUI
import Testing
@testable import LayoutSpike

@MainActor
struct MainMenuTests {
    private let menus = MainMenu.make(appName: "LayoutSpike")

    @Test("The main menu has the standard App, File, Edit, View, and Window menus")
    func topLevelMenus() {
        #expect(menus.main.items.map(\.title) == ["LayoutSpike", "File", "Edit", "View", "Window"])
        #expect(menus.main.items.last?.submenu === menus.windows)
    }

    @Test("Layout commands appear in the menus with a nil target")
    func layoutCommands() {
        let items = allItems(in: menus.main)
        for command in [
            LayoutCommand.toggleViewList,
            LayoutCommand.selectPreviousView,
            LayoutCommand.selectNextView,
            LayoutCommand.closeView,
            LayoutCommand.renameWindow,
            LayoutCommand.selectNextActiveView,
            LayoutCommand.moveViewToNewWindow,
        ] {
            let matches = items.filter { $0.action == command }
            #expect(matches.count == 1, "\(command) should appear once")
            #expect(matches.first?.target == nil)
        }
    }

    @Test("G9: the View menu has Move to New Window and a Move to Window submenu filled by its delegate")
    func moveMenus() throws {
        let view = try #require(menus.main.items.first { $0.title == "View" }?.submenu)
        #expect(view.items.contains { $0.action == LayoutCommand.moveViewToNewWindow })
        let submenu = try #require(view.items.first { $0.title == "Move to Window" }?.submenu)
        #expect(submenu.delegate === menus.moveToWindow)
    }

    @Test("Enter Full Screen is left to AppKit, which adds it to the View menu")
    func noManualFullScreenItem() {
        let items = allItems(in: menus.main)
        #expect(!items.contains { $0.action == #selector(NSWindow.toggleFullScreen(_:)) })
    }

    @Test("Key equivalents are unique")
    func uniqueKeyEquivalents() {
        let shortcuts = allItems(in: menus.main)
            .filter { !$0.keyEquivalent.isEmpty }
            .map { "\($0.keyEquivalentModifierMask.rawValue)-\($0.keyEquivalent)" }
        #expect(shortcuts.count == Set(shortcuts).count)
    }

    private func allItems(in menu: NSMenu) -> [NSMenuItem] {
        menu.items.flatMap { item in [item] + (item.submenu.map(allItems(in:)) ?? []) }
    }
}
