import AppKit
import XCTest
@testable import Atlantis

final class AddressBookTests: XCTestCase {
    @MainActor
    func testAddressBookLoadsItsWindowAndConnectsItsOutlets() throws {
        let book = AddressBook()
        let window = try XCTUnwrap(book.window)
        defer { window.orderOut(nil) }
        XCTAssertTrue(window.delegate === book)
        XCTAssertFalse(window.isReleasedWhenClosed)

        let outline = try XCTUnwrap(book.value(forKey: "rdWorldList") as? NSOutlineView)
        XCTAssertTrue(outline.window === window)
        XCTAssertTrue(outline.delegate === book)
        XCTAssertTrue(outline.dataSource === book)
        XCTAssertEqual(outline.tableColumns.first?.identifier.rawValue, "worldConnected")
        // #89: The nib named File's Owner, which AppKit rejects with an
        // assertion on every load.
        XCTAssertTrue(window.initialFirstResponder === outline)

        let tabs = try XCTUnwrap(book.value(forKey: "rdConfigContent") as? NSTabView)
        XCTAssertTrue(tabs.window === window)
        for name in ["rdRemoveWorldButton", "rdAddCharacterButton", "rdRemoveCharacterButton", "rdConnectButton", "rdShortcutButton"] {
            let button = try XCTUnwrap(book.value(forKey: name) as? NSButton, name)
            XCTAssertTrue(button.window === window, name)
        }
    }

    func testReleasingAnAddressBookReleasesItsWindow() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        nonisolated(unsafe) let world = RDAtlantisWorldPreferences()
        world.setPreference("Release fixture", forKey: "atlantis.world.name", withCharacter: nil)
        let fixtureID = try XCTUnwrap(world.uuid())
        defer { RDAtlantisDefaults().removeObject(forKey: "addressbook.expands:\(fixtureID)") }

