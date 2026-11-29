import AppKit
import XCTest
@testable import Atlantis

final class AddressBookTests: XCTestCase {
    @MainActor
    func testOpeningEmptyWorldXMLPresentsAnAlertAndAllowsAnotherImport() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let empty = directory.appendingPathComponent("empty.axworld")
        try Data().write(to: empty)
        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let dismissAlert = Timer(timeInterval: 0.05, repeats: false) { _ in
            MainActor.assumeIsolated {
                let alertWindow = NSApp.modalWindow
                XCTAssertNotNil(alertWindow)
                NSApp.stopModal()
            }
        }
        RunLoop.main.add(dismissAlert, forMode: .modalPanel)
        defer { dismissAlert.invalidate() }
        XCTAssertEqual((controller as NSApplicationDelegate).application?(NSApp, openFile: empty.path), false)
        XCTAssertFalse(dismissAlert.isValid, "The invalid file should open a modal alert")

        let archives = directory.appendingPathComponent("worlds")
        let collection = try XCTUnwrap(WorldCollection(worldDirectory: archives.path))
        XCTAssertNil(collection.importWorldXML(empty.path))
        XCTAssertEqual(collection.count(), 0)

        let valid = directory.appendingPathComponent("valid.axworld")
        try Data("<world><name>Import fixture</name><host>localhost</host><port>12345</port></world>".utf8)
            .write(to: valid)
        XCTAssertNotNil(collection.importWorldXML(valid.path))
        XCTAssertEqual(collection.count(), 1)
    }

    @MainActor
    func testMalformedWorldFieldsAndEmptyTagLeaveCollectionUnchanged() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let collection = try XCTUnwrap(WorldCollection(worldDirectory: directory.appendingPathComponent("worlds").path))
        let document = directory.appendingPathComponent("fixture.axworld")
        let fields = "<name>Fixture</name><host>localhost</host>"
        let valid = "<world>\(fields)<port>12345</port></world>"
        let malformed = [
            "<>",
            "<world>\(fields)<port><nested>12345</nested></port></world>",
            "<world>\(fields)<port>12345</port><linetype><nested>mud</nested></linetype></world>",
            "<world>\(fields)<port>12345</port><guest>text</guest></world>",
        ]
        for xml in malformed {
            try Data(xml.utf8).write(to: document)
            XCTAssertNil(collection.importWorldXML(document.path), xml)
            XCTAssertEqual(collection.count(), 0, xml)
        }
        try Data(valid.utf8).write(to: document)
        XCTAssertNotNil(collection.importWorldXML(document.path))
        XCTAssertEqual(collection.count(), 1)
    }

    @MainActor
    func testRejectsMalformedLegacyWrappersAndShortcuts() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let document = directory.appendingPathComponent("fixture.atlantis")
        let delegate = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let malformed = [
            "<doctype world>text</doctype world>",
            "<doctype world>",
            "<shortcut>text</shortcut>",
            "<shortcut><world><nested>bad</nested></world></shortcut>",
            "<shortcut><world>missing</world><character><nested>bad</nested></character></shortcut>",
        ]
        for xml in malformed {
            try Data(xml.utf8).write(to: document)
            XCTAssertEqual((delegate as NSApplicationDelegate).application?(NSApp, openFile: document.path), false, xml)
        }
    }

    @MainActor
    func testWorldArchiveDestinationFailureShowsSaveAlertAndAllowsRetry() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let document = directory.appendingPathComponent("fixture.axworld")
        let name = "Import \(UUID().uuidString)"
        try Data("<world><name>\(name)</name><host>localhost</host><port>12345</port></world>".utf8).write(to: document)
        let blocked = directory.appendingPathComponent("worlds")
        try FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: blocked.path)

        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let delegate = controller as NSApplicationDelegate
        let collection = try XCTUnwrap(controller.worlds())
        let originalDirectory = try XCTUnwrap(collection.value(forKey: "worldDirectory") as? String)
        collection.setValue(blocked.path, forKey: "worldDirectory")
        defer { collection.setValue(originalDirectory, forKey: "worldDirectory") }

        let dismissAlert = Timer(timeInterval: 0.05, repeats: false) { _ in
            MainActor.assumeIsolated {
                @MainActor func containsSaveTitle(_ view: NSView) -> Bool {
                    if (view as? NSTextField)?.stringValue == "Couldn’t Save Imported World" {
                        return true
                    }
                    return view.subviews.contains(where: containsSaveTitle)
                }
                XCTAssertTrue(NSApp.modalWindow?.contentView.map(containsSaveTitle) == true)
                NSApp.stopModal()
            }
        }
        RunLoop.main.add(dismissAlert, forMode: .modalPanel)
        defer { dismissAlert.invalidate() }
        XCTAssertEqual(delegate.application?(NSApp, openFile: document.path), false)
        XCTAssertFalse(dismissAlert.isValid)
        XCTAssertNil(collection.world(forName: name))

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: blocked.path)
        XCTAssertEqual(delegate.application?(NSApp, openFile: document.path), true)
        let imported = try XCTUnwrap(collection.world(forName: name))
        defer { collection.removeWorld(imported) }
        let archive = blocked.appendingPathComponent(try XCTUnwrap(imported.uuid())).appendingPathExtension("awd")
        XCTAssertTrue(FileManager.default.fileExists(atPath: archive.path))
        let reopened = try XCTUnwrap(WorldCollection(worldDirectory: blocked.path))
        reopened.loadAllWorlds()
        XCTAssertNotNil(reopened.world(forName: name))
    }

    @MainActor
    func testOpeningMultipleFilesReportsOneReplyAndKeepsSuccessfulImports() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let delegate = controller as NSApplicationDelegate
        let collection = try XCTUnwrap(controller.worlds())
        let originalDirectory = try XCTUnwrap(collection.value(forKey: "worldDirectory") as? String)
        collection.setValue(directory.appendingPathComponent("worlds").path, forKey: "worldDirectory")
        defer { collection.setValue(originalDirectory, forKey: "worldDirectory") }
        let names = (0..<4).map { _ in "Batch fixture \(UUID().uuidString)" }
        defer {
            for name in names {
                if let world = collection.world(forName: name) {
                    collection.removeWorld(world)
                }
            }
        }
        let valid = try names.map { name in
            let path = directory.appendingPathComponent(name).appendingPathExtension("axworld")
            try Data("<world><name>\(name)</name><host>localhost</host><port>12345</port></world>".utf8).write(to: path)
            return path.path
        }
        let invalid = directory.appendingPathComponent("invalid.atlantis")
        try Data("<shortcut>text</shortcut>".utf8).write(to: invalid)

        var replies: [UInt] = []
        let method = try XCTUnwrap(class_getInstanceMethod(
            type(of: NSApp!), #selector(NSApplication.reply(toOpenOrPrint:))))
        let captureReply: @convention(block) (NSApplication, UInt) -> Void = { _, reply in
            replies.append(reply)
        }
        let replacement = imp_implementationWithBlock(captureReply)
        let original = method_setImplementation(method, replacement)
        defer {
            method_setImplementation(method, original)
            imp_removeBlock(replacement)
        }

        let initialCount = collection.count()
        delegate.application?(NSApp, openFiles: [valid[0], valid[1]])
        XCTAssertEqual(replies, [NSApplication.DelegateReply.success.rawValue])
        XCTAssertEqual(collection.count(), initialCount + 2)

        replies.removeAll()
        delegate.application?(NSApp, openFiles: [invalid.path, invalid.path])
        XCTAssertEqual(replies, [NSApplication.DelegateReply.failure.rawValue])
        XCTAssertEqual(collection.count(), initialCount + 2)

        replies.removeAll()
        delegate.application?(NSApp, openFiles: [invalid.path, valid[2], invalid.path, valid[3]])
        XCTAssertEqual(replies, [NSApplication.DelegateReply.failure.rawValue])
        XCTAssertEqual(collection.count(), initialCount + 4)
        for name in names {
            XCTAssertNotNil(collection.world(forName: name))
        }
    }

    @MainActor
    func testOutlineDisplaysWorldsAndTheirCharacters() throws {
        try withAddressBook { _, _, outline, _ in
            let dataSource = try XCTUnwrap(outline.dataSource)
            let column = try XCTUnwrap(outline.tableColumns.first { $0.identifier.rawValue == "worldName" })
            XCTAssertEqual(outline.numberOfRows, 1)
            let worldItem = try XCTUnwrap(outline.item(atRow: 0) as AnyObject?)
            XCTAssertEqual(dataSource.outlineView?(outline, objectValueFor: column, byItem: worldItem) as? String, "Outline fixture")

            outline.expandItem(worldItem)
            XCTAssertEqual(outline.numberOfRows, 2)
            let characterItem = try XCTUnwrap(outline.item(atRow: 1) as AnyObject?)
            XCTAssertTrue(outline.parent(forItem: characterItem) as AnyObject? === worldItem)
            XCTAssertEqual(dataSource.outlineView?(outline, objectValueFor: column, byItem: characterItem) as? String, "Test Character")
            outline.collapseItem(worldItem)
            XCTAssertEqual(outline.numberOfRows, 1)
        }
    }

    @MainActor
    func testEditorTabRestorationChecksTheDestinationTabs() throws {
        try withAddressBook { _, content, outline, world in
            let configuration = try XCTUnwrap(findSubview(NSTabView.self, in: content))
            let worldID = try XCTUnwrap(world.uuid())
            let characterID = try XCTUnwrap(world.uuid(forCharacter: "Test Character"))
            let worldPage = try XCTUnwrap(configuration.tabViewItems.first { $0.identifier as? String == worldID })
            let characterPage = try XCTUnwrap(configuration.tabViewItems.first { $0.identifier as? String == characterID })
            let worldTabs = try XCTUnwrap(worldPage.view as? NSTabView)
            let characterTabs = try XCTUnwrap(characterPage.view as? NSTabView)
            let worldItem = try XCTUnwrap(outline.item(atRow: 0))

            outline.expandItem(worldItem)
            outline.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            worldTabs.selectTabViewItem(at: 1)
            outline.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
            XCTAssertTrue(configuration.selectedTabViewItem === characterPage)
            XCTAssertTrue(characterTabs.selectedTabViewItem === characterTabs.tabViewItem(at: 1))

            outline.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            let extra = NSTabViewItem(identifier: "Test-only extra tab")
            worldTabs.addTabViewItem(extra)
            defer { worldTabs.removeTabViewItem(extra) }
            XCTAssertGreaterThanOrEqual(worldTabs.tabViewItems.count - 1, characterTabs.tabViewItems.count)
            worldTabs.selectTabViewItem(extra)
            characterTabs.selectTabViewItem(at: 0)
            outline.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
            XCTAssertTrue(configuration.selectedTabViewItem === characterPage)
            XCTAssertTrue(characterTabs.selectedTabViewItem === characterTabs.tabViewItem(at: 0))
        }
    }

    @MainActor
    func testAddingAndFocusingSelectsTheRequestedRecord() throws {
        try withAddressBook { book, _, outline, world in
            let dataSource = try XCTUnwrap(outline.dataSource)
            let column = try XCTUnwrap(outline.tableColumns.first { $0.identifier.rawValue == "worldName" })
            book.addWorld(nil)
            let addedWorld = try XCTUnwrap(outline.item(atRow: outline.selectedRow) as AnyObject?)
            XCTAssertEqual(dataSource.outlineView?(outline, objectValueFor: column, byItem: addedWorld) as? String, "<world01>")

            book.addCharacter(nil)
            let addedCharacter = try XCTUnwrap(outline.item(atRow: outline.selectedRow) as AnyObject?)
            XCTAssertTrue(outline.parent(forItem: addedCharacter) as AnyObject? === addedWorld)
            XCTAssertEqual(dataSource.outlineView?(outline, objectValueFor: column, byItem: addedCharacter) as? String, "<character01>")

            book.focusWorld(world, forCharacter: "Test Character")
            let focused = try XCTUnwrap(outline.item(atRow: outline.selectedRow))
            XCTAssertEqual(dataSource.outlineView?(outline, objectValueFor: column, byItem: focused) as? String, "Test Character")
        }
    }

    @MainActor
    func testConnectionColumnAndNewCharacterEditorTab() throws {
        try withAddressBook { book, content, outline, world in
            XCTAssertEqual(outline.tableColumns.first?.identifier.rawValue, "worldConnected")
            let configuration = try XCTUnwrap(findSubview(NSTabView.self, in: content))
            let tabsBefore = configuration.tabViewItems.count

            outline.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            book.addCharacter(nil)

            let identifier = try XCTUnwrap(world.uuid(forCharacter: "<character01>"))
            let characterTabs = configuration.tabViewItems.filter { $0.identifier as? String == identifier }
            XCTAssertEqual(configuration.tabViewItems.count, tabsBefore + 1)
            XCTAssertEqual(characterTabs.count, 1)
            let characterTab = try XCTUnwrap(characterTabs.first)
            XCTAssertTrue(configuration.selectedTabViewItem === characterTab)
            XCTAssertNotNil(characterTab.view as? NSTabView)
        }
    }

    @MainActor
    private func withAddressBook(
        _ exercise: (AddressBook, NSView, NSOutlineView, RDAtlantisWorldPreferences) throws -> Void
    ) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let collection = try XCTUnwrap(WorldCollection(worldDirectory: directory.path))
        let book = AddressBook()
        let window = try XCTUnwrap(book.window)
        let content = try XCTUnwrap(window.contentView)
        let outline = try XCTUnwrap(findSubview(NSOutlineView.self, in: content))

        book.setWorldCollection(collection)
        XCTAssertEqual(outline.numberOfRows, 0)

        let world = RDAtlantisWorldPreferences()
        world.setPreference("Outline fixture", forKey: "atlantis.world.name", withCharacter: nil)
        world.addCharacter("Test Character")
        defer {
            window.orderOut(nil)
            for case let fixture as RDAtlantisWorldPreferences in collection.worlds() {
                if let identifier = fixture.uuid() {
                    RDAtlantisDefaults().removeObject(forKey: "addressbook.expands:\(identifier)")
                }
            }
            withExtendedLifetime(book) {}
        }
        collection.addWorld(world)
        book.setWorldCollection(collection)
        try exercise(book, content, outline, world)
    }

    @MainActor
    private func findSubview<View: NSView>(_ type: View.Type, in view: NSView) -> View? {
        (view as? View) ?? view.subviews.lazy.compactMap { self.findSubview(type, in: $0) }.first
    }
}
