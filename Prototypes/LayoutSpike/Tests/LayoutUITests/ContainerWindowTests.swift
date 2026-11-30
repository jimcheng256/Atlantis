import AppKit
import LayoutModel
import LayoutUI
import Testing
@testable import LayoutSpike

@MainActor
struct ContainerWindowTests {
    init() {
        _ = NSApplication.shared
    }

    @Test("W2: a window opens at Lemuria's default size, saves its frame by window ID as it moves, and restores it")
    func framePersistence() throws {
        let windowID = uniqueWindowID()
        let defaults = LayoutDefaults()

        let controller = ContainerWindowController(windowID: windowID, toolbarProvider: nil, defaults: defaults)
        let window = try #require(controller.window)
        #expect(!controller.restoredFrame)
        #expect(window.contentRect(forFrameRect: window.frame).size == ContainerWindowController.defaultContentRect.size)
        #expect(window.frameAutosaveName.isEmpty, "AppKit's frame autosave is not used")

        window.setFrame(NSRect(x: 120, y: 140, width: 900, height: 700), display: false)
        #expect(defaults.windowFrame(named: windowID.rawValue) == window.frameDescriptor)

        let reopened = ContainerWindowController(windowID: windowID, toolbarProvider: nil, defaults: defaults)
        #expect(reopened.restoredFrame)
        #expect(try #require(reopened.window).frame == window.frame)
    }

    @Test("W3: the toolbar comes from the provider and uses the window ID")
    func toolbarFromProvider() throws {
        let windowID = uniqueWindowID()
        defer { removeAutosaveState(for: windowID) }
        let provider = MockToolbarProvider()

        let controller = ContainerWindowController(windowID: windowID, toolbarProvider: provider)
        let toolbar = try #require(controller.window?.toolbar)

        #expect(toolbar.identifier == windowID.rawValue)
        #expect(toolbar.autosavesConfiguration)
        #expect(toolbar.allowsUserCustomization)
        #expect(toolbar.items.map(\.itemIdentifier) == provider.toolbarDefaultItemIdentifiers(toolbar))
    }

    @Test("Mock toolbar items send layout commands through the responder chain")
    func toolbarItemsUseResponderChain() throws {
        let windowID = uniqueWindowID()
        defer { removeAutosaveState(for: windowID) }

        let controller = ContainerWindowController(windowID: windowID, toolbarProvider: MockToolbarProvider())
        let toolbar = try #require(controller.window?.toolbar)
        let commandItems = toolbar.items.filter { $0.action != nil }

        #expect(Set(commandItems.compactMap(\.action)) == [
            LayoutCommand.toggleViewList,
            LayoutCommand.selectPreviousView,
            LayoutCommand.selectNextView,
            LayoutCommand.closeView,
            LayoutCommand.renameWindow,
        ])
        #expect(commandItems.allSatisfy { $0.target == nil })
        #expect(commandItems.allSatisfy { $0.image != nil && !$0.label.isEmpty })
    }

    @Test("Container windows opt out of native window tabbing")
    func tabbingDisallowed() throws {
        let windowID = uniqueWindowID()
        defer { removeAutosaveState(for: windowID) }

        let controller = ContainerWindowController(windowID: windowID, toolbarProvider: nil)
        #expect(try #require(controller.window).tabbingMode == .disallowed)
    }
}