        final class WeakRefs { weak var book: AddressBook?; weak var window: NSWindow? }
        nonisolated(unsafe) let refs = WeakRefs()
        nonisolated(unsafe) var failure: Error?
        autoreleasepool { MainActor.assumeIsolated { do {
            let collection = try XCTUnwrap(WorldCollection(worldDirectory: directory.path))
            collection.addWorld(world)
            let book = AddressBook()
            refs.book = book
            let window = try XCTUnwrap(book.window)
            refs.window = window
            book.setWorldCollection(collection)
            // Not shown: AppKit keeps a window that has been on screen until it closes.
            let outline = try XCTUnwrap(book.value(forKey: "rdWorldList") as? NSOutlineView)
            outline.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            let tabs = try XCTUnwrap(book.value(forKey: "rdConfigContent") as? NSTabView)
            XCTAssertEqual(tabs.selectedTabViewItem?.identifier as? String, fixtureID)
        } catch { failure = error } } }
        if let failure { throw failure }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))

        XCTAssertNil(refs.book)
        XCTAssertNil(refs.window, "The Address Book window outlived its controller")
    }

    func testWorldArchiveLoaderKeepsValidWorldsAndReportsRejectedPaths() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let validArchive = directory.appendingPathComponent("valid.awd")
        let world = try XCTUnwrap(RDAtlantisWorldPreferences())
        world.setPreference("Archive fixture", forKey: "atlantis.world.name", withCharacter: nil)
        try NSKeyedArchiver.archivedData(withRootObject: world, requiringSecureCoding: false)
            .write(to: validArchive)
        let wrongType = directory.appendingPathComponent("wrong-type.awd")
        let wrongTypeData = try NSKeyedArchiver.archivedData(withRootObject: "fixture", requiringSecureCoding: false)
        try wrongTypeData.write(to: wrongType)
        let corrupt = directory.appendingPathComponent("corrupt.awd")
        let corruptData = Data("invalid archive".utf8)
        try corruptData.write(to: corrupt)

        let collection = try XCTUnwrap(WorldCollection(worldDirectory: directory.path))
        XCTAssertEqual(collection.loadWorldsReturningRejectedArchivePaths(), [corrupt.path, wrongType.path])
        XCTAssertEqual(collection.count(), 1)
        XCTAssertNotNil(collection.world(forName: "Archive fixture"))
        XCTAssertEqual(try Data(contentsOf: wrongType), wrongTypeData)
        XCTAssertEqual(try Data(contentsOf: corrupt), corruptData)

        try FileManager.default.removeItem(at: validArchive)
        let recoveryCollection = try XCTUnwrap(WorldCollection(worldDirectory: directory.path))
        XCTAssertEqual(recoveryCollection.loadWorldsReturningRejectedArchivePaths(), [corrupt.path, wrongType.path])
        XCTAssertGreaterThan(recoveryCollection.count(), 0)
    }

    @MainActor
    func testRejectedWorldArchiveAlertNamesFileAndHasOneOKButton() throws {
        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let path = "/tmp/fixture/rejected.awd"
        let dismissAlert = Timer(timeInterval: 0.05, repeats: false) { _ in
            MainActor.assumeIsolated {
                guard let content = NSApp.modalWindow?.contentView else {
                    XCTFail("Expected a modal alert")
                    NSApp.stopModal()
                    return
                }
                var pending = [content]
                var views: [NSView] = []
                while let view = pending.popLast() {
                    views.append(view)
                    pending.append(contentsOf: view.subviews)
                }
                XCTAssertTrue(views.compactMap { $0 as? NSTextField }
                    .contains { $0.stringValue.contains(path) })
                let buttons = views.compactMap { $0 as? NSButton }
                XCTAssertEqual(buttons.map(\.title), ["OK"])
                if let button = buttons.first(where: { $0.title == "OK" }) {
                    button.performClick(nil)
                } else {
                    NSApp.stopModal()
                }
            }
        }
        RunLoop.main.add(dismissAlert, forMode: .modalPanel)
        defer { dismissAlert.invalidate() }
        _ = controller.perform(NSSelectorFromString("showRejectedWorldArchiveAtPath:"), with: path)
        XCTAssertFalse(dismissAlert.isValid, "The rejected archive should open a modal alert")
    }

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
            XCTAssertEqual(outline.tableColumns.first?.resizingMask.rawValue, 0)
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
    func testFontChangeReachesOnlyTheSelectedConfigurationPage() throws {
        try withAddressBook { book, content, outline, _ in
            outline.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            let configuration = try XCTUnwrap(findSubview(NSTabView.self, in: content))
            let tabs = try XCTUnwrap(configuration.selectedTabViewItem?.view as? NSTabView)
            let page = try XCTUnwrap(tabs.selectedTabViewItem)
            let original = page.view
            let receiver = AddressBookFontReceiver()
            page.view = receiver
            defer { page.view = original }

            let action = NSSelectorFromString("changeFont:")
            let sender = NSObject()
            _ = book.perform(action, with: sender)
            XCTAssertEqual(receiver.senders, [sender])

            let otherPage = try XCTUnwrap(tabs.tabViewItems.first { $0 !== page })
            tabs.selectTabViewItem(otherPage)
            _ = book.perform(action, with: sender)
            XCTAssertEqual(receiver.senders, [sender])
        }
    }

    @MainActor
    func testRemovingLastWorldClearsConfigurationAndDeletesArchive() throws {
        let configurationOwners = NSPointerArray.weakObjects()
        try autoreleasepool {
            try verifyLastWorldRemoval(tracking: configurationOwners)
        }
        XCTAssertEqual(configurationOwners.allObjects.map { String(describing: type(of: $0)) }, [])
    }

    @MainActor
    private func verifyLastWorldRemoval(tracking configurationOwners: NSPointerArray) throws {
        try withAddressBook { book, content, outline, world in
            configurationOwners.addPointer(Unmanaged.passUnretained(world).toOpaque())
            let configuration = try XCTUnwrap(findSubview(NSTabView.self, in: content))
            let collection = try XCTUnwrap(book.value(forKey: "rdWorlds") as? WorldCollection)
            let directory = try XCTUnwrap(collection.value(forKey: "worldDirectory") as? String)
            let worldID = try XCTUnwrap(world.uuid())
            let archive = URL(fileURLWithPath: directory).appendingPathComponent(worldID).appendingPathExtension("awd")
            collection.saveWorld(world)
            XCTAssertTrue(FileManager.default.fileExists(atPath: archive.path))

            book.focusWorld(world, forCharacter: nil)
            XCTAssertEqual(configuration.selectedTabViewItem?.identifier as? String, worldID)
            let editors = try XCTUnwrap(book.value(forKey: "rdWorldPreferenceViews") as? NSDictionary)
            let characterID = try XCTUnwrap(world.uuid(forCharacter: "Test Character"))
            try autoreleasepool {
                for identifier in [worldID, characterID] {
                    let editor = try XCTUnwrap(editors[identifier] as? WorldConfigurationEditor)
                    configurationOwners.addPointer(Unmanaged.passUnretained(editor).toOpaque())
                    let view = try XCTUnwrap(editor.configView())
                    configurationOwners.addPointer(Unmanaged.passUnretained(view).toOpaque())
                    let pages = try XCTUnwrap(editor.value(forKey: "rdConfigPages") as? [NSObject])
                    XCTAssertFalse(pages.isEmpty)
                    for page in pages {
                        configurationOwners.addPointer(Unmanaged.passUnretained(page).toOpaque())
                    }
                }
            }

            try respondToRemoval(in: book, with: "Yes") { book.removeWorld(nil) }

            XCTAssertEqual(collection.count(), 0)
            XCTAssertEqual(outline.numberOfRows, 0)
            XCTAssertEqual(outline.selectedRow, -1)
            XCTAssertNil(configuration.selectedTabViewItem)
            XCTAssertTrue(configuration.tabViewItems.isEmpty)
            XCTAssertEqual(editors.count, 0)
            book.window?.close()
            XCTAssertFalse(FileManager.default.fileExists(atPath: archive.path))
        }
    }

    @MainActor
    func testRemovingOneWorldKeepsOtherWorldConfigurationUsable() throws {
        try withAddressBook { book, content, outline, world in
            let configuration = try XCTUnwrap(findSubview(NSTabView.self, in: content))
            book.addWorld(nil)
            let survivor = try XCTUnwrap(configuration.selectedTabViewItem)
            let survivorTabs = try XCTUnwrap(survivor.view as? NSTabView)
            book.focusWorld(world, forCharacter: nil)
            let removed = try XCTUnwrap(configuration.selectedTabViewItem)
            XCTAssertFalse(removed === survivor)

            try respondToRemoval(in: book, with: "No") { book.removeWorld(nil) }
            XCTAssertTrue(configuration.selectedTabViewItem === removed)
            XCTAssertEqual(configuration.tabViewItems.count, 3)

            try respondToRemoval(in: book, with: "Yes") { book.removeWorld(nil) }
            XCTAssertEqual(outline.numberOfRows, 1)
            XCTAssertEqual(configuration.tabViewItems.count, 1)
            XCTAssertTrue(configuration.tabViewItems.first === survivor)
            outline.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            XCTAssertTrue(configuration.selectedTabViewItem === survivor)
            survivorTabs.selectTabViewItem(at: 1)
            XCTAssertTrue(survivorTabs.selectedTabViewItem === survivorTabs.tabViewItem(at: 1))
        }
    }

    @MainActor
    func testRemovingCharacterKeepsParentConfigurationAndPreferences() throws {
        try withAddressBook { book, content, outline, world in
            let configuration = try XCTUnwrap(findSubview(NSTabView.self, in: content))
            book.focusWorld(world, forCharacter: nil)
            let parent = try XCTUnwrap(configuration.selectedTabViewItem)
            book.focusWorld(world, forCharacter: "Test Character")
            XCTAssertFalse(configuration.selectedTabViewItem === parent)

            try respondToRemoval(in: book, with: "Yes") { book.removeCharacter(nil) }

            XCTAssertEqual(outline.numberOfRows, 1)
            XCTAssertFalse(world.hasCharacter("Test Character"))
            XCTAssertEqual(configuration.tabViewItems.count, 1)
            outline.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            XCTAssertTrue(configuration.selectedTabViewItem === parent)
            book.addCharacter(nil)
            XCTAssertTrue(world.hasCharacter("<character01>"))
            XCTAssertEqual(configuration.selectedTabViewItem?.identifier as? String,
                           world.uuid(forCharacter: "<character01>"))
        }
    }

    @MainActor
    func testDecliningCharacterRemovalKeepsTheCharacter() throws {
        try withAddressBook { book, content, outline, world in
            let configuration = try XCTUnwrap(findSubview(NSTabView.self, in: content))
            book.focusWorld(world, forCharacter: "Test Character")
            let character = try XCTUnwrap(configuration.selectedTabViewItem)

            try respondToRemoval(in: book, with: "No") { book.removeCharacter(nil) }

            XCTAssertTrue(world.hasCharacter("Test Character"))
            XCTAssertEqual(outline.numberOfRows, 2)
            XCTAssertEqual(configuration.tabViewItems.count, 2)
            XCTAssertTrue(configuration.selectedTabViewItem === character)
        }
    }

    @MainActor
    func testReplacingTheCollectionCancelsAPendingWorldRemoval() throws {
        try verifyReplacementCancelsRemoval(ofCharacter: false)
    }

    @MainActor
    func testReplacingTheCollectionCancelsAPendingCharacterRemoval() throws {
        try verifyReplacementCancelsRemoval(ofCharacter: true)
    }

    @MainActor
    private func verifyReplacementCancelsRemoval(ofCharacter removeCharacter: Bool) throws {
        final class WeakRecord { weak var value: NSObject? }
        let record = WeakRecord()
        try withAddressBook { book, _, outline, world in
            let window = try XCTUnwrap(book.window)
            let original = try XCTUnwrap(book.value(forKey: "rdWorlds") as? WorldCollection)
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let replacement = try XCTUnwrap(WorldCollection(worldDirectory: directory.path))
            // Same character name, so a confirmation acting on the wrong record would be visible.
            let replacementWorld = RDAtlantisWorldPreferences()
            replacementWorld.setPreference("Replacement fixture", forKey: "atlantis.world.name", withCharacter: nil)
            replacementWorld.addCharacter("Test Character")
            let replacementID = try XCTUnwrap(replacementWorld.uuid())
            defer { RDAtlantisDefaults().removeObject(forKey: "addressbook.expands:\(replacementID)") }
            replacement.addWorld(replacementWorld)

            window.orderFront(nil)
            try autoreleasepool {
                book.focusWorld(world, forCharacter: removeCharacter ? "Test Character" : nil)
                record.value = try XCTUnwrap(outline.item(atRow: outline.selectedRow) as? NSObject)
                if removeCharacter {
                    book.removeCharacter(nil)
                } else {
                    book.removeWorld(nil)
                }
                XCTAssertNotNil(window.attachedSheet)
                book.setWorldCollection(replacement)
            }
            let deadline = Date(timeIntervalSinceNow: 3)
            while (window.attachedSheet != nil || record.value != nil) && Date() < deadline {
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
            }

            XCTAssertNil(window.attachedSheet, "Replacing the collection left the confirmation attached")
            if let sheet = window.attachedSheet {
                // Recover from a failed cancellation. The No result never reads the record.
                window.endSheet(sheet, returnCode: .alertSecondButtonReturn)
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
            }
            XCTAssertNil(record.value, "The obsolete confirmation kept its record")
            XCTAssertEqual(original.count(), 1)
            XCTAssertTrue(world.hasCharacter("Test Character"))
            XCTAssertEqual(replacement.count(), 1)
            XCTAssertTrue(replacementWorld.hasCharacter("Test Character"))
            XCTAssertEqual(outline.numberOfRows, 1)

            // The replacement collection's records still confirm normally.
            book.focusWorld(replacementWorld, forCharacter: "Test Character")
            try respondToRemoval(in: book, with: "Yes") { book.removeCharacter(nil) }
            XCTAssertFalse(replacementWorld.hasCharacter("Test Character"))
            XCTAssertTrue(world.hasCharacter("Test Character"))
        }
    }

    @MainActor
    func testRebuildingWithAWorldWithoutAUUIDKeepsTheOutlineValid() throws {
        try withAddressBook { book, _, outline, world in
            let collection = try XCTUnwrap(book.value(forKey: "rdWorlds") as? WorldCollection)
            outline.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            XCTAssertEqual(outline.selectedRow, 0)
            // Assigning this world's UUID during the rebuild posts a world update.
            let added = RDAtlantisWorldPreferences()
            added.setPreference("Added without UUID", forKey: "atlantis.world.name", withCharacter: nil)
            collection.addWorld(added)

            book.setWorldCollection(collection)

            XCTAssertNotNil(added.uuid())
            let records = try XCTUnwrap(book.value(forKey: "rdWorldRecords") as? [NSObject])
            XCTAssertEqual(records.count, 2)
            for row in 0..<outline.numberOfRows {
                let item = try XCTUnwrap(outline.item(atRow: row) as? NSObject)
                XCTAssertGreaterThanOrEqual(outline.row(forItem: item), 0)
            }
            XCTAssertNotNil(book.value(forKey: "rdWorldPreferenceViews").flatMap { ($0 as? NSDictionary)?[world.uuid() as Any] })
        }
    }

    @MainActor
    func testFocusLossCommitKeepsStatusBarsAndEncodings() throws {
        try withAddressBook { book, _, _, world in
            let collection = try XCTUnwrap(book.value(forKey: "rdWorlds") as? WorldCollection)
            let encoding = NSNumber(value: UInt32(String.Encoding.utf16BigEndian.rawValue))
            let unopened = RDAtlantisWorldPreferences()
            unopened.setPreference("Never selected", forKey: "atlantis.world.name", withCharacter: nil)
            _ = unopened.uuid()
            collection.addWorld(unopened)
            let toggled = RDAtlantisWorldPreferences()
            toggled.setPreference("Toggled later", forKey: "atlantis.world.name", withCharacter: nil)
            _ = toggled.uuid()
            collection.addWorld(toggled)
            for preferences in [world, unopened] {
                preferences.setPreference(false, forKey: "atlantis.mainview.statusBar", withCharacter: nil)
                preferences.setPreference(encoding, forKey: "atlantis.encoding", withCharacter: nil)
            }
            book.setWorldCollection(collection)
            toggled.setPreference(false, forKey: "atlantis.mainview.statusBar", withCharacter: nil)

            let window = try XCTUnwrap(book.window)
            window.orderFront(nil)
            NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)

            for preferences in [world, unopened, toggled] {
                XCTAssertEqual(preferences.preference(forKey: "atlantis.mainview.statusBar", withCharacter: nil,
                                                      fallback: false) as? Bool, false)
            }
            for preferences in [world, unopened] {
                XCTAssertEqual((preferences.preference(forKey: "atlantis.encoding", withCharacter: nil,
                                                       fallback: false) as? NSNumber)?.uintValue, encoding.uintValue)
            }
        }
    }

    @MainActor
    private func respondToRemoval(in book: AddressBook, with title: String, _ show: () -> Void) throws {
        let window = try XCTUnwrap(book.window)
        window.orderFront(nil)
        show()
        let sheet = try XCTUnwrap(window.attachedSheet)
        let content = try XCTUnwrap(sheet.contentView)
        func findButton(_ title: String, in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.title == title { return button }
            return view.subviews.lazy.compactMap { findButton(title, in: $0) }.first
        }
        // Return confirms, either as Yes's key equivalent or as the panel's default button.
        let yes = try XCTUnwrap(findButton("Yes", in: content))
        XCTAssertTrue(yes.keyEquivalent == "\r" || (sheet.defaultButtonCell != nil && sheet.defaultButtonCell === yes.cell))
        XCTAssertEqual(findButton("No", in: content)?.keyEquivalent, "\u{1B}")
        try XCTUnwrap(findButton(title, in: content)).performClick(nil)
        let deadline = Date(timeIntervalSinceNow: 3)
        while window.attachedSheet != nil && Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        XCTAssertNil(window.attachedSheet)
    }

    @MainActor
    func testEditorShowsTheSelectedWorldWhenTheListLoadsAndReloads() throws {
        // #90: the outline selects a row by itself when it reloads.
        try withAddressBook { book, _, outline, world in
            let collection = try XCTUnwrap(book.value(forKey: "rdWorlds") as? WorldCollection)
            @MainActor func assertEditorMatchesSelection(
                _ expected: RDAtlantisWorldPreferences, _ message: String
            ) throws {
                let outline = try XCTUnwrap(book.value(forKey: "rdWorldList") as? NSOutlineView)
                let tabs = try XCTUnwrap(book.value(forKey: "rdConfigContent") as? NSTabView)
                let item = try XCTUnwrap(outline.item(atRow: outline.selectedRow) as? NSObject, message)
                let selected = item.perform(NSSelectorFromString("uuid"))?.takeUnretainedValue() as? String
                XCTAssertEqual(selected, expected.uuid(), message)
                XCTAssertEqual(tabs.selectedTabViewItem?.identifier as? String, selected, message)
            }

            // Sorts before the fixture, but was added after it.
            let first = RDAtlantisWorldPreferences()
            first.setPreference("A first world", forKey: "atlantis.world.name", withCharacter: nil)
            collection.addWorld(first)
            book.setWorldCollection(collection)
            try assertEditorMatchesSelection(first, "after loading")
            book.display()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            try assertEditorMatchesSelection(first, "after opening")

            outline.selectRowIndexes(IndexSet(integer: outline.numberOfRows - 1), byExtendingSelection: false)
            let imported = RDAtlantisWorldPreferences()
            imported.setPreference("A brand new import", forKey: "atlantis.world.name", withCharacter: nil)
            collection.addWorld(imported)
            book.refreshWorldCollection()
            try assertEditorMatchesSelection(world, "after an import")

            book.setWorldCollection(collection)
            try assertEditorMatchesSelection(imported, "after replacing the collection")

        }
    }

    @MainActor
    func testRenamingTheSelectionKeepsItSelectedAsItMoves() throws {
        // #90: a rename sorts the list before it reloads.
        try withAddressBook { book, _, outline, world in
            let collection = try XCTUnwrap(book.value(forKey: "rdWorlds") as? WorldCollection)
            for name in ["Adam", "Bob"] { world.addCharacter(name) }
            let other = RDAtlantisWorldPreferences()
            other.setPreference("Quiet world", forKey: "atlantis.world.name", withCharacter: nil)
            collection.addWorld(other)
            book.setWorldCollection(collection)
            book.display()
            let tabs = try XCTUnwrap(book.value(forKey: "rdConfigContent") as? NSTabView)
            @MainActor func uuid(atRow row: Int) -> String? {
                (outline.item(atRow: row) as? NSObject)?.perform(NSSelectorFromString("uuid"))?.takeUnretainedValue() as? String
            }
            @MainActor func select(_ identifier: String?) throws {
                let row = try XCTUnwrap((0..<outline.numberOfRows).first { uuid(atRow: $0) == identifier })
                outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            }
            @MainActor func assertSelected(_ identifier: String?, _ message: String) {
                XCTAssertEqual(uuid(atRow: outline.selectedRow), identifier, "list, \(message)")
                XCTAssertEqual(tabs.selectedTabViewItem?.identifier as? String, identifier, "editor, \(message)")
            }

            try select(world.uuid())
            for name in ["Zed", "An early world"] {
                world.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
                assertSelected(world.uuid(), "world renamed to \(name)")
            }

            outline.expandItem(outline.item(atRow: 0))
            try select(world.uuid(forCharacter: "Adam"))
            for (old, new) in [("Adam", "Zoe"), ("Zoe", "Aaron")] {
                world.renameCharacter(old, to: new)
                assertSelected(world.uuid(forCharacter: new), "character renamed to \(new)")
            }
        }
    }

    @MainActor
    func testRenamingTheSelectionBeforeItsRowsAreReadKeepsItSelected() throws {
        // The outline may not have looked up its rows when the rename sorts them.
        for shown in [false, true] {
            for (first, renamed) in [(0, "Zed"), (1, "Early")] {
                try withAddressBook { book, _, outline, world in
                    let collection = try XCTUnwrap(book.value(forKey: "rdWorlds") as? WorldCollection)
                    let other = RDAtlantisWorldPreferences()
                    other.setPreference("Quiet world", forKey: "atlantis.world.name", withCharacter: nil)
                    collection.addWorld(other)
                    if shown { book.display() }
                    outline.reloadData()
                    book.setWorldCollection(collection)
                    let selected = first == 0 ? world : other
                    outline.selectRowIndexes(IndexSet(integer: first), byExtendingSelection: false)

                    selected.setPreference(renamed, forKey: "atlantis.world.name", withCharacter: nil)
                    let label = "\(renamed), shown \(shown)"
                    XCTAssertEqual(outline.selectedRow, 1 - first, label)
                    let record = outline.item(atRow: outline.selectedRow) as? NSObject
                    XCTAssertEqual(record?.perform(NSSelectorFromString("uuid"))?.takeUnretainedValue() as? String, selected.uuid(), label)
                    let tabs = try XCTUnwrap(book.value(forKey: "rdConfigContent") as? NSTabView)
                    XCTAssertEqual(tabs.selectedTabViewItem?.identifier as? String, selected.uuid(), label)
                }
            }
        }
    }

    @MainActor
    func testEditorShowsTheSelectedWorldAtFirstLaunch() throws {
        // #90: the list sorts the default worlds, and the editor showed the
        // first one added.
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let collection = try XCTUnwrap(WorldCollection(worldDirectory: directory.path))
        collection.loadAllWorlds()
        let worlds = try XCTUnwrap(collection.worlds() as? [RDAtlantisWorldPreferences])
        func name(_ world: RDAtlantisWorldPreferences?) -> String? {
            world?.preference(forKey: "atlantis.world.name", withCharacter: nil) as? String
        }
        XCTAssertEqual(worlds.map(name), ["Gateway", "Arx"], "the default worlds aren't in the list's order")
        let book = AddressBook()
        defer {
            book.window?.orderOut(nil)
            for world in worlds {
                RDAtlantisDefaults().removeObject(forKey: "addressbook.expands:\(world.uuid() ?? "")")
            }
        }
        book.setWorldCollection(collection)
        let outline = try XCTUnwrap(book.value(forKey: "rdWorldList") as? NSOutlineView)
        let tabs = try XCTUnwrap(book.value(forKey: "rdConfigContent") as? NSTabView)
        for step in ["loaded", "opened"] {
            XCTAssertEqual(outline.selectedRow, 0, step)
            XCTAssertEqual(tabs.selectedTabViewItem?.identifier as? String, worlds[1].uuid(), step)
            let remove = try XCTUnwrap(book.value(forKey: "rdRemoveWorldButton") as? NSButton)
            XCTAssertTrue(remove.isEnabled, step)
            book.display()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
    }

    // MARK: - Data kept through renames, removals and quitting

    @MainActor
    func testRenamingACharacterToANameInUseIsRefused() throws {
        // #119: the renamed character used to replace the other one.
        let notes = "atlantis.notes.default"
        func world() -> RDAtlantisWorldPreferences {
            let world = RDAtlantisWorldPreferences()
            for name in ["Adam", "Bob"] {
                world.addCharacter(name)
                world.setPreference("\(name)'s notes", forKey: notes, withCharacter: name)
            }
            return world
        }
        @MainActor func assertUnchanged(_ world: RDAtlantisWorldPreferences, _ message: String) {
            XCTAssertEqual(world.characters() as? [String], ["Adam", "Bob"], message)
            for name in ["Adam", "Bob"] {
                XCTAssertEqual(world.preference(forKey: notes, withCharacter: name, fallback: false) as? String,
                               "\(name)'s notes", message)
            }
        }

        let direct = world()
        let renames = expectation(forNotification: NSNotification.Name("RDAtlantisCharacterRenamedNotification"), object: direct)
        renames.isInverted = true
        direct.renameCharacter("Adam", to: "Bob")
        direct.renameCharacter("Missing", to: "Carol")
        assertUnchanged(direct, "model")
        wait(for: [renames], timeout: 0.05)

        // The Main tab's character field puts the old name back.
        let edited = world()
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: edited, forCharacter: "Adam"))
        let tabs = try XCTUnwrap(editor.configView() as? NSTabView)
        let main = try XCTUnwrap(tabs.tabViewItems.first { $0.label == "Main" }?.view)
        let field = try XCTUnwrap(findSubviews(NSTextField.self, in: main).first { $0.isEditable && $0.stringValue == "Adam" })
        field.stringValue = "Bob"
        NotificationCenter.default.post(name: NSControl.textDidEndEditingNotification, object: field)
        assertUnchanged(edited, "Main tab")
        XCTAssertEqual(field.stringValue, "Adam")
        field.stringValue = "Carol"
        NotificationCenter.default.post(name: NSControl.textDidEndEditingNotification, object: field)
        XCTAssertEqual(edited.characters() as? [String], ["Bob", "Carol"])
        XCTAssertEqual(edited.preference(forKey: notes, withCharacter: "Carol", fallback: false) as? String, "Adam's notes")
        editor.finishEditing()
    }

    @MainActor
    func testRenamingACharacterInTheListToANameInUseIsRefused() throws {
        // #119
        try withAddressBook { book, _, outline, world in
            world.addCharacter("Bob")
            world.setPreference("Bob's notes", forKey: "atlantis.notes.default", withCharacter: "Bob")
            let collection = try XCTUnwrap(book.value(forKey: "rdWorlds") as? WorldCollection)
            book.setWorldCollection(collection)
            outline.expandItem(outline.item(atRow: 0))
            let column = try XCTUnwrap(outline.tableColumns.first { $0.identifier.rawValue == "worldName" })
            @MainActor func name(_ row: Int) -> String? {
                outline.dataSource?.outlineView?(outline, objectValueFor: column, byItem: outline.item(atRow: row)) as? String
            }
            XCTAssertEqual((1..<outline.numberOfRows).map(name), ["Bob", "Test Character"])

            outline.dataSource?.outlineView?(outline, setObjectValue: "Bob", for: column, byItem: outline.item(atRow: 2))
            XCTAssertEqual((1..<outline.numberOfRows).map(name), ["Bob", "Test Character"])
            XCTAssertEqual(world.characters() as? [String], ["Bob", "Test Character"])
            XCTAssertEqual(world.preference(forKey: "atlantis.notes.default", withCharacter: "Bob", fallback: false) as? String, "Bob's notes")
        }
    }

    @MainActor
    func testRemovedWorldStaysRemovedAfterItsSessionCloses() throws {
        // #120: closing the session used to write the world's archive again.
        try requireDisposableProfile()
        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let collection = try XCTUnwrap(controller.worlds())
        let world = RDAtlantisWorldPreferences()
        let name = "Removed world \(UUID())"
        world.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        collection.addWorld(world)
        collection.saveWorld(world)
        let identifier = try XCTUnwrap(world.uuid())
        let directory = try XCTUnwrap(collection.value(forKey: "worldDirectory") as? String)
        let archive = URL(fileURLWithPath: directory).appendingPathComponent(identifier).appendingPathExtension("awd")
        defer { try? FileManager.default.removeItem(at: archive) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: archive.path))

        let session = try XCTUnwrap(RDAtlantisWorldInstance(world: world, forCharacter: nil, withBasePath: name))
        collection.removeWorld(world)
        XCTAssertFalse(FileManager.default.fileExists(atPath: archive.path))
        close(session)
        XCTAssertFalse(FileManager.default.fileExists(atPath: archive.path))
    }

    @MainActor
    func testQuittingSavesTheAddressBookFieldBeingEdited() throws {
        // #121: with nothing connected, no alert takes focus and ends the edit.
        try requireDisposableProfile()
        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        try XCTSkipIf(controller.worldsAreConnected(), "a connected world would show the quit alert")
        let collection = try XCTUnwrap(controller.worlds())
        let world = RDAtlantisWorldPreferences()
        world.setPreference("Quit world \(UUID())", forKey: "atlantis.world.name", withCharacter: nil)
        world.setPreference("before.example", forKey: "atlantis.world.host", withCharacter: nil)
        world.addCharacter("Adam")
        world.setPreference("adam.example", forKey: "atlantis.world.host", withCharacter: "Adam")
        collection.addWorld(world)
        defer { collection.removeWorld(world) }
        let original = controller.value(forKey: "rdAddressBook")
        let book = AddressBook()
        controller.setValue(book, forKey: "rdAddressBook")
        defer { controller.setValue(original, forKey: "rdAddressBook") }
        book.setWorldCollection(collection)
        let window = try XCTUnwrap(book.window)
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        let tabs = try XCTUnwrap(book.value(forKey: "rdConfigContent") as? NSTabView)

        for (character, before, after) in [(nil, "before.example", "after.example"), ("Adam", "adam.example", "new.example")] {
            book.focusWorld(world, forCharacter: character)
            let page = try XCTUnwrap(tabs.selectedTabViewItem?.view)
            let field = try XCTUnwrap(findSubviews(NSTextField.self, in: page).first { $0.stringValue == before })
            XCTAssertTrue(window.makeFirstResponder(field))
            let text = try XCTUnwrap(field.currentEditor() as? NSTextView)
            text.selectAll(nil)
            text.insertText(after, replacementRange: text.selectedRange())

            XCTAssertEqual((controller as NSApplicationDelegate).applicationShouldTerminate?(NSApp), .terminateNow)
            let reloaded = try XCTUnwrap(WorldCollection(worldDirectory: collection.value(forKey: "worldDirectory") as? String))
            reloaded.loadAllWorlds()
            let saved = try XCTUnwrap(reloaded.world(forUUID: world.uuid()))
            XCTAssertEqual(saved.preference(forKey: "atlantis.world.host", withCharacter: character, fallback: false) as? String,
                           after, character ?? "world")
        }
    }

    @MainActor
    func testShortcutUsesTheSessionThatIsAlreadyOpen() throws {
        // #125
        try requireDisposableProfile()
        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let collection = try XCTUnwrap(controller.worlds())
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let name = "Shortcut world \(UUID())"
        // Port 9 on the loopback address refuses connections.
        @MainActor func makeWorld() -> RDAtlantisWorldPreferences {
            let world = RDAtlantisWorldPreferences()
            world.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
            world.setPreference("127.0.0.1", forKey: "atlantis.world.host", withCharacter: nil)
            world.setPreference(9, forKey: "atlantis.world.port", withCharacter: nil)
            world.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
            world.addCharacter("Adam")
            collection.addWorld(world)
            return world
        }
        @MainActor func open(_ world: RDAtlantisWorldPreferences, character: String? = nil) throws {
            let document = directory.appendingPathComponent("\(UUID()).atlantis")
            let element = character.map { "<character>\(world.uuid(forCharacter: $0)!)</character>" } ?? ""
            try Data("<shortcut><world>\(world.uuid()!)</world>\(element)</shortcut>".utf8).write(to: document)
            XCTAssertEqual((controller as NSApplicationDelegate).application?(NSApp, openFile: document.path), true)
        }
        @MainActor func sessions(of world: RDAtlantisWorldPreferences) -> [RDAtlantisWorldInstance] {
            (controller.worldWalk()?.allObjects as? [RDAtlantisWorldInstance] ?? []).filter { $0.preferences() === world }
        }
        let world = makeWorld(), namesake = makeWorld()
        defer {
            for world in [world, namesake] {
                sessions(of: world).forEach(close)
                collection.removeWorld(world)
            }
        }

        let first = try XCTUnwrap(RDAtlantisWorldInstance(world: world, forCharacter: nil, withBasePath: world.basePath(forCharacter: nil)))
        try open(world)
        XCTAssertTrue(controller.connectedWorld(first.basePath()) === first, "the open session stays registered")
        XCTAssertEqual(sessions(of: world).count, 1)

        // A character is a session of its own, and is reused in turn.
        try open(world, character: "Adam")
        try open(world, character: "Adam")
        XCTAssertEqual(sessions(of: world).compactMap { $0.character() }, ["Adam"])
        XCTAssertEqual(sessions(of: world).count, 2)

        // Another world with the same name doesn't replace the first.
        try open(namesake)
        XCTAssertEqual(sessions(of: namesake).count, 1)
        XCTAssertTrue(controller.connectedWorld(first.basePath()) === first)
    }

    @MainActor
    func testWorldsWithTheSameNameKeepTheirOwnSessions() throws {
        // #129: sessions were found by path, which both worlds share.
        try requireDisposableProfile()
        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let collection = try XCTUnwrap(controller.worlds())
        let name = "Namesake \(UUID())"
        let worlds = (0..<2).map { _ in
            // Port 9 on the loopback address refuses connections.
            let world = RDAtlantisWorldPreferences()
            world.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
            world.setPreference("127.0.0.1", forKey: "atlantis.world.host", withCharacter: nil)
            world.setPreference(9, forKey: "atlantis.world.port", withCharacter: nil)
            world.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
            collection.addWorld(world)
            return world
        }
        @MainActor func sessions(of world: RDAtlantisWorldPreferences) -> [RDAtlantisWorldInstance] {
            (controller.worldWalk()?.allObjects as? [RDAtlantisWorldInstance] ?? []).filter { $0.preferences() === world }
        }
        defer {
            for world in worlds {
                sessions(of: world).forEach(close)
                collection.removeWorld(world)
            }
        }
        @MainActor func chooseInMenu(_ world: RDAtlantisWorldPreferences) throws {
            let item = try XCTUnwrap(collection.worldMenu()?.items.first { $0.representedObject as AnyObject? === world })
            XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item))
        }
        let book = AddressBook()
        let window = try XCTUnwrap(book.window)
        defer { window.orderOut(nil) }
        book.setWorldCollection(collection)
        @MainActor func chooseInAddressBook(_ world: RDAtlantisWorldPreferences) {
            book.focusWorld(world, forCharacter: nil)
            book.connectWorld(nil)
        }

        for choose in [chooseInMenu, chooseInAddressBook] {
            let first = try XCTUnwrap(RDAtlantisWorldInstance(world: worlds[0], forCharacter: nil, withBasePath: name))
            try choose(worlds[1])
            XCTAssertFalse(first.isConnecting(), "the other world was chosen")
            let second = try XCTUnwrap(sessions(of: worlds[1]).first)
            XCTAssertTrue(controller.connectedWorld(name) === first)

            // The second world keeps its session after the first one closes.
            close(first)
            XCTAssertNil(controller.connectedWorld(name))
            second.disconnect()
            try choose(worlds[1])
            XCTAssertEqual(sessions(of: worlds[1]).count, 1)
            XCTAssertNil(window.attachedSheet)
            close(second)
        }
    }

    private func requireDisposableProfile() throws {
        try XCTSkipUnless(
            RDAtlantisHasProfile() && ProcessInfo.processInfo.environment["ATLANTIS_SMOKE_PROFILE"] != nil,
            "Run with Tests/Smoke/run.py and a disposable profile"
        )
    }

    /// Closes a session without exercising toolbar teardown, as the
    /// connection tests do.
    @MainActor
    private func close(_ session: RDAtlantisWorldInstance) {
        let window = session.mainSpawn()?.view()?.window
        let toolbar = window?.toolbar
        window?.toolbar = nil
        session.closeAndRemove()
        if window?.isVisible == true { window?.toolbar = toolbar }
    }

    @MainActor
    private func findSubviews<View: NSView>(_ type: View.Type, in view: NSView) -> [View] {
        view.subviews.flatMap { (($0 as? View).map { [$0] } ?? []) + findSubviews(type, in: $0) }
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
        let fixtureID = try XCTUnwrap(world.uuid())
        defer {
            RDAtlantisDefaults().removeObject(forKey: "addressbook.expands:\(fixtureID)")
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

private final class AddressBookFontReceiver: NSView {
    var senders: [NSObject] = []

    @objc func changeFont(_ sender: NSObject) {
        senders.append(sender)
    }
}
