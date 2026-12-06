import AppKit
import XCTest
@testable import Atlantis

final class HotkeyPreferencesTests: XCTestCase {
    @MainActor
    func testPaneKeepsDelegateAliveForActionPicking() throws {
        let collection = HotkeyCollection()
        let event = HotkeyEvent()
        event.setKeyCombo(PTKeyCombo(keyCode: 12, modifiers: 256))
        collection.addEvent(event)
        let archive = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        weak var releasedDelegate: NSObject?

        try autoreleasepool {
            let pane = HotkeyPreferences(collection: collection, archiveURL: archive)
            let table = try XCTUnwrap(testPreferenceTable(in: pane.preferencePaneView()))
            let editor = try XCTUnwrap(table.dataSource as? EventEditor)
            releasedDelegate = try XCTUnwrap(editor.delegate() as? NSObject)
            editor.selectEvent(event)
            let item = NSMenuItem()
            item.representedObject = BaseAction.self
            editor.addAction(item)
            XCTAssertEqual(event.eventActions()?.count, 1)
            withExtendedLifetime(pane) {}
        }
        XCTAssertNil(releasedDelegate)
    }

    @MainActor
    func testKeyCaptureAddsOnlyValidCombinationsAndSelectsTheNewRow() throws {
        let collection = HotkeyCollection()
        let editor = EventEditor()
        editor.setDataRepresentation(collection)
        editor.setForEventType(HotkeyEvent())
        let delegate = HotkeyEditorDelegate(editor: editor, collection: collection)
        let panel = PTKeyComboPanel()
        panel.setKeyCombo(PTKeyCombo(keyCode: -1, modifiers: -1))
        delegate.keyComboPanelEnded(panel)
        XCTAssertEqual(collection.eventsCount(), 0)

        panel.setKeyCombo(PTKeyCombo(keyCode: 12, modifiers: 256))
        delegate.keyComboPanelEnded(panel)
        XCTAssertEqual(collection.eventsCount(), 1)
        let event = try XCTUnwrap(collection.events()?.first as? HotkeyEvent)
        XCTAssertTrue(event.eventIsEnabled())
        XCTAssertEqual(testPreferenceTable(in: editor.editorView())?.selectedRow, 0)

        let action = BaseAction()
        delegate.newActionPicked(action, context: Unmanaged.passUnretained(event).toOpaque())
        XCTAssertTrue(event.eventActions()?.first as AnyObject === action)
    }

    @MainActor
    func testAddHotkeySheetCanCancelAndConfirm() throws {
        let collection = HotkeyCollection()
        let archive = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let pane = HotkeyPreferences(collection: collection, archiveURL: archive)
        defer { withExtendedLifetime(pane) {} }
        let view = try XCTUnwrap(pane.preferencePaneView())
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let editor = try XCTUnwrap(table.dataSource as? EventEditor)
        let panel = try XCTUnwrap(PTKeyComboPanel.sharedPanel() as? PTKeyComboPanel)
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFront(nil)
        defer { window.close() }

        editor.addEvent(nil)
        XCTAssertTrue(try XCTUnwrap(window.attachedSheet) === panel.window)
        panel.setKeyCombo(PTKeyCombo(keyCode: 12, modifiers: 256))
        panel.cancel(nil)
        XCTAssertEqual(collection.eventsCount(), 0)

        editor.addEvent(nil)
        XCTAssertTrue(try XCTUnwrap(window.attachedSheet) === panel.window)
        panel.setKeyCombo(PTKeyCombo(keyCode: 13, modifiers: 256))
        panel.ok(nil)
        let event = try XCTUnwrap(collection.events()?.first as? HotkeyEvent)
        XCTAssertEqual(collection.eventsCount(), 1)
        XCTAssertEqual(event.keyCombo().keyCode(), 13)
        XCTAssertEqual(event.keyCombo().modifiers(), 256)
        XCTAssertEqual(table.selectedRow, 0)

        do {
            let getter = try XCTUnwrap(class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.keyWindow)))
            let fixtureKeyWindow: @convention(block) (NSApplication) -> NSWindow? = { _ in window }
            let replacement = imp_implementationWithBlock(fixtureKeyWindow)
            let original = method_setImplementation(getter, replacement)
            defer {
                method_setImplementation(getter, original)
                imp_removeBlock(replacement)
            }
            event.eventEditNameHook()
        }
        let editSheet = try XCTUnwrap(window.attachedSheet)
        XCTAssertTrue(editSheet === panel.window)
        panel.setKeyCombo(PTKeyCombo(keyCode: 14, modifiers: 256))
        panel.ok(nil)
        XCTAssertEqual(collection.eventsCount(), 1)
        XCTAssertEqual(event.keyCombo().keyCode(), 14)
    }

    @MainActor
    func testClosingHotkeySheetParentReleasesItsDelegate() throws {
        let collection = HotkeyCollection()
        let archive = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let panel = try XCTUnwrap(PTKeyComboPanel.sharedPanel() as? PTKeyComboPanel)
        weak var releasedDelegate: HotkeyEditorDelegate?

        try autoreleasepool {
            let pane = HotkeyPreferences(collection: collection, archiveURL: archive)
            let view = try XCTUnwrap(pane.preferencePaneView())
            let editor = try XCTUnwrap(testPreferenceTable(in: view)?.dataSource as? EventEditor)
            releasedDelegate = try XCTUnwrap(editor.delegate() as? HotkeyEditorDelegate)
            let window = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable],
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            window.makeKeyAndOrderFront(nil)

            editor.addEvent(nil)
            XCTAssertTrue(try XCTUnwrap(window.attachedSheet) === panel.window)
            panel.setKeyCombo(PTKeyCombo(keyCode: 12, modifiers: 256))
            window.close()
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            XCTAssertNil(window.attachedSheet)
            withExtendedLifetime(pane) {}
        }

        XCTAssertEqual(collection.eventsCount(), 0)
        XCTAssertNil(releasedDelegate)
    }

    @MainActor
    func testCommitRoundTripsLegacyArchive() throws {
        let collection = HotkeyCollection()
        let editor = EventEditor()
        editor.setDataRepresentation(collection)
        editor.setForEventType(HotkeyEvent())
        let delegate = HotkeyEditorDelegate(editor: editor, collection: collection)
        delegate.addKey(PTKeyCombo(keyCode: 12, modifiers: 256))

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("hotkeys.akb")
        let pane = HotkeyPreferences(collection: collection, archiveURL: url)
        pane.preferencePaneCommit()

        let decoder = try NSKeyedUnarchiver(forReadingFrom: Data(contentsOf: url))
        decoder.requiresSecureCoding = false
        let decoded = try XCTUnwrap(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? HotkeyCollection)
        decoder.finishDecoding()
        // The launch reader accepts what the pane writes.
        XCTAssertNotNil(RDAtlantisReadArchive(url.path, HotkeyCollection.self) as? HotkeyCollection)
        let event = try XCTUnwrap(decoded.events()?.first as? HotkeyEvent)
        XCTAssertEqual(event.keyCombo().keyCode(), 12)
        XCTAssertEqual(event.keyCombo().modifiers(), 256)
    }
}

@MainActor
func testPreferenceTable(in view: NSView) -> NSTableView? {
    if let table = view as? NSTableView { return table }
    return view.subviews.lazy.compactMap { testPreferenceTable(in: $0) }.first
}
