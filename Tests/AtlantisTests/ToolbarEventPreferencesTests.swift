import AppKit
import XCTest
@testable import Atlantis

final class ToolbarEventPreferencesTests: XCTestCase {
    @MainActor
    func testPaneKeepsDelegateAliveForActionAndConditionPicking() throws {
        let collection = ToolbarCollection()
        weak var releasedDelegate: NSObject?

        try autoreleasepool {
            let pane = ToolbarEventPreferences(collection: collection, save: {})
            let table = try XCTUnwrap(testPreferenceTable(in: pane.preferencePaneView()))
            let editor = try XCTUnwrap(table.dataSource as? EventEditor)
            releasedDelegate = try XCTUnwrap(editor.delegate() as? NSObject)
            editor.addEvent(nil)
            let event = try XCTUnwrap(collection.events()?.first as? ToolbarUserEvent)
            let action = NSMenuItem()
            action.representedObject = BaseAction.self
            editor.addAction(action)
            let condition = NSMenuItem()
            condition.representedObject = BaseCondition.self
            editor.addCondition(condition)
            XCTAssertEqual(event.eventActions()?.count, 1)
            XCTAssertEqual(event.eventConditions()?.count, 1)
            withExtendedLifetime(pane) {}
        }
        XCTAssertNil(releasedDelegate)
    }

    @MainActor
    func testNewEventUsesSharedCollectionAndAndsConditions() throws {
        let collection = ToolbarCollection()
        let editor = EventEditor()
        editor.setDataRepresentation(collection)
        editor.setForEventType(ToolbarUserEvent())
        let delegate = ToolbarEventEditorDelegate(editor: editor, collection: collection)
        delegate.addEvent()
        XCTAssertEqual(collection.eventsCount(), 1)
        let first = try XCTUnwrap(collection.events()?.first as? ToolbarUserEvent)
        XCTAssertTrue(first.eventConditionsAnded())
        XCTAssertEqual(testPreferenceTable(in: editor.editorView())?.selectedRow, 0)

        delegate.addEvent()
        let second = try XCTUnwrap(collection.events()?.last as? ToolbarUserEvent)
        let context = Unmanaged.passUnretained(first).toOpaque()
        let action = BaseAction()
        let condition = BaseCondition()
        delegate.newActionPicked(action, context: context)
        delegate.newConditionPicked(condition, context: context)
        XCTAssertTrue(first.eventActions()?.first as AnyObject === action)
        XCTAssertTrue(first.eventConditions()?.first as AnyObject === condition)
        XCTAssertTrue(second.eventActions()?.isEmpty ?? false)
        XCTAssertTrue(second.eventConditions()?.isEmpty ?? false)
    }

