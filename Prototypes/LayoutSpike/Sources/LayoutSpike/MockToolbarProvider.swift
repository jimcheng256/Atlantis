import AppKit
import LayoutModel
import LayoutUI

extension NSToolbarItem.Identifier {
    static let toggleViewList = Self("LayoutSpike.toggleViewList")
    static let previousView = Self("LayoutSpike.previousView")
    static let nextView = Self("LayoutSpike.nextView")
    static let closeView = Self("LayoutSpike.closeView")
    static let renameWindow = Self("LayoutSpike.renameWindow")
}

/// The mock toolbar for container windows (W3). It stands in for the toolbar
/// Atlantis's main controller supplies.
///
/// Items send layout commands with a `nil` target, so AppKit enables each one
/// only when something in the responder chain handles it. One delegate serves
/// every window's toolbar.
@MainActor
final class MockToolbarProvider: NSObject, ToolbarProviding, NSToolbarDelegate {
    private struct ItemSpec {
        let label: String
        let symbolName: String
        let action: Selector
    }

    private static let specs: [NSToolbarItem.Identifier: ItemSpec] = [
        .toggleViewList: ItemSpec(
            label: String(localized: "View List"),
            symbolName: "sidebar.left",
            action: LayoutCommand.toggleViewList
        ),
        .previousView: ItemSpec(
            label: String(localized: "Previous"),
            symbolName: "chevron.left",
            action: LayoutCommand.selectPreviousView
        ),
        .nextView: ItemSpec(
            label: String(localized: "Next"),
            symbolName: "chevron.right",
            action: LayoutCommand.selectNextView
        ),
        .closeView: ItemSpec(
            label: String(localized: "Close View"),
            symbolName: "xmark",
            action: LayoutCommand.closeView
        ),
        .renameWindow: ItemSpec(
            label: String(localized: "Rename"),
            symbolName: "pencil",
            action: LayoutCommand.renameWindow
        ),
    ]

    func makeToolbar(for windowID: WindowID) -> NSToolbar? {
        let toolbar = NSToolbar(identifier: windowID.rawValue)
        toolbar.delegate = self
        toolbar.allowsUserCustomization = true
        toolbar.autosavesConfiguration = true
        return toolbar
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleViewList, .sidebarTrackingSeparator, .previousView, .nextView, .flexibleSpace, .renameWindow, .closeView]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleViewList, .previousView, .nextView, .closeView, .renameWindow, .sidebarTrackingSeparator, .space, .flexibleSpace]
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let spec = Self.specs[itemIdentifier] else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = spec.label
        item.paletteLabel = spec.label
        item.toolTip = spec.label
        item.image = NSImage(systemSymbolName: spec.symbolName, accessibilityDescription: spec.label)
        item.isBordered = true
        item.action = spec.action
        return item
    }
}