    @MainActor
    func testConditionsTabReturnsAfterSwitchingEventTypes() throws {
        let collection = EventCollection()
        let supported = ToolbarUserEvent()
        let unsupported = HotkeyEvent()
        collection.addEvent(supported)
        collection.addEvent(unsupported)
        let editor = EventEditor()
        editor.setDataRepresentation(collection)
        let content = try XCTUnwrap(editor.editorView())
        let window = NSWindow(contentRect: content.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = content
        window.orderFront(nil)
        defer { window.close() }

        func findTabs(in view: NSView) -> NSTabView? {
            if let tabs = view as? NSTabView { return tabs }
            return view.subviews.lazy.compactMap { findTabs(in: $0) }.first
        }
        let tabs = try XCTUnwrap(findTabs(in: content))
        let conditions = try XCTUnwrap(tabs.tabViewItems.first { $0.identifier as? String == "eventConds" })

        editor.setForEventType(unsupported)
        XCTAssertFalse(tabs.tabViewItems.contains(conditions))
        XCTAssertEqual(tabs.tabViewType, .noTabsNoBorder)
        editor.setForEventType(supported)
        XCTAssertTrue(tabs.tabViewItems.contains(conditions))
        XCTAssertEqual(tabs.tabViewType, .topTabsBezelBorder)

        editor.selectEvent(unsupported)
        XCTAssertFalse(tabs.tabViewItems.contains(conditions))
        XCTAssertEqual(tabs.tabViewType, .noTabsNoBorder)
        editor.selectEvent(supported)
        XCTAssertTrue(tabs.tabViewItems.contains(conditions))
        XCTAssertEqual(tabs.tabViewType, .topTabsBezelBorder)
    }

    @MainActor
    func testReorderingKeepsTheMovedEventSelected() throws {
        let collection = ToolbarCollection()
        let first = ToolbarUserEvent()
        let second = ToolbarUserEvent()
        collection.addEvent(first)
        collection.addEvent(second)
        let editor = EventEditor()
        editor.setDataRepresentation(collection)
        let view = try XCTUnwrap(editor.editorView())
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFront(nil)
        defer { window.close() }

        editor.selectEvent(first)
        editor.selectEvent(ToolbarUserEvent())
        XCTAssertEqual(table.selectedRow, 0)
        editor.moveEventUp(nil)
        XCTAssertEqual(table.selectedRow, 0)
        XCTAssertTrue(collection.events()?.first as AnyObject === first)
        editor.moveEventDown(nil)
        XCTAssertEqual(table.selectedRow, 1)
        XCTAssertTrue(collection.events()?.last as AnyObject === first)
        editor.moveEventDown(nil)
        XCTAssertEqual(table.selectedRow, 1)
        XCTAssertTrue(collection.events()?.last as AnyObject === first)
        editor.moveEventUp(nil)
        XCTAssertEqual(table.selectedRow, 0)
        XCTAssertTrue(collection.events()?.first as AnyObject === first)
    }

    @MainActor
    func testCommitCallsSaveAndUsesLegacyArchive() throws {
        let collection = ToolbarCollection()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("toolbarEvents.atb")
        let editor = EventEditor()
        editor.setDataRepresentation(collection)
        editor.setForEventType(ToolbarUserEvent())
        ToolbarEventEditorDelegate(editor: editor, collection: collection).addEvent()
        var saves = 0
        let pane = ToolbarEventPreferences(collection: collection) {
            saves += 1
            XCTAssertTrue(RDAtlantisWriteArchive(collection, url.path))
        }
        pane.preferencePaneCommit()

        let decoder = try NSKeyedUnarchiver(forReadingFrom: Data(contentsOf: url))
        decoder.requiresSecureCoding = false
        let decoded = try XCTUnwrap(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? ToolbarCollection)
        decoder.finishDecoding()
        XCTAssertEqual(saves, 1)
        let event = try XCTUnwrap(decoded.events()?.first as? ToolbarUserEvent)
        XCTAssertTrue(event.eventConditionsAnded())
    }

    /// Drives the icon picker with a stubbed open panel: a valid image
    /// replaces the icon, and a non-image file keeps it and the directory.
    @MainActor
    func testIconPickerKeepsTheIconWhenTheFileIsNotAnImage() throws {
        try XCTSkipUnless(RDAtlantisHasProfile() && ProcessInfo.processInfo.environment["ATLANTIS_SMOKE_PROFILE"] != nil,
                          "Run with Tests/Smoke/run.py and a disposable profile")
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let imageDirectory = root.appendingPathComponent("images")
        let textDirectory = root.appendingPathComponent("text")
        try fileManager.createDirectory(at: imageDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: textDirectory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }

        let imageURL = imageDirectory.appendingPathComponent("icon.png")
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4,
                                                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                    isPlanar: false, colorSpaceName: .deviceRGB,
                                                    bytesPerRow: 0, bitsPerPixel: 0))
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: imageURL)
        let textURL = textDirectory.appendingPathComponent("notes.png")
        try Data("not an image".utf8).write(to: textURL)

        let defaults = RDAtlantisDefaults()
        let previousPath = defaults.object(forKey: "atlantis.image.path")
        defer { defaults.set(previousPath, forKey: "atlantis.image.path") }

        // Stub both the current and the deprecated panel calls, so the test
        // characterizes either implementation.
        var selected = imageURL
        let stubs: [(String, Any)] = [
            ("runModal", { (_: AnyObject) -> Int in NSApplication.ModalResponse.OK.rawValue }
                as @convention(block) (AnyObject) -> Int),
            ("runModalForDirectory:file:", { (_: AnyObject, _: AnyObject?, _: AnyObject?) -> Int in
                NSApplication.ModalResponse.OK.rawValue }
                as @convention(block) (AnyObject, AnyObject?, AnyObject?) -> Int),
            ("URL", { (_: AnyObject) -> NSURL in selected as NSURL } as @convention(block) (AnyObject) -> NSURL),
            ("filename", { (_: AnyObject) -> NSString in selected.path as NSString }
                as @convention(block) (AnyObject) -> NSString),
            ("directory", { (_: AnyObject) -> NSString in selected.deletingLastPathComponent().path as NSString }
                as @convention(block) (AnyObject) -> NSString),
        ]
        var restore: [(Method, IMP, IMP)] = []
        defer {
            for (method, previous, replacement) in restore {
                method_setImplementation(method, previous)
                imp_removeBlock(replacement)
            }
        }
        for (name, block) in stubs {
            let method = try XCTUnwrap(class_getInstanceMethod(NSOpenPanel.self, NSSelectorFromString(name)))
            let replacement = imp_implementationWithBlock(block)
            restore.append((method, method_setImplementation(method, replacement), replacement))
        }

        let event = ToolbarUserEvent()
        event.eventEditExtraDataHook("eventIcon")
        let icon = try XCTUnwrap(event.eventExtraData("eventIcon") as? NSImage)
        XCTAssertTrue(icon.isValid)
        XCTAssertEqual(defaults.string(forKey: "atlantis.image.path"), imageDirectory.path)

        selected = textURL
        event.eventEditExtraDataHook("eventIcon")
        XCTAssertTrue(event.eventExtraData("eventIcon") as AnyObject === icon)
        XCTAssertEqual(defaults.string(forKey: "atlantis.image.path"), imageDirectory.path)
    }
}
