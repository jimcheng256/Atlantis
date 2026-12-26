import AppKit
import AVFoundation
import XCTest
@testable import Atlantis

@MainActor
final class ApplicationSmokeTests: XCTestCase {
    /// A disposable MUSH Text Editor keeps the ruler and layout manager
    /// created while its nib loads, converts text, and releases its window,
    /// ruler and layout manager once its autorelease pool drains.
    func testMUSHTextEditorKeepsStartupObjectsAndReleasesThem() throws {
        try XCTSkipUnless(RDAtlantisHasProfile() && ProcessInfo.processInfo.environment["ATLANTIS_SMOKE_PROFILE"] != nil,
                          "Run with Tests/Smoke/run.py and a disposable profile")
        final class WeakRefs {
            weak var editor: NSWindowController?
            weak var window: NSWindow?
            weak var startupRuler: NSView?
            weak var startupLayout: NSLayoutManager?
        }
        let refs = WeakRefs()
        var failure: Error?
        autoreleasepool { MainActor.assumeIsolated { do {
            let type = try XCTUnwrap(NSClassFromString("MUSHTextEditor") as? NSObject.Type)
            let editor = try XCTUnwrap(type.init() as? NSWindowController)
            refs.editor = editor
            refs.window = editor.window
            let startupRuler = editor.value(forKey: "rdRuler") as? NSView
            let startupLayout = editor.value(forKey: "rdLayoutManager") as? NSLayoutManager
            refs.startupRuler = startupRuler
            refs.startupLayout = startupLayout
            XCTAssertNotNil(startupRuler, "The ruler created while the nib loads is kept")
            XCTAssertNotNil(startupLayout, "The layout manager created while the nib loads is kept")

            let preferences = RDAtlantisWorldPreferences()
            preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
            let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                              withBasePath: "MUSH editor fixture \(UUID())"))
            defer { world.closeAndRemove() }
            editor.perform(NSSelectorFromString("setupForWorld:"), with: world)
            XCTAssertTrue(editor.value(forKey: "rdRuler") as? NSView === startupRuler,
                          "Opening reuses the startup ruler")
            XCTAssertTrue(editor.value(forKey: "rdLayoutManager") as? NSLayoutManager === startupLayout,
                          "Opening reuses the startup layout manager")
            let scroll = try XCTUnwrap((editor.value(forKey: "rdEditorView") as? NSTextView)?.enclosingScrollView)
            XCTAssertTrue(scroll.horizontalRulerView === startupRuler)

            let view = try XCTUnwrap(editor.value(forKey: "rdEditorView") as? NSTextView)
            view.insertText("Draft text", replacementRange: NSRange(location: 0, length: 0))
            editor.perform(NSSelectorFromString("doConversion:"), with: nil)
            let source = try XCTUnwrap(editor.value(forKey: "rdSourceView") as? NSTextView)
            XCTAssertTrue(source.string.contains("Draft text"), source.string)

            editor.perform(NSSelectorFromString("setupForWorld:"), with: nil)
            XCTAssertTrue(editor.value(forKey: "rdRuler") as? NSView === startupRuler,
                          "Reopening keeps the same ruler")
            editor.window?.close()
        } catch { failure = error } } }
        if let failure { throw failure }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))

        XCTAssertNil(refs.editor, "The editor outlived its autorelease pool")
        XCTAssertNil(refs.window, "The editor window outlived its controller")
        XCTAssertNil(refs.startupRuler, "The startup ruler outlived the editor")
        // Replacing the nib's layout manager leaves the editor's text view,
        // storage, container and layout manager alive. Deferred (#99).
        XCTExpectFailure("#99: the editor's text system outlives the editor", strict: true) {
            XCTAssertNil(refs.startupLayout, "The startup layout manager outlived the editor")
        }
    }

    func testMUSHEditorPastesStyledTextAndUndoesReplacement() throws {
        try XCTSkipUnless(RDAtlantisHasProfile() && ProcessInfo.processInfo.environment["ATLANTIS_SMOKE_PROFILE"] != nil,
                          "Run with Tests/Smoke/run.py and a disposable profile")
        let main = try XCTUnwrap(RDPreferenceMainController())
        let editor = try XCTUnwrap(main.value(forKey: "rdTextEditor") as? NSWindowController)
        let view = try XCTUnwrap(editor.value(forKey: "rdEditorView") as? NSTextView)
        let window = try XCTUnwrap(editor.window)
        let storage = try XCTUnwrap(view.textStorage)
        let original = NSAttributedString(attributedString: storage)
        let selection = view.selectedRange()
        let typing = view.typingAttributes
        let wasVisible = window.isVisible
        defer {
            storage.setAttributedString(original)
            view.setSelectedRange(selection)
            view.typingAttributes = typing
            if !wasVisible { window.close() }
        }
        window.makeKeyAndOrderFront(nil)

        let board = NSPasteboard.withUniqueName()
        let getter = try XCTUnwrap(class_getClassMethod(NSPasteboard.self, #selector(getter: NSPasteboard.general)))
        let fixture: @convention(block) (AnyObject) -> NSPasteboard = { _ in board }
        let replacement = imp_implementationWithBlock(fixture)
        let previous = method_setImplementation(getter, replacement)
        defer {
            method_setImplementation(getter, previous)
            imp_removeBlock(replacement)
            board.releaseGlobally()
        }

        let styled = NSAttributedString(string: "café 🦊", attributes: [.underlineStyle: 1])
        storage.setAttributedString(styled)
        view.setSelectedRange(NSRange(location: 0, length: styled.length))
        view.copy(nil)
        XCTAssertEqual(board.string(forType: .string), styled.string)
        XCTAssertNotNil(board.data(forType: NSPasteboard.PasteboardType("net.riverdark.atlantis.attributed-text")))
        XCTAssertNil(board.data(forType: NSPasteboard.PasteboardType("RDTextType")))

        view.string = "left OLD right"
        view.setSelectedRange(NSRange(location: 5, length: 3))
        let undo = try XCTUnwrap(view.undoManager)
        undo.removeAllActions()
        undo.beginUndoGrouping()
        view.paste(nil)
        undo.endUndoGrouping()
        XCTAssertEqual(view.string, "left café 🦊 right")
        XCTAssertEqual(view.selectedRange(), NSRange(location: 12, length: 0))
        XCTAssertEqual(storage.attribute(.underlineStyle, at: 5, effectiveRange: nil) as? Int, 1)
        XCTAssertTrue(undo.canUndo)
        undo.undo()
        XCTAssertEqual(view.string, "left OLD right")
        undo.removeAllActions()
    }

    func testMUSHEditorExportsColorsAcrossAttributeRuns() throws {
        try XCTSkipUnless(RDAtlantisHasProfile() && ProcessInfo.processInfo.environment["ATLANTIS_SMOKE_PROFILE"] != nil,
                          "Run with Tests/Smoke/run.py and a disposable profile")
        let main = try XCTUnwrap(RDPreferenceMainController())
        let editor = try XCTUnwrap(main.value(forKey: "rdTextEditor") as? NSWindowController)
        _ = editor.window
        let picker = try XCTUnwrap(editor.value(forKey: "rdAnsiTypePicker") as? NSMatrix)
        let storage = try XCTUnwrap((editor.value(forKey: "rdEditorView") as? NSTextView)?.textStorage)
        let original = NSAttributedString(attributedString: storage)
        let originalTag = picker.selectedTag()
        defer {
            storage.setAttributedString(original)
            picker.selectCell(withTag: originalTag)
        }
        let foreground = NSAttributedString.Key("RDAnsiForegroundColor")
        let background = NSAttributedString.Key("RDAnsiBackgroundColor")
        let boundary = NSAttributedString.Key("ProbeRunBoundary")
        typealias Run = (String, [NSAttributedString.Key: Any])
        func export(_ runs: [Run], format: Int) throws -> String {
            let text = NSMutableAttributedString()
            for (index, run) in runs.enumerated() {
                // Keeps equal neighbors in separate attribute runs.
                text.append(NSAttributedString(string: run.0,
                    attributes: run.1.merging([boundary: index]) { old, _ in old }))
            }
            storage.setAttributedString(text)
            XCTAssertTrue(picker.selectCell(withTag: format))
            return try XCTUnwrap(editor.perform(NSSelectorFromString("editorAsMUSHText"))?
                .takeUnretainedValue() as? String)
        }
        // Each case has the text as exported with %c codes and with ansi().
        let cases: [(String, [Run], String, String)] = [
            ("same foreground", [("A", [foreground: 1]), ("B", [foreground: 1])],
             "%crAB", "[ansi(r,A)][ansi(r,B)]"),
            ("same background", [("A", [background: 4]), ("B", [background: 4])],
             "%cBAB", "[ansi(B,A)][ansi(B,B)]"),
            ("foreground changes over one background",
             [("A", [foreground: 1, background: 4]), ("B", [foreground: 2, background: 4])],
             "%cr%cBA%cgB", "[ansi(rB,A)][ansi(gB,B)]"),
            ("underline ends", [("A", [foreground: 1, .underlineStyle: 1]), ("B", [foreground: 1])],
             "%cr%cuA%cn%crB", "[ansi(ru,A)][ansi(r,B)]"),
            ("highlight ends", [("A", [foreground: 9]), ("B", [foreground: 1])],
             "%ch%crA%cn%crB", "[ansi(hr,A)][ansi(r,B)]"),
            ("style ends before plain text", [("A", [.underlineStyle: 1]), ("B", [:])],
             "%cuA%cnB", "[ansi(u,A)]B"),
            ("foreground ends before plain text", [("A", [foreground: 1]), ("B", [:])],
             "%crA%cnB", "[ansi(r,A)]B"),
            ("background ends under a foreground",
             [("A", [foreground: 1, background: 4]), ("B", [foreground: 1])],
             "%cr%cBA%cn%crB", "[ansi(rB,A)][ansi(r,B)]"),
            ("foreground becomes white", [("A", [foreground: 1]), ("B", [foreground: 7])],
             "%crA%cwB", "[ansi(r,A)]B"),
        ]
        for (name, runs, codes, ansi) in cases {
            XCTAssertEqual(try export(runs, format: 0), "%cn" + codes + "%cn", name)
            XCTAssertEqual(try export(runs, format: 1), "%xn" + codes.replacingOccurrences(of: "%c", with: "%x") + "%xn", name)
            XCTAssertEqual(try export(runs, format: 2), ansi, name)
            XCTAssertEqual(try export(runs, format: 3), runs.map { $0.0 }.joined(), name)
        }
    }

    func testCreatesAndEditsHotkeyInDisposableProfile() throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(RDAtlantisHasProfile() && environment["ATLANTIS_SMOKE_PROFILE"] != nil,
                          "Run with Tests/Smoke/run.py and a disposable profile")
        let profile = try XCTUnwrap(environment["ATLANTIS_SMOKE_PROFILE"])
        XCTAssertEqual(Bundle.main.bundleIdentifier, environment["ATLANTIS_SMOKE_BUNDLE_ID"])
        let archive = URL(fileURLWithPath: RDAtlantisStoragePath("hotkeys.akb"))
        let parent = archive.deletingLastPathComponent().resolvingSymlinksInPath().path
        let expected = URL(fileURLWithPath: profile).resolvingSymlinksInPath().path
        guard parent == expected, archive.lastPathComponent == "hotkeys.akb" else {
            XCTFail("Hotkey archive is outside the disposable profile")
            return
        }
        let originalArchive = FileManager.default.fileExists(atPath: archive.path) ? try Data(contentsOf: archive) : nil
        let main = try XCTUnwrap(RDPreferenceMainController())
        let collection = try XCTUnwrap(main.value(forKey: "rdHotkeys") as? HotkeyCollection)
        let originalEvents = try XCTUnwrap(collection.events() as? [HotkeyEvent])
        main.openPreferences(nil)
        let preferences = try XCTUnwrap(main.value(forKey: "rdPreferenceWindow") as? AtlantisPreferenceController)
        let window = try XCTUnwrap(preferences.window)
        defer {
            if let sheet = window.attachedSheet {
                window.endSheet(sheet, returnCode: .cancel)
            }
            window.close()
            for case let event as HotkeyEvent in collection.events() ?? []
                where !originalEvents.contains(where: { $0 === event }) {
                collection.removeEvent(event)
            }
            if let originalArchive {
                XCTAssertNoThrow(try originalArchive.write(to: archive, options: .atomic))
            } else if FileManager.default.fileExists(atPath: archive.path) {
                XCTAssertNoThrow(try FileManager.default.removeItem(at: archive))
            }
        }

        let items = try XCTUnwrap(window.toolbar?.items)
        let hotkeys = try XCTUnwrap(items.first { $0.label == "Hotkeys" })
        func selectPane(_ item: NSToolbarItem) throws {
            XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(item.action), to: item.target, from: item))
        }
        func button(action: Selector, in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.action == action { return button }
            return view.subviews.lazy.compactMap { button(action: action, in: $0) }.first
        }
        func capture(_ keyCode: UInt16, characters: String) throws {
            let sheet = try XCTUnwrap(window.attachedSheet)
            let input = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.option, .shift], timestamp: 0,
                windowNumber: sheet.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
            ))
            sheet.sendEvent(input)
            let ok = try XCTUnwrap(button(action: NSSelectorFromString("ok:"), in: try XCTUnwrap(sheet.contentView)))
            ok.performClick(nil)
            XCTAssertNil(window.attachedSheet)
        }
        func savedHotkeys() throws -> [HotkeyEvent] {
            let decoder = try NSKeyedUnarchiver(forReadingFrom: Data(contentsOf: archive))
            decoder.requiresSecureCoding = false
            defer { decoder.finishDecoding() }
            let saved = try XCTUnwrap(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? HotkeyCollection)
            return try XCTUnwrap(saved.events() as? [HotkeyEvent])
        }

        try selectPane(hotkeys)
        let view = try XCTUnwrap(window.contentView)
        let add = try XCTUnwrap(button(action: NSSelectorFromString("addEvent:"), in: view))
        add.performClick(nil)
        try capture(12, characters: "q")
        XCTAssertEqual(collection.eventsCount(), originalEvents.count + 1)
        let created = try XCTUnwrap(collection.events()?.last as? HotkeyEvent)
        XCTAssertEqual(created.keyCombo().keyCode(), 12)
        XCTAssertEqual(created.keyCombo().modifiers(), 0xA00)

        try selectPane(try XCTUnwrap(items.first { $0.label == "General" }))
        XCTAssertEqual(try savedHotkeys().last?.keyCombo().keyCode(), 12)
        try selectPane(hotkeys)
        let table = try XCTUnwrap(testPreferenceTable(in: try XCTUnwrap(window.contentView)))
        let column = table.column(withIdentifier: NSUserInterfaceItemIdentifier("eventName"))
        XCTAssertGreaterThanOrEqual(column, 0)
        let cell = table.frameOfCell(atColumn: column, row: originalEvents.count)
        let clickPoint = table.convert(NSPoint(x: cell.midX, y: cell.midY), to: nil)
        // Supply the window and click point AppKit would resolve for a double-click.
        do {
            let keyGetter = try XCTUnwrap(class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.keyWindow)))
            let pointGetter = try XCTUnwrap(class_getInstanceMethod(NSWindow.self, #selector(getter: NSWindow.mouseLocationOutsideOfEventStream)))
            let keyWindow: @convention(block) (NSApplication) -> NSWindow? = { _ in window }
            let point: @convention(block) (NSWindow) -> NSPoint = { _ in clickPoint }
            let keyReplacement = imp_implementationWithBlock(keyWindow)
            let pointReplacement = imp_implementationWithBlock(point)
            let originalKeyGetter = method_setImplementation(keyGetter, keyReplacement)
            let originalPointGetter = method_setImplementation(pointGetter, pointReplacement)
            defer {
                method_setImplementation(pointGetter, originalPointGetter)
                method_setImplementation(keyGetter, originalKeyGetter)
                imp_removeBlock(pointReplacement)
                imp_removeBlock(keyReplacement)
            }
            XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(table.doubleAction), to: table.target, from: table))
        }
        try capture(13, characters: "w")
        XCTAssertEqual(collection.eventsCount(), originalEvents.count + 1)
        XCTAssertEqual(created.keyCombo().keyCode(), 13)
        window.close()
        let saved = try savedHotkeys()
        XCTAssertEqual(saved.count, originalEvents.count + 1)
        XCTAssertEqual(saved.last?.keyCombo().keyCode(), 13)
        XCTAssertEqual(saved.last?.keyCombo().modifiers(), 0xA00)
    }

    func testLiveReconnectDiscardsWorldInfoDraft() async throws {
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        try await waitFor("loopback listener") { (fixture.listener.port?.rawValue ?? 0) > 0 }
        let port = try XCTUnwrap(fixture.listener.port)
        let name = "Info reconnect \(UUID())"
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference("127.0.0.1", forKey: "atlantis.world.host", withCharacter: nil)
        preferences.setPreference(Int(port.rawValue), forKey: "atlantis.world.port", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        preferences.setPreference("https://saved.example", forKey: "atlantis.world.website", withCharacter: nil)
        preferences.setPreference("Saved description", forKey: "atlantis.world.description", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: name))
        defer { world.closeAndRemove() }

        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let tabs = try XCTUnwrap(editor.configView() as? NSTabView)
        let infoTab = try XCTUnwrap(tabs.tabViewItems.first { $0.label == "Info" })
        tabs.selectTabViewItem(infoTab)
        let window = NSWindow(contentRect: tabs.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = tabs
        window.orderFront(nil)
        defer { window.close() }
        let pages = try XCTUnwrap(editor.value(forKey: "rdConfigPages") as? [WorldConfigurationTab])
        let info = try XCTUnwrap(pages.first { $0.configTabName() == "Info" })
        let website = try XCTUnwrap(info.value(forKey: "rdWebsite") as? NSTextField)
        let description = try XCTUnwrap(info.value(forKey: "rdDescription") as? NSTextView)

        world.connect()
        try await waitFor("initial connection") {
            (preferences.preference(forKey: "atlantis.stats.totalConnections", withCharacter: nil, fallback: false) as? NSNumber)?.intValue == 1
        }
        world.disconnect()
        website.stringValue = "https://draft.example"
        description.string = "Draft description"

        let reconnectType = try XCTUnwrap(NSClassFromString("Action_WorldReconnect") as? BaseAction.Type)
        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: world.mainSpawn()))
        _ = reconnectType.init().execute(for: state)
        // The fixture records connections on the main queue, so its count
        // can trail the world's connection statistic.
        try await waitFor("second connection") {
            (preferences.preference(forKey: "atlantis.stats.totalConnections", withCharacter: nil, fallback: false) as? NSNumber)?.intValue == 2
                && fixture.connections.count == 2
        }
        XCTAssertEqual(fixture.connections.count, 2)
        XCTAssertEqual(website.stringValue, "https://saved.example")
        XCTAssertEqual(description.string, "Saved description")
        withExtendedLifetime(editor) {}
    }

    func testStatusBarToggleDiscardsWorldInfoDraft() throws {
        let name = "Info status bar \(UUID())"
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        preferences.setPreference("https://saved.example", forKey: "atlantis.world.website", withCharacter: nil)
        preferences.setPreference("Saved description", forKey: "atlantis.world.description", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: name))
        defer { world.closeAndRemove() }
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let tabs = try XCTUnwrap(editor.configView() as? NSTabView)
        tabs.selectTabViewItem(try XCTUnwrap(tabs.tabViewItems.first { $0.label == "Info" }))
        let window = NSWindow(contentRect: tabs.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = tabs
        window.orderFront(nil)
        defer { window.close() }
        let pages = try XCTUnwrap(editor.value(forKey: "rdConfigPages") as? [WorldConfigurationTab])
        let info = try XCTUnwrap(pages.first { $0.configTabName() == "Info" })
        let website = try XCTUnwrap(info.value(forKey: "rdWebsite") as? NSTextField)
        let description = try XCTUnwrap(info.value(forKey: "rdDescription") as? NSTextView)
        website.stringValue = "https://draft.example"
        description.string = "Draft description"

        let toggle = try XCTUnwrap(NSClassFromString("Action_StatusBarDisplay") as? BaseAction.Type)
        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: world.mainSpawn()))
        _ = toggle.init().execute(for: state)
        XCTAssertNotNil(preferences.preference(forKey: "atlantis.mainview.statusBar", withCharacter: nil, fallback: false))
        XCTAssertEqual(website.stringValue, "https://saved.example")
        XCTAssertEqual(description.string, "Saved description")
        withExtendedLifetime(editor) {}
    }

    func testSpawnEditorKeepsMainStatusBarToggle() throws {
        let name = "Main status toggle \(UUID())"
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: name))
        defer { world.closeAndRemove() }
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))

        world.hideStatusBar(true, forSpawnPath: "")
        XCTAssertEqual(preferences.preference(forKey: "atlantis.mainview.statusBar", withCharacter: nil,
                                              fallback: false) as? Bool, false)
        editor.finishEditing()

        XCTAssertEqual(preferences.preference(forKey: "atlantis.mainview.statusBar", withCharacter: nil,
                                              fallback: false) as? Bool, false)
    }

    func testSpawnEditorKeepsChildStatusBarToggle() throws {
        let name = "Child status toggle \(UUID())"
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let record = try XCTUnwrap(RDSpawnConfigRecord(
            path: "Child", forPatterns: nil, withExceptions: nil,
            weight: 1, defaultsActive: true, activePatterns: nil, maxLines: 0,
            prefix: nil, statusBar: true))
        preferences.setPreference(["Child": record], forKey: "atlantis.spawns", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: name))
        defer { world.closeAndRemove() }
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        func childVisible() throws -> Bool {
            let spawns = try XCTUnwrap(preferences.preference(forKey: "atlantis.spawns", withCharacter: nil,
                                                              fallback: false) as? [String: RDSpawnConfigRecord])
            return try XCTUnwrap(spawns["Child"]).statusBar()
        }

        world.hideStatusBar(true, forSpawnPath: "Child")
        XCTAssertFalse(try childVisible())
        editor.finishEditing()

        XCTAssertFalse(try childVisible())
    }

    private func openMCPEditor(_ message: MCPMessage, in world: RDAtlantisWorldInstance) throws -> NSWindow {
        let name = try XCTUnwrap(message.attributeText("name"))
        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: world.mainSpawn()))
        let handler = try XCTUnwrap(NSClassFromString("MCPEditHandler") as? NSObject.Type).init()
        handler.perform(NSSelectorFromString("handleMessage:withState:"), with: message, with: state)
        return try XCTUnwrap(NSApp.windows.first { $0.title == name })
    }

    func testMCPLocalEditorShowsContentAndSendsSimpleEditResponse() throws {
        let world = MCPRecordingWorld()
        let message = try XCTUnwrap(MCPMessage(namespace: "dns-org-mud-moo-simpleedit", command: "content"))
        message.addText("#1.description", toAttribute: "reference")
        message.addText("Description \(UUID())", toAttribute: "name")
        message.addText("string-list", toAttribute: "type")
        message.addText("line one", toAttribute: "content")
        message.addText("line two", toAttribute: "content")
        message.makeAttributeMultiline("content")

        weak var controller: NSWindowController?
        try autoreleasepool {
            let window = try openMCPEditor(message, in: world)
            XCTAssertTrue(window.isVisible)
            controller = try XCTUnwrap(window.windowController)
            let text = try XCTUnwrap(controller?.value(forKey: "rdTextEditor") as? NSTextView)
            XCTAssertEqual(text.string, "line one\nline two\n")
            XCTAssertEqual(text.font, NSFont.userFixedPitchFont(ofSize: 12))

            text.string = "new one\nnew two"
            controller?.perform(NSSelectorFromString("send:"), with: nil)
            XCTAssertEqual(world.sent.count, 1)
            let response = try XCTUnwrap(world.sent.first)
            let tag = try XCTUnwrap(response.split(separator: " ").last { $0.hasPrefix("atl") }).trimmingCharacters(in: .newlines)
            XCTAssertEqual(response, """
                #$#dns-org-mud-moo-simpleedit-set mcpkey  reference: #1.description type: string-list content*: "" _data-tag: \(tag)
                #$#* \(tag) content: new one
                #$#* \(tag) content: new two
                #$#: \(tag)

                """)
            XCTAssertTrue(window.isVisible)

            controller?.perform(NSSelectorFromString("cancel:"), with: nil)
            XCTAssertFalse(window.isVisible)
        }
        XCTAssertNil(controller)
    }

    func testMCPLocalEditorKeepsTheTextWhenItsWorldIsDisconnected() throws {
        // #79
        let world = MCPRecordingWorld()
        for compatible in [false, true] {
            let message = try XCTUnwrap(MCPMessage(namespace: "dns-org-mud-moo-simpleedit", command: "content"))
            message.addText("#1.description", toAttribute: "reference")
            message.addText("Disconnected \(UUID())", toAttribute: "name")
            message.addText("string-list", toAttribute: "type")
            message.addText("original", toAttribute: "content")
            // MCP 1.0 servers name the command that receives the edit.
            message.addText("@set-text #1.description", toAttribute: "upload")
            message.setCompat10(compatible)
            let window = try openMCPEditor(message, in: world)
            defer { window.close() }
            let controller = try XCTUnwrap(window.windowController)
            let text = try XCTUnwrap(controller.value(forKey: "rdTextEditor") as? NSTextView)
            text.string = "unsent edit\nsecond line"

            world.sent = []
            world.connected = false
            controller.perform(NSSelectorFromString("send:"), with: nil)
            XCTAssertEqual(world.sent, [])
            let sheet = try XCTUnwrap(window.attachedSheet, "Send must say that nothing was sent")
            XCTAssertTrue(window.isVisible)
            XCTAssertEqual(text.string, "unsent edit\nsecond line")
            window.endSheet(sheet)

            // Only an MCP 2.1 edit needs the key from a new handshake.
            world.connected = true
            world.negotiated = false
            controller.perform(NSSelectorFromString("send:"), with: nil)
            XCTAssertEqual(world.sent.count, compatible ? 1 : 0)
            XCTAssertEqual(window.attachedSheet == nil, compatible)
            if let sheet = window.attachedSheet { window.endSheet(sheet) }

            world.sent = []
            world.negotiated = true
            controller.perform(NSSelectorFromString("send:"), with: nil)
            XCTAssertNil(window.attachedSheet)
            XCTAssertEqual(world.sent.count, 1)
            XCTAssertTrue(try XCTUnwrap(world.sent.first).contains("unsent edit"))
        }
    }

    func testMCPLocalEditorsCloseWithTheirWorldUnlessTheyHaveUnsentText() throws {
        // #78
        func makeWorld() throws -> MCPConnectableWorld {
            let preferences = RDAtlantisWorldPreferences()
            preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
            return try XCTUnwrap(MCPConnectableWorld(world: preferences, forCharacter: nil,
                                                     withBasePath: "Local editors \(UUID())"))
        }
        weak var closedController: NSWindowController?
        weak var editedController: NSWindowController?
        try autoreleasepool {
            let world = try makeWorld()
            let otherWorld = try makeWorld()
            @MainActor func open(in world: RDAtlantisWorldInstance) throws -> (NSWindow, NSTextView) {
                let message = try XCTUnwrap(MCPMessage(namespace: "dns-org-mud-moo-simpleedit", command: "content"))
                message.addText("Editor \(UUID())", toAttribute: "name")
                message.addText("#1.description", toAttribute: "reference")
                message.addText("string", toAttribute: "type")
                message.addText("draft", toAttribute: "content")
                let window = try openMCPEditor(message, in: world)
                return (window, try XCTUnwrap(window.windowController?.value(forKey: "rdTextEditor") as? NSTextView))
            }
            let (unchanged, _) = try open(in: world)
            let (sent, sentText) = try open(in: world)
            let (edited, editedText) = try open(in: world)
            let (other, _) = try open(in: otherWorld)
            closedController = unchanged.windowController
            editedController = edited.windowController

            sentText.string = "sent text"
            world.connected = true
            sent.windowController?.perform(NSSelectorFromString("send:"), with: nil)
            world.connected = false
            XCTAssertEqual(world.sent.count, 1)
            editedText.string = "unsent text"
            // The message to connect again goes away with the world.
            edited.windowController?.perform(NSSelectorFromString("send:"), with: nil)
            XCTAssertNotNil(edited.attachedSheet)

            world.closeAndRemove()
            XCTAssertFalse(unchanged.isVisible)
            XCTAssertFalse(sent.isVisible)
            XCTAssertTrue(other.isVisible)
            XCTAssertTrue(edited.isVisible)
            XCTAssertEqual(editedText.string, "unsent text")
            XCTAssertEqual(edited.subtitle, "World closed. This edit wasn't sent.")
            let send = try XCTUnwrap(edited.windowController?.value(forKey: "rdSendButton") as? NSButton)
            XCTAssertFalse(send.isEnabled)
            XCTAssertNil(edited.attachedSheet)
            edited.windowController?.perform(NSSelectorFromString("send:"), with: nil)
            XCTAssertNil(edited.attachedSheet)
            XCTAssertEqual(world.sent.count, 1)
            XCTAssertEqual(editedText.string, "unsent text")

            edited.performClose(nil)
            XCTAssertFalse(edited.isVisible)
            otherWorld.closeAndRemove()
            XCTAssertFalse(other.isVisible)
        }
        XCTAssertNil(closedController)
        XCTAssertNil(editedController)
    }

    func testMCPLocalEditorKeepsTextThatDidNotGoOutWhenItsWorldCloses() throws {
        // #78: the connection fails during Send, or takes only part of the edit.
        for fails in [true, false] {
            let preferences = RDAtlantisWorldPreferences()
            preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
            let world = try XCTUnwrap(MCPConnectableWorld(world: preferences, forCharacter: nil,
                                                          withBasePath: "Failed send \(UUID())"))
            let message = try XCTUnwrap(MCPMessage(namespace: "dns-org-mud-moo-simpleedit", command: "content"))
            message.addText("Editor \(UUID())", toAttribute: "name")
            message.addText("#1.description", toAttribute: "reference")
            message.addText("string", toAttribute: "type")
            message.addText("draft", toAttribute: "content")
            let window = try openMCPEditor(message, in: world)
            defer { window.close() }
            let text = try XCTUnwrap(window.windowController?.value(forKey: "rdTextEditor") as? NSTextView)
            text.string = "only copy"

            world.connected = true
            world.disconnectsOnSend = fails
            world.unsentOutput = !fails
            window.windowController?.perform(NSSelectorFromString("send:"), with: nil)
            XCTAssertEqual(world.sent.count, 1)
            XCTAssertEqual(window.attachedSheet != nil, fails, "only a failed send needs a message")

            world.connected = false
            world.closeAndRemove()
            XCTAssertTrue(window.isVisible, "fails: \(fails)")
            XCTAssertNil(window.attachedSheet)
            XCTAssertEqual(text.string, "only copy")
            XCTAssertEqual(window.subtitle, "World closed. This edit wasn't sent.")
        }
    }

    func testAboutWindowReopensWithBuildInformationAndCredits() throws {
        let aboutType = try XCTUnwrap(NSClassFromString("AtlantisAboutBox") as? NSObject.Type)
        let about = autoreleasepool { aboutType.init() }
        let window = try XCTUnwrap(about.value(forKey: "rdAboutBox") as? NSWindow)
        defer { window.close() }
        let display = NSSelectorFromString("display")

        _ = about.perform(display)
        XCTAssertTrue(window.isVisible)
        let version = try XCTUnwrap(about.value(forKey: "rdBuildInfo1") as? NSTextField)
        let release = try XCTUnwrap(about.value(forKey: "rdBuildInfo2") as? NSTextField)
        let credits = try XCTUnwrap(about.value(forKey: "rdCreditInfo") as? NSTextView)
        XCTAssertFalse(version.stringValue.trimmingCharacters(in: .whitespaces).isEmpty)
        XCTAssertTrue(release.stringValue.hasPrefix("Release "))
        XCTAssertTrue(credits.string.contains("Lemuria Windowing Toolkit"))

        window.close()
        XCTAssertFalse(window.isVisible)
        _ = about.perform(display)
        XCTAssertTrue(window.isVisible)
        XCTAssertTrue(about.value(forKey: "rdAboutBox") as? NSWindow === window)
    }

    func testScrollbackProgressSheetPresentsAndHandlesCancel() throws {
        let controllerType = try XCTUnwrap(NSClassFromString("AtlantisProgressSheet") as? NSObject.Type)
        let parent = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.orderFront(nil)
        defer { parent.close() }
        let getter = try XCTUnwrap(class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.keyWindow)))
        let fixtureParent: @convention(block) (NSApplication) -> NSWindow? = { _ in nil }
        let replacement = imp_implementationWithBlock(fixtureParent)
        let original = method_setImplementation(getter, replacement)
        defer {
            method_setImplementation(getter, original)
            imp_removeBlock(replacement)
        }

        for cancel in [false, true] {
            let controller = controllerType.init()
            let openSelector = NSSelectorFromString("openPanel:withMaxValue:forWindow:")
            typealias Open = @convention(c) (NSObject, Selector, NSString, Double, NSWindow) -> Void
            let open = unsafeBitCast(try XCTUnwrap(controller.method(for: openSelector)), to: Open.self)
            open(controller, openSelector, "Preparing log...", 12, parent)
            defer { _ = controller.perform(NSSelectorFromString("closePanel")) }

            let sheet = try XCTUnwrap(controller.value(forKey: "rdProgressSheet") as? NSPanel)
            XCTAssertTrue(parent.attachedSheet === sheet)
            let label = try XCTUnwrap(controller.value(forKey: "rdProgressLabel") as? NSTextField)
            let indicator = try XCTUnwrap(controller.value(forKey: "rdProgressBar") as? NSProgressIndicator)
            XCTAssertEqual(label.stringValue, "Preparing log...")
            XCTAssertFalse(indicator.isIndeterminate)
            XCTAssertEqual(indicator.maxValue, 12)

            if cancel {
                let button = try XCTUnwrap(controller.value(forKey: "rdCancelButton") as? NSButton)
                button.performClick(nil)
            }
            let runSelector = NSSelectorFromString("modalRun")
            typealias Run = @convention(c) (NSObject, Selector) -> ObjCBool
            let run = unsafeBitCast(try XCTUnwrap(controller.method(for: runSelector)), to: Run.self)
            XCTAssertEqual(run(controller, runSelector).boolValue, cancel)
        }
        XCTAssertNil(parent.attachedSheet)
    }

    func testClosedWorldsKeepTheirSavedViewWeight() throws {
        // #15
        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let collection = try XCTUnwrap(controller.worlds())
        let archiveDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let originalDirectory = try XCTUnwrap(collection.value(forKey: "worldDirectory") as? String)
        collection.setValue(archiveDirectory.path, forKey: "worldDirectory")
        let name = "Weight Tests \(UUID())"
        let weightKey = "atlantis.mainview.weight"
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference(7, forKey: weightKey, withCharacter: nil)
        preferences.addCharacter("Heavy")
        preferences.setPreference(9, forKey: weightKey, withCharacter: "Heavy")
        preferences.addCharacter("Plain")
        collection.addWorld(preferences)
        defer {
            collection.removeWorld(preferences)
            collection.setValue(originalDirectory, forKey: "worldDirectory")
            try? FileManager.default.removeItem(at: archiveDirectory)
        }

        // Lemuria asks for the weight when it makes a placeholder.
        func weight(_ path: String) throws -> UInt {
            try XCTUnwrap(RDNestedViewPlaceholder(path: path, forSubviews: nil)).viewWeight()
        }
        let paths = [name, "Heavy@\(name)", "Plain@\(name)"]
        XCTAssertEqual(try paths.map(weight), [7, 9, 1])
        XCTAssertEqual(try weight(name.lowercased()), 7)
        XCTAssertEqual(try weight("\(name):Notepad"), 0)
        XCTAssertEqual(try weight("Unknown \(name)"), 0)

        // The Priority field takes a negative number. It isn't a missing weight.
        preferences.setPreference(-1, forKey: weightKey, withCharacter: nil)

        // An open world reports the same weights.
        for (character, path) in zip([nil, "Heavy", "Plain"], paths) {
            XCTAssertNil(controller.connectedWorld(path))
            let closed = try weight(path)
            let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: character, withBasePath: path))
            XCTAssertNotNil(controller.connectedWorld(path))
            XCTAssertEqual(try weight(path), closed, path)
            world.closeAndRemove()
            XCTAssertNil(controller.connectedWorld(path))
        }
    }

    func testUploadsDecodeUTF8AndLegacyFiles() throws {
        // #60
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(UploadRecordingWorld(world: preferences, forCharacter: nil, withBasePath: "Upload fixture"))
        defer { world.closeAndRemove() }

        func upload(_ contents: Data, asCode: Bool) throws -> [String] {
            let file = directory.appendingPathComponent(UUID().uuidString)
            try contents.write(to: file)
            world.sent = []
            // The test fires the timer itself.
            let uploader: UploadEngine = try XCTUnwrap(asCode
                ? CodeUploader(file: file.path, forWorld: world, atInterval: 1000, withPrefix: nil, suffix: nil)
                : TextfileUploader(file: file.path, forWorld: world, atInterval: 1000, withPrefix: "<", suffix: ">"))
            for _ in 0..<20 { uploader.fireTimer() }
            return world.sent
        }

        let text = "plain\ncafé 日本 😀\n"
        let mark = Data([0xEF, 0xBB, 0xBF])
        for contents in [Data(text.utf8), mark + Data(text.utf8)] {
            XCTAssertEqual(try upload(contents, asCode: false), ["<plain\n>", "<café 日本 😀\n>"])
            XCTAssertEqual(try upload(contents, asCode: true), ["plaincafé 日本 😀"])
        }

        // One byte that isn't UTF-8 makes the whole file a legacy one.
        let legacy = try XCTUnwrap("café\nplain\n".data(using: .macOSRoman))
        XCTAssertEqual(try upload(legacy, asCode: false), ["<café\n>", "<plain\n>"])
        XCTAssertEqual(try upload(legacy, asCode: true), ["caféplain"])
        XCTAssertEqual(try upload(Data(), asCode: false), [])

        // Lines are read 15,998 bytes at a time. Put a character across the
        // boundary at each possible offset.
        for character in ["é", "日", "😀"] {
            for offset in 0...character.utf8.count {
                let line = String(repeating: "a", count: 15998 - offset) + character + "end"
                let pieces = try upload(Data(line.utf8), asCode: false).map { String($0.dropFirst().dropLast()) }
                XCTAssertEqual(pieces.count, 2, "\(character) \(offset)")
                XCTAssertEqual(pieces.joined(), line, "\(character) \(offset)")
                XCTAssertEqual(try upload(Data(line.utf8), asCode: true), [line], "\(character) \(offset)")
            }
        }
    }

    func testWorldCloseSavesAndRemovesItsNotepadInEitherPlacement() throws {
        let manager = RDSpawnViewManager()
        let notesKey = "atlantis.notes.default"
        let archiveDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let collection = try XCTUnwrap(RDPreferenceMainController()?.worlds())
        let originalDirectory = try XCTUnwrap(collection.value(forKey: "worldDirectory") as? String)
        collection.setValue(archiveDirectory.path, forKey: "worldDirectory")
        defer {
            collection.setValue(originalDirectory, forKey: "worldDirectory")
            try? FileManager.default.removeItem(at: archiveDirectory)
        }

        for detached in [false, true] {
            let name = "Notepad Tests \(UUID())"
            let path = "\(name):Notepad"
            let placementKey = "lemuria.viewWindow.\(path)"
            if detached {
                UserDefaults.standard.set("Detached \(name)", forKey: placementKey)
            }
            defer { UserDefaults.standard.removeObject(forKey: placementKey) }

            let preferences = RDAtlantisWorldPreferences()
            preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
            let worldID = try XCTUnwrap(preferences.uuid())
            preferences.setPreference("Previous notes", forKey: notesKey, withCharacter: nil)
            let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                              withBasePath: name))
            defer { world.closeAndRemove() }
            defer {
                // Keep the fixture world alive while cleaning up a legacy detached view.
                if let remaining = manager.view(byPath: path) {
                    manager.removeView(remaining)
                }
            }

            let otherPreferences = RDAtlantisWorldPreferences()
            otherPreferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
            let otherName = "Other World \(UUID())"
            let otherWorld = try XCTUnwrap(RDAtlantisWorldInstance(world: otherPreferences, forCharacter: nil,
                                                                   withBasePath: otherName))
            defer { otherWorld.closeAndRemove() }
            let draft = "Latest notes π\nSecond line"
            let spawn = try XCTUnwrap(world.mainSpawn())
            manager.selectView(spawn)
            let worldWindow = try XCTUnwrap(spawn.view().window)
            world.notesDisplay()
            let notes = try XCTUnwrap(manager.view(byPath: path))
            let editor = try XCTUnwrap((notes as? NSObject)?.value(forKey: "rdNotesText") as? NSTextView)
            XCTAssertEqual(editor.string, "Previous notes")
            let notesWindow = try XCTUnwrap(notes.view().window)
            XCTAssertEqual(notesWindow !== worldWindow, detached)
            editor.string = draft

            world.closeAndRemove()
            XCTAssertNil(manager.view(byPath: path))
            XCTAssertNil(notes.view().window)
            XCTAssertEqual(preferences.preference(forKey: notesKey, withCharacter: nil,
                                                  fallback: false) as? String, draft)
            let savedWorlds = try XCTUnwrap(WorldCollection(worldDirectory: archiveDirectory.path))
            savedWorlds.loadAllWorlds()
            XCTAssertEqual(savedWorlds.world(forUUID: worldID)?.preference(
                forKey: notesKey, withCharacter: nil, fallback: false) as? String, draft)
            XCTAssertNotNil(manager.view(byPath: otherName))
        }
    }

    func testOpenLogRequiresTheActiveWorldsKeyWindow() throws {
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                          withBasePath: "Log dialog fixture"))
        defer { world.closeAndRemove() }
        let spawn = try XCTUnwrap(world.mainSpawn())
        RDSpawnViewManager().selectView(spawn)
        let worldWindow = try XCTUnwrap(spawn.view().window)
        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: spawn))
        let opener = try XCTUnwrap(RDLogOpener(state: state))
        let inactiveState = try XCTUnwrap(AtlantisState(string: nil, inWorld: nil, for: nil))
        let inactiveOpener = try XCTUnwrap(RDLogOpener(state: inactiveState))

        let getter = try XCTUnwrap(class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.keyWindow)))
        var keyWindow: NSWindow?
        let fixtureKeyWindow: @convention(block) (NSApplication) -> NSWindow? = { _ in keyWindow }
        let replacement = imp_implementationWithBlock(fixtureKeyWindow)
        let original = method_setImplementation(getter, replacement)
        defer {
            method_setImplementation(getter, original)
            imp_removeBlock(replacement)
        }

        XCTAssertFalse(opener.openPanel())
        let unrelatedWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 240),
                                       styleMask: [.titled], backing: .buffered, defer: false)
        unrelatedWindow.isReleasedWhenClosed = false
        defer { unrelatedWindow.close() }
        keyWindow = unrelatedWindow
        XCTAssertFalse(opener.openPanel())
        XCTAssertNil(unrelatedWindow.attachedSheet)

        keyWindow = worldWindow
        XCTAssertFalse(inactiveOpener.openPanel())
        XCTAssertNil(worldWindow.attachedSheet)
        weak var sheetOpener: RDLogOpener?
        try autoreleasepool {
            let validOpener = try XCTUnwrap(RDLogOpener(state: state))
            sheetOpener = validOpener
            XCTAssertTrue(validOpener.openPanel())
        }
        XCTAssertNotNil(sheetOpener)
        let sheet = try XCTUnwrap(worldWindow.attachedSheet as? NSSavePanel)
        autoreleasepool { worldWindow.endSheet(sheet, returnCode: .cancel) }
        for _ in 0..<40 where sheetOpener != nil {
            RunLoop.current.run(until: Date().addingTimeInterval(0.025))
        }
        XCTAssertNil(worldWindow.attachedSheet)
        XCTAssertNil(sheetOpener)
    }

    func testSavePanelLogsFollowSymbolicLinks() throws {
        // #70
        let manager = FileManager.default
        let root = manager.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        let picked = root.appendingPathComponent("picked")
        let elsewhere = root.appendingPathComponent("elsewhere")
        for directory in [picked, elsewhere] {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        defer { try? manager.removeItem(at: root) }

        let defaults = try XCTUnwrap(RDAtlantisDefaults())
        let keys = ["atlantis.logsave.type", "atlantis.logsave.directory", "atlantis.logsave.timestamps"]
        let saved = keys.map { defaults.object(forKey: $0) }
        defer { for (key, value) in zip(keys, saved) { defaults.set(value, forKey: key) } }

        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                          withBasePath: "Symlink log fixture"))
        defer { world.closeAndRemove() }
        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: world.mainSpawn()))

        // Answer the alerts instead of showing them.
        var alerts: [String] = []
        var answer = NSApplication.ModalResponse.alertFirstButtonReturn
        let runModal = try XCTUnwrap(class_getInstanceMethod(NSAlert.self, #selector(NSAlert.runModal)))
        let answerModal: @convention(block) (NSAlert) -> Int = { alerts.append($0.messageText); return answer.rawValue }
        let beginSheet = try XCTUnwrap(class_getInstanceMethod(
            NSAlert.self, #selector(NSAlert.beginSheetModal(for:completionHandler:))))
        let recordSheet: @convention(block) (NSAlert, NSWindow, AnyObject?) -> Void = { alert, _, _ in alerts.append(alert.messageText) }
        let originals = [(runModal, method_setImplementation(runModal, imp_implementationWithBlock(answerModal))),
                         (beginSheet, method_setImplementation(beginSheet, imp_implementationWithBlock(recordSheet)))]
        defer { for (method, original) in originals { imp_removeBlock(method_setImplementation(method, original)) } }

        typealias Finish = @convention(c) (AnyObject, Selector, AnyObject, Int, NSWindow?) -> Void
        let selector = NSSelectorFromString("savePanelDidEnd:response:forWindow:")
        let method = try XCTUnwrap(class_getInstanceMethod(RDLogOpener.self, selector))
        let finish = unsafeBitCast(method_getImplementation(method), to: Finish.self)
        func choose(_ url: URL) throws {
            let opener = try XCTUnwrap(RDLogOpener(state: state))
            // The first log type is plain text, which can append.
            let types = NSPopUpButton()
            types.addItem(withTitle: "Text")
            opener.setValue(types, forKey: "rdLogTypes")
            finish(opener, selector, LogSavePanelStub(url), NSApplication.ModalResponse.OK.rawValue, nil)
        }

        for (response, expected) in [(NSApplication.ModalResponse.alertThirdButtonReturn, "original\nadded\n"),
                                     (.alertFirstButtonReturn, "added\n")] {
            alerts = []
            answer = response
            let target = elsewhere.appendingPathComponent("target.txt")
            let link = picked.appendingPathComponent("link.txt")
            try? manager.removeItem(at: link)
            try Data("original\n".utf8).write(to: target)
            try manager.createSymbolicLink(at: link, withDestinationURL: target)

            try choose(link)
            XCTAssertEqual(alerts, ["A log file already exists"])
            let log = try XCTUnwrap(world.logfiles()?.first as? RDLogType, "the log didn't open")
            log.writeString(toFile: "added\n")
            world.removeLogfile(log)
            XCTAssertTrue(log.closeFile())
            XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), expected)
            XCTAssertEqual(try manager.destinationOfSymbolicLink(atPath: link.path), target.path, "the link stays")
            XCTAssertEqual(defaults.string(forKey: "atlantis.logsave.directory"), picked.path)
            XCTAssertEqual(try manager.contentsOfDirectory(atPath: elsewhere.path), ["target.txt"])
        }

        // A dangling link is refused, and its target isn't created.
        alerts = []
        let dangling = picked.appendingPathComponent("dangling.txt")
        try manager.createSymbolicLink(at: dangling, withDestinationURL: elsewhere.appendingPathComponent("missing.txt"))
        try choose(dangling)
        XCTAssertEqual(alerts, ["\u{201C}dangling.txt\u{201D} is a link to a file that can't be found."])
        XCTAssertEqual(world.logfiles()?.count ?? 0, 0)
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: elsewhere.path), ["target.txt"])

        // A folder that can't be written to is named in the error.
        alerts = []
        try manager.setAttributes([.posixPermissions: 0o555], ofItemAtPath: elsewhere.path)
        defer { try? manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: elsewhere.path) }
        try choose(elsewhere.appendingPathComponent("new.txt"))
        let message = try XCTUnwrap(alerts.first)
        XCTAssertTrue(message.contains("permission") && message.contains("elsewhere"), message)
    }

    func testCloseLogsSheetSkipsAnAlreadyClosedSelection() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: "Log close fixture"))
        defer { world.closeAndRemove() }
        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: world.mainSpawn()))
        let parent = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.makeKeyAndOrderFront(nil)
        defer { parent.close() }

        let logs = try (0..<3).map { index in
            let url = directory.appendingPathComponent("log-\(index).txt")
            let log = try XCTUnwrap(RDPlainText(filename: url.path, forSpawn: nil, inWorld: world))
            XCTAssertTrue(log.openFile())
            world.addLogfile(log)
            return log
        }
        weak var sheetOwner: RDLogCloser?
        try autoreleasepool {
            let closer = try XCTUnwrap(RDLogCloser(state: state))
            sheetOwner = closer
            _ = closer.perform(NSSelectorFromString("openPanelForWindow:"), with: parent)
            XCTAssertNotNil(parent.attachedSheet)
        }
        let closer = try XCTUnwrap(sheetOwner)
        let sheet = try XCTUnwrap(parent.attachedSheet)
        defer {
            if parent.attachedSheet === sheet { parent.endSheet(sheet) }
        }
        let table = try XCTUnwrap(closer.value(forKey: "rdTableView") as? NSTableView)
        table.selectRowIndexes(IndexSet([0, 2]), byExtendingSelection: false)
        world.removeLogfile(logs[0])
        XCTAssertEqual(table.numberOfRows, 3)
        XCTAssertTrue(NSApp.sendAction(NSSelectorFromString("closeLogs:"), to: closer, from: nil))

        XCTAssertFalse(logs[0].isOpen())
        XCTAssertTrue(logs[1].isOpen())
        XCTAssertFalse(logs[2].isOpen())
        XCTAssertEqual(world.logfiles()?.count, 1)
        XCTAssertNil(parent.attachedSheet)
    }

    func testSetSpawnPrefixDefaultsToEmptyAndAppliesBeforeSpawnOpens() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_SpawnPrefix") as? BaseAction.Type)
        let action = type.init()
        XCTAssertNotNil(action.actionConfigurationView())
        let path = try XCTUnwrap(action.value(forKey: "rdSpawnPathField") as? NSTextField)
        let prefix = try XCTUnwrap(action.value(forKey: "rdSpawnPrefixField") as? NSTextField)
        XCTAssertEqual(path.stringValue, "")
        XCTAssertEqual(prefix.stringValue, "")

        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                          withBasePath: "Spawn Prefix \(UUID())"))
        defer { world.closeAndRemove() }
        let main = try XCTUnwrap(world.mainSpawn())
        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: main))
        main.setPrefix("main ")
        _ = action.execute(for: state)
        XCTAssertEqual(main.prefix(), "main ")

        func edit(_ field: NSTextField, _ value: String) {
            field.stringValue = value
            action.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                           with: Notification(name: NSText.didEndEditingNotification, object: field))
        }

        edit(path, "Pending")
        _ = action.execute(for: state)
        let pending = try XCTUnwrap(world.spawn(forPath: "Pending", withPreferences: nil))
        XCTAssertEqual(pending.prefix(), "")

        edit(path, "Configured")
        edit(prefix, "say ")
        _ = action.execute(for: state)
        let configured = try XCTUnwrap(world.spawn(forPath: "Configured", withPreferences: nil))
        XCTAssertEqual(configured.prefix(), "say ")
        XCTAssertNotNil(action.actionConfigurationView())
        XCTAssertEqual(path.stringValue, "Configured")
        XCTAssertEqual(prefix.stringValue, "say ")

        edit(prefix, "")
        _ = action.execute(for: state)
        XCTAssertEqual(configured.prefix(), "")
    }

    func testMissingCopyOrMoveDestinationSkipsRoutingAndWarnsOnce() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_TextSpawn") as? BaseAction.Type)
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                          withBasePath: "Missing route \(UUID())"))
        defer { world.closeAndRemove() }
        let spawn = try XCTUnwrap(world.mainSpawn())
        RDSpawnViewManager().selectView(spawn)
        let parent = try XCTUnwrap(spawn.view().window)
        let line = NSMutableAttributedString(string: "Incoming line")
        let state = try XCTUnwrap(AtlantisState(string: line, inWorld: world, for: spawn))
        let destinations = NSAttributedString.Key("RDExtraSpawns")
        let move = NSAttributedString.Key("RDExtraSpawnMove")

        let action = type.init()
        XCTAssertFalse(action.execute(for: state))
        XCTAssertEqual(line.string, "Incoming line")
        XCTAssertTrue(line.attributes(at: 0, effectiveRange: nil).isEmpty)

        // #97: this used to open an alert, which blocked the app when no
        // window could show it as a sheet.
        XCTAssertFalse(action.execute(for: state))
        _ = spawn.controller.outputView.commit()
        let shown = spawn.controller.outputView.string
        XCTAssertEqual(shown.components(separatedBy: "Copy or Move to Spawn skipped").count - 1, 1, shown)
        XCTAssertTrue(shown.contains("%%"), shown)

        line.addAttribute(destinations, value: ["Other destination"], range: NSRange(location: 0, length: line.length))
        line.addAttribute(move, value: true, range: NSRange(location: 0, length: line.length))
        let anotherAction = type.init()
        XCTAssertFalse(anotherAction.execute(for: state))
        XCTAssertEqual(line.attribute(destinations, at: 0, effectiveRange: nil) as? [String], ["Other destination"])
        XCTAssertEqual(line.attribute(move, at: 0, effectiveRange: nil) as? Bool, true)
        RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        XCTAssertNil(parent.attachedSheet)

        XCTAssertNotNil(action.actionConfigurationView())
        let field = try XCTUnwrap(action.value(forKey: "rdSpawnPathField") as? NSTextField)
        let chooser = try XCTUnwrap(action.value(forKey: "rdCopyTextButton") as? NSPopUpButton)
        chooser.selectItem(at: 1)
        XCTAssertTrue(chooser.sendAction(chooser.action, to: chooser.target))
        for path in ["", "Configured"] {
            field.stringValue = path
            NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
            NotificationCenter.default.post(name: NSControl.textDidEndEditingNotification, object: field)
            XCTAssertFalse(action.execute(for: state))
        }
        XCTAssertEqual(line.attribute(destinations, at: 0, effectiveRange: nil) as? [String],
                       ["Other destination", "", "Configured"])
        XCTAssertEqual(line.attribute(move, at: 0, effectiveRange: nil) as? Bool, true)

        weak var releasedView: NSView?
        try autoreleasepool {
            let temporary = type.init()
            releasedView = try XCTUnwrap(temporary.actionConfigurationView())
            XCTAssertNotNil(releasedView)
        }
        XCTAssertNil(releasedView)
    }

    func testClearSpawnPreservesRelativeAndFullPathBehavior() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_ClearSpawn") as? BaseAction.Type)
        let action = type.init()
        XCTAssertNotNil(action.actionConfigurationView())
        let field = try XCTUnwrap(action.value(forKey: "rdActualTargetSpawn") as? NSTextField)
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                          withBasePath: "Clear Scrollback \(UUID())"))
        defer { world.closeAndRemove() }
        let targetName = "Target \(UUID())"
        let target = try XCTUnwrap(world.spawn(forPath: targetName, withPreferences: nil))
        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: world.mainSpawn()))
        let path = try XCTUnwrap(target.viewPath())
        target.appendStringNoTimestamp(NSAttributedString(string: "keep or clear"))
        _ = target.controller.outputView.commit()
        XCTAssertFalse(target.scrollbackData().isEmpty)

        func clear(_ name: String) {
            field.stringValue = name
            action.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                           with: Notification(name: NSText.didEndEditingNotification, object: field))
            _ = action.execute(for: state)
        }

        clear(targetName)
        XCTAssertFalse(target.scrollbackData().isEmpty)
        clear(path)
        XCTAssertTrue(target.scrollbackData().isEmpty)

        weak var releasedView: NSView?
        try autoreleasepool {
            let temporary = type.init()
            releasedView = try XCTUnwrap(temporary.actionConfigurationView())
            XCTAssertNotNil(releasedView)
        }
        XCTAssertNil(releasedView)
    }

    func testFocusSpawnActionReopensWithSavedTarget() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_SpawnFocus") as? BaseAction.Type)
        let action = type.init()
        let configuration = try XCTUnwrap(action.actionConfigurationView())
        let field = try XCTUnwrap(action.value(forKey: "rdActualText") as? NSTextField)
        XCTAssertEqual(field.stringValue, "")

        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let name = "Focus Spawn \(UUID())"
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                          withBasePath: name))
        defer { world.closeAndRemove() }
        let main = try XCTUnwrap(world.mainSpawn())
        let target = try XCTUnwrap(world.spawn(forPath: "Target", withPreferences: nil))
        let manager = RDSpawnViewManager()
        manager.selectView(main)

        field.stringValue = "Target"
        action.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                       with: Notification(name: NSText.didEndEditingNotification, object: field))
        XCTAssertTrue(action.actionConfigurationView() === configuration)
        XCTAssertEqual(field.stringValue, "Target")

        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: main))
        _ = action.execute(for: state)
        XCTAssertTrue(manager.currentFocusedView() as AnyObject? === target)
    }

    func testLineClassActionStartsBlankAndRestoresSavedValues() throws {
        let actionType = try XCTUnwrap(NSClassFromString("Action_LineClass") as? BaseAction.Type)
        let conditionType = try XCTUnwrap(NSClassFromString("Condition_LineClass") as? BaseCondition.Type)
        let action = actionType.init()
        let line = NSMutableAttributedString(string: "Incoming line", attributes: [
            NSAttributedString.Key("RDLineClass"): "previous",
        ])
        let state = try XCTUnwrap(AtlantisState(string: line, inWorld: nil, for: nil))
        let classKey = NSAttributedString.Key("RDLineClass")

        func roundTrip(_ action: BaseAction, legacy: Bool = false) throws -> BaseAction {
            let archiver = NSKeyedArchiver(requiringSecureCoding: false)
            if legacy {
                archiver.setClassName("Action_LineClass", for: BaseAction.self)
            }
            archiver.encode(action, forKey: NSKeyedArchiveRootObjectKey)
            archiver.finishEncoding()
            let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
            unarchiver.requiresSecureCoding = false
            defer { unarchiver.finishDecoding() }
            return try XCTUnwrap(unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? BaseAction)
        }

        func field(for action: BaseAction) throws -> NSTextField {
            XCTAssertNotNil(action.actionConfigurationView())
            return try XCTUnwrap(action.value(forKey: "rdActualText") as? NSTextField)
        }

        let editor = try field(for: action)
        XCTAssertEqual(editor.stringValue, "")
        _ = action.execute(for: state)
        XCTAssertEqual(line.attribute(classKey, at: 0, effectiveRange: nil) as? String, "")

        let legacy = try roundTrip(BaseAction(), legacy: true)
        XCTAssertTrue(legacy.isKind(of: actionType))
        XCTAssertEqual(try field(for: legacy).stringValue, "")
        _ = legacy.execute(for: state)
        XCTAssertEqual(line.attribute(classKey, at: 0, effectiveRange: nil) as? String, "")

        let didEndEditing = NSSelectorFromString("controlTextDidEndEditing:")
        editor.stringValue = "page"
        action.perform(didEndEditing, with: Notification(name: NSText.didEndEditingNotification, object: editor))
        let restored = try roundTrip(action)
        XCTAssertEqual(try field(for: restored).stringValue, "page")
        _ = restored.execute(for: state)
        XCTAssertEqual(line.attribute(classKey, at: 0, effectiveRange: nil) as? String, "page")

        let condition = conditionType.init()
        XCTAssertNotNil(condition.conditionConfigurationView())
        let conditionField = try XCTUnwrap(condition.value(forKey: "rdLineClassField") as? NSTextField)
        conditionField.stringValue = "page"
        condition.perform(didEndEditing, with: Notification(name: NSText.didEndEditingNotification,
                                                           object: conditionField))
        XCTAssertTrue(condition.isTrue(for: state))
    }

    func testSpecificSpawnConfigurationKeepsExactPath() throws {
        let type = try XCTUnwrap(NSClassFromString("Condition_ViewName") as? BaseCondition.Type)
        let condition = type.init()
        let view = try XCTUnwrap(condition.conditionConfigurationView())
        let field = try XCTUnwrap(condition.value(forKey: "rdActualText") as? NSTextField)
        XCTAssertTrue(field.isDescendant(of: view))
        XCTAssertTrue(field.delegate === condition)
        XCTAssertEqual(field.stringValue, "")

        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                          withBasePath: "Specific Spawn \(UUID())"))
        defer { world.closeAndRemove() }
        let target = try XCTUnwrap(world.spawn(forPath: "Target", withPreferences: nil))
        let matching = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: target))
        let other = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: world.mainSpawn()))
        XCTAssertFalse(condition.isTrue(for: matching))

        let path = try XCTUnwrap(target.viewPath())
        field.stringValue = path
        condition.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                          with: Notification(name: NSText.didEndEditingNotification, object: field))
        field.stringValue = ""
        XCTAssertTrue(condition.conditionConfigurationView() === view)
        XCTAssertEqual(field.stringValue, path)
        XCTAssertTrue(condition.isTrue(for: matching))
        XCTAssertFalse(condition.isTrue(for: other))

        weak var releasedView: NSView?
        try autoreleasepool {
            let temporary = type.init()
            releasedView = try XCTUnwrap(temporary.conditionConfigurationView())
            XCTAssertNotNil(releasedView)
        }
        XCTAssertNil(releasedView)
    }

    func testActiveSpawnConfigurationSavesAndRestoresBothChoices() throws {
        let type = try XCTUnwrap(NSClassFromString("Condition_ViewActive") as? BaseCondition.Type)
        let condition = type.init()
        let view = try XCTUnwrap(condition.conditionConfigurationView())
        let chooser = try XCTUnwrap(condition.value(forKey: "rdActivityChooser") as? NSPopUpButton)
        XCTAssertTrue(chooser.isDescendant(of: view))
        XCTAssertEqual(chooser.itemTitles, ["is the active spawn", "is not the active spawn"])
        XCTAssertEqual(chooser.indexOfSelectedItem, 1)

        let inactive = try XCTUnwrap(AtlantisState(string: nil, inWorld: nil, for: nil))
        let active = try XCTUnwrap(AtlantisState(string: nil, inWorld: nil, for: nil))
        inactive.setValue(false, forKey: "rdEventSpawnIsActive")
        active.setValue(true, forKey: "rdEventSpawnIsActive")
        XCTAssertTrue(active.spawnIsActive())
        XCTAssertFalse(inactive.spawnIsActive())

        for (index, matchesActive) in [(0, true), (1, false)] {
            chooser.selectItem(at: index)
            XCTAssertTrue(chooser.sendAction(chooser.action, to: chooser.target))
            XCTAssertEqual(condition.isTrue(for: active), matchesActive)
            XCTAssertEqual(condition.isTrue(for: inactive), !matchesActive)

            let data = try NSKeyedArchiver.archivedData(withRootObject: condition, requiringSecureCoding: false)
            let decoder = try NSKeyedUnarchiver(forReadingFrom: data)
            decoder.requiresSecureCoding = false
            let restored = try XCTUnwrap(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? BaseCondition)
            decoder.finishDecoding()
            XCTAssertNotNil(restored.conditionConfigurationView())
            let restoredChooser = try XCTUnwrap(restored.value(forKey: "rdActivityChooser") as? NSPopUpButton)
            XCTAssertEqual(restoredChooser.indexOfSelectedItem, index)
            XCTAssertEqual(restored.isTrue(for: active), matchesActive)
            XCTAssertEqual(restored.isTrue(for: inactive), !matchesActive)
        }

        weak var releasedView: NSView?
        try autoreleasepool {
            let temporary = type.init()
            releasedView = try XCTUnwrap(temporary.conditionConfigurationView())
            XCTAssertNotNil(releasedView)
        }
        XCTAssertNil(releasedView)
    }

    func testScriptActionEditorRestoresSourceAndLanguage() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_PerlEval") as? BaseAction.Type)
        let action = type.init()
        let view = try XCTUnwrap(action.actionConfigurationView())
        let source = try XCTUnwrap(action.value(forKey: "rdActualText") as? NSTextView)
        let picker = try XCTUnwrap(action.value(forKey: "rdScriptLanguages") as? NSPopUpButton)
        XCTAssertTrue(source.isDescendant(of: view))
        XCTAssertTrue(source.delegate === action)
        XCTAssertTrue(picker.target === action)

        let code = #"say("literal")"#
        source.string = code
        action.perform(NSSelectorFromString("textDidEndEditing:"),
                       with: Notification(name: NSText.didEndEditingNotification, object: source))
        picker.selectItem(withTitle: "Perl")
        action.perform(try XCTUnwrap(picker.action), with: picker)
        source.string = ""
        picker.selectItem(at: -1)
        XCTAssertTrue(action.actionConfigurationView() === view)
        XCTAssertEqual(source.string, code)
        XCTAssertEqual(picker.titleOfSelectedItem, "Perl")

        action.setValue("Unavailable script language", forKey: "rdLanguage")
        XCTAssertTrue(action.actionConfigurationView() === view)
        XCTAssertEqual(picker.indexOfSelectedItem, -1)
        XCTAssertEqual(action.value(forKey: "rdLanguage") as? String, "Unavailable script language")

        weak var releasedView: NSView?
        try autoreleasepool {
            let temporary = type.init()
            releasedView = try XCTUnwrap(temporary.actionConfigurationView())
            XCTAssertNotNil(releasedView)
        }
        XCTAssertNil(releasedView)
    }

    func testStatusTextEditorKeepsTextAndTarget() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_StatusSend") as? BaseAction.Type)
        let action = type.init()
        let view = try XCTUnwrap(action.actionConfigurationView())
        let text = try XCTUnwrap(action.value(forKey: "rdActualText") as? NSTextField)
        let target = try XCTUnwrap(action.value(forKey: "rdActualTargetSpawn") as? NSTextField)
        XCTAssertEqual(text.stringValue, "")
        XCTAssertEqual(target.stringValue, "%{event.spawn}")
        for (field, value) in [(text, "Ready"), (target, "Main")] {
            XCTAssertTrue(field.isDescendant(of: view))
            XCTAssertTrue(field.delegate === action)
            field.stringValue = value
            action.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                           with: Notification(name: NSText.didEndEditingNotification, object: field))
            field.stringValue = ""
        }
        XCTAssertTrue(action.actionConfigurationView() === view)
        XCTAssertEqual(text.stringValue, "Ready")
        XCTAssertEqual(target.stringValue, "Main")

        weak var releasedView: NSView?
        try autoreleasepool {
            let temporary = type.init()
            releasedView = try XCTUnwrap(temporary.actionConfigurationView())
            XCTAssertNotNil(releasedView)
        }
        XCTAssertNil(releasedView)
    }

    func testSubstituteEditorRestoresRegisterAndReplacement() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_Substitute") as? BaseAction.Type)
        let action = type.init()
        let view = try XCTUnwrap(action.actionConfigurationView())
        let register = try XCTUnwrap(action.value(forKey: "rdRegisterField") as? NSTextField)
        let replacement = try XCTUnwrap(action.value(forKey: "rdSubstitutionField") as? NSTextField)
        XCTAssertEqual(register.intValue, 0)
        XCTAssertEqual(replacement.stringValue, "")
        for (field, value) in [(register, "2"), (replacement, "replace me")] {
            XCTAssertTrue(field.isDescendant(of: view))
            XCTAssertTrue(field.delegate === action)
            field.stringValue = value
            action.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                           with: Notification(name: NSText.didEndEditingNotification, object: field))
            field.stringValue = ""
        }
        XCTAssertTrue(action.actionConfigurationView() === view)
        XCTAssertEqual(register.intValue, 2)
        XCTAssertEqual(replacement.stringValue, "replace me")

        weak var releasedView: NSView?
        try autoreleasepool {
            let temporary = type.init()
            releasedView = try XCTUnwrap(temporary.actionConfigurationView())
            XCTAssertNotNil(releasedView)
        }
        XCTAssertNil(releasedView)
    }

    /// Both speech paths start speaking, and a second request stops the
    /// first. This plays brief audio. The delegate checks apply once the
    /// paths use AVSpeechSynthesizer. Utterances queue, so the second
    /// request can start within two seconds only if the first, which takes
    /// several seconds, was stopped. macOS reports the stopped utterance
    /// through didFinish rather than didCancel.
    @MainActor
    func testSpeakTextActionAndScriptBridgeSpeakAndInterrupt() async throws {
        let first = "Atlantis speech test one. This request keeps going for several seconds, " +
            "long enough that it can only end early if the next request interrupts it."
        let second = "Two."
        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: nil, for: nil))
        let type = try XCTUnwrap(NSClassFromString("Action_TextSpeak") as? BaseAction.Type)
        let action = type.init()
        let bridge = ScriptBridge()
        let speakers: [(String, (String) -> Void, () -> AnyObject?)] = [
            ("action", { text in
                action.setValue(text, forKey: "rdString")
                _ = action.execute(for: state)
            }, { action.value(forKey: "rdSpeaker") as AnyObject? }),
            ("bridge", { text in bridge.speakText(text) }, { bridge.value(forKey: "rdSpeaker") as AnyObject? }),
        ]
        for (name, speak, speaker) in speakers {
            speak(first)
            let synthesizer = try XCTUnwrap(speaker(), name)
            let recorder = SpeechRecorder()
            (synthesizer as? AVSpeechSynthesizer)?.delegate = recorder
            for _ in 0..<80 where !(synthesizer.value(forKey: "speaking") as? Bool ?? false) {
                try await Task.sleep(for: .milliseconds(25))
            }
            XCTAssertEqual(synthesizer.value(forKey: "speaking") as? Bool, true, name)

            speak(second)
            let current = try XCTUnwrap(speaker(), name)
            if let av = current as? AVSpeechSynthesizer {
                XCTAssertTrue(av === synthesizer, "\(name) keeps one synthesizer")
                for _ in 0..<80 where !recorder.events.contains("start: \(second)") {
                    try await Task.sleep(for: .milliseconds(25))
                }
                XCTAssertEqual(Array(recorder.events.prefix(2)), ["end: \(first)", "start: \(second)"],
                               "\(name) stops the first request and starts the second promptly")
                av.stopSpeaking(at: .immediate)
                av.delegate = nil
            } else {
                _ = current.perform(NSSelectorFromString("stopSpeaking"))
            }
        }
    }

    private final class SpeechRecorder: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var recorded: [String] = []
        var events: [String] { lock.withLock { recorded } }

        private func record(_ event: String) { lock.withLock { recorded.append(event) } }
        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
            record("start: \(utterance.speechString)")
        }
        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
            record("end: \(utterance.speechString)")
        }
        func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
            record("end: \(utterance.speechString)")
        }
    }

    func testSpeakTextEditorKeepsItsConfiguredText() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_TextSpeak") as? BaseAction.Type)
        let action = type.init()
        let view = try XCTUnwrap(action.actionConfigurationView())
        let field = try XCTUnwrap(action.value(forKey: "rdActualText") as? NSTextField)
        XCTAssertTrue(field.isDescendant(of: view))
        XCTAssertTrue(field.delegate === action)
        XCTAssertEqual(field.stringValue, "")

        field.stringValue = "Speak this text"
        action.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                       with: Notification(name: NSText.didEndEditingNotification, object: field))
        field.stringValue = ""
        XCTAssertTrue(action.actionConfigurationView() === view)
        XCTAssertEqual(field.stringValue, "Speak this text")

        let data = try NSKeyedArchiver.archivedData(withRootObject: action, requiringSecureCoding: false)
        let decoder = try NSKeyedUnarchiver(forReadingFrom: data)
        decoder.requiresSecureCoding = false
        let restored = try XCTUnwrap(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? BaseAction)
        decoder.finishDecoding()
        XCTAssertNotNil(restored.actionConfigurationView())
        let restoredField = try XCTUnwrap(restored.value(forKey: "rdActualText") as? NSTextField)
        XCTAssertEqual(restoredField.stringValue, "Speak this text")

        weak var releasedView: NSView?
        try autoreleasepool {
            let temporary = type.init()
            releasedView = try XCTUnwrap(temporary.actionConfigurationView())
            XCTAssertNotNil(releasedView)
        }
        XCTAssertNil(releasedView)
    }

    func testHighlightActionKeepsConfiguredColors() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_TextHighlight") as? BaseAction.Type)
        let action = type.init()
        let view = try XCTUnwrap(action.actionConfigurationView())
        let foreground = try XCTUnwrap(action.value(forKey: "rdFgColorPicker") as? NSColorWell)
        let background = try XCTUnwrap(action.value(forKey: "rdBgColorPicker") as? NSColorWell)
        let foregroundToggle = try XCTUnwrap(action.value(forKey: "rdFgColorActive") as? NSButton)
        let backgroundToggle = try XCTUnwrap(action.value(forKey: "rdBgColorActive") as? NSButton)
        for (well, toggle, color) in [(foreground, foregroundToggle, NSColor.red),
                                       (background, backgroundToggle, NSColor.blue)] {
            XCTAssertTrue(well.isDescendant(of: view))
            XCTAssertFalse(well.isEnabled)
            XCTAssertTrue(toggle.target === action)
            XCTAssertTrue(well.target === action)
            toggle.state = .on
            action.perform(try XCTUnwrap(toggle.action), with: toggle)
            XCTAssertTrue(well.isEnabled)
            well.color = color
            action.perform(try XCTUnwrap(well.action), with: well)
        }

        let line = NSMutableAttributedString(string: "matched text")
        let state = try XCTUnwrap(AtlantisState(string: line, inWorld: nil, for: nil))
        _ = action.execute(for: state)
        XCTAssertEqual(line.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor, .red)
        XCTAssertEqual(line.attribute(.backgroundColor, at: 0, effectiveRange: nil) as? NSColor, .blue)

        foregroundToggle.state = .off
        action.perform(try XCTUnwrap(foregroundToggle.action), with: foregroundToggle)
        background.color = .green
        XCTAssertTrue(action.actionConfigurationView() === view)
        XCTAssertFalse(foreground.isEnabled)
        XCTAssertEqual(background.color, .blue)
        line.removeAttribute(.foregroundColor, range: NSRange(location: 0, length: line.length))
        _ = action.execute(for: state)
        XCTAssertNil(line.attribute(.foregroundColor, at: 0, effectiveRange: nil))
    }

    func testHighlightActionReleasesItsDetachedEditor() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_TextHighlight") as? BaseAction.Type)
        weak var releasedView: NSView?
        try autoreleasepool {
            let action = type.init()
            let view = try XCTUnwrap(action.actionConfigurationView())
            let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            releasedView = view
            XCTAssertTrue(view.window === window)
            window.contentView = nil
            window.close()
            XCTAssertNil(view.window)
        }
        XCTAssertNil(releasedView)
    }

    func testPatternConditionEditorsRestoreEdits() throws {
        let endEditing = NSSelectorFromString("controlTextDidEndEditing:")
        for className in ["Condition_StringMatch", "Condition_VariableMatch"] {
            let type = try XCTUnwrap(NSClassFromString(className) as? BaseCondition.Type)
            let condition = type.init()
            let view = try XCTUnwrap(condition.conditionConfigurationView())
            let pattern = try XCTUnwrap(condition.value(forKey: "rdActualText") as? NSTextField)
            let chooser = try XCTUnwrap(condition.value(forKey: "rdPatternType") as? NSPopUpButton)
            XCTAssertTrue(pattern.isDescendant(of: view))
            XCTAssertTrue(chooser.isDescendant(of: view))
            XCTAssertTrue(pattern.delegate === condition)
            XCTAssertTrue(chooser.target === condition)

            chooser.selectItem(at: 2)
            condition.perform(try XCTUnwrap(chooser.action), with: chooser)
            pattern.stringValue = "match me"
            condition.perform(endEditing, with: Notification(name: NSText.didEndEditingNotification, object: pattern))
            pattern.stringValue = ""
            chooser.selectItem(at: 0)

            var variableField: NSTextField?
            if className == "Condition_VariableMatch" {
                let field = try XCTUnwrap(condition.value(forKey: "rdActualVariable") as? NSTextField)
                XCTAssertTrue(field.isDescendant(of: view))
                XCTAssertTrue(field.delegate === condition)
                field.stringValue = "temp.health"
                condition.perform(endEditing, with: Notification(name: NSText.didEndEditingNotification, object: field))
                field.stringValue = ""
                variableField = field
            }

            XCTAssertTrue(condition.conditionConfigurationView() === view)
            XCTAssertEqual(pattern.stringValue, "match me")
            XCTAssertEqual(chooser.indexOfSelectedItem, 2)
            if let variableField {
                XCTAssertEqual(variableField.stringValue, "temp.health")
            }
        }
    }

    func testVariableMatchMenuLabelsAgreeWithSavedMatchingBehavior() throws {
        let type = try XCTUnwrap(NSClassFromString("Condition_VariableMatch") as? BaseCondition.Type)
        let condition = type.init()
        XCTAssertNotNil(condition.conditionConfigurationView())
        let chooser = try XCTUnwrap(condition.value(forKey: "rdPatternType") as? NSPopUpButton)
        let variable = try XCTUnwrap(condition.value(forKey: "rdActualVariable") as? NSTextField)
        let pattern = try XCTUnwrap(condition.value(forKey: "rdActualText") as? NSTextField)
        let key = "test.variable"
        for (field, text) in [(variable, key), (pattern, "needle")] {
            field.stringValue = text
            condition.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                              with: Notification(name: NSText.didEndEditingNotification, object: field))
        }

        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: nil, for: nil))
        for (index, label, matchesSubstring) in [(1, "is", false), (2, "contains", true)] {
            chooser.selectItem(at: index)
            condition.perform(try XCTUnwrap(chooser.action), with: chooser)
            XCTAssertEqual(chooser.titleOfSelectedItem, label)

            let data = try NSKeyedArchiver.archivedData(withRootObject: condition, requiringSecureCoding: false)
            let decoder = try NSKeyedUnarchiver(forReadingFrom: data)
            decoder.requiresSecureCoding = false
            let restored = try XCTUnwrap(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? BaseCondition)
            decoder.finishDecoding()
            XCTAssertNotNil(restored.conditionConfigurationView())
            let restoredChooser = try XCTUnwrap(restored.value(forKey: "rdPatternType") as? NSPopUpButton)
            XCTAssertEqual(restoredChooser.indexOfSelectedItem, index)
            XCTAssertEqual(restoredChooser.titleOfSelectedItem, label)

            for candidate in [condition, restored] {
                for (value, matches) in [("needle", true), ("a needle here", matchesSubstring), ("hay", false)] {
                    state.setExtraData(value, forKey: key)
                    XCTAssertEqual(candidate.isTrue(for: state), matches, "\(label) against \(value)")
                }
            }
        }
    }

    func testSetVariableEditorRestoresNameValueAndScope() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_SetTempVar") as? BaseAction.Type)
        let action = type.init()
        let view = try XCTUnwrap(action.actionConfigurationView())
        let name = try XCTUnwrap(action.value(forKey: "rdVariableNameField") as? NSTextField)
        let value = try XCTUnwrap(action.value(forKey: "rdVariableValueField") as? NSTextField)
        let scope = try XCTUnwrap(action.value(forKey: "rdVariableTypeField") as? NSPopUpButton)
        XCTAssertEqual(name.stringValue, "")
        XCTAssertEqual(value.stringValue, "")
        XCTAssertEqual(scope.indexOfSelectedItem, 0)
        for (field, text) in [(name, "fixture"), (value, "sample")] {
            field.stringValue = text
            action.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                           with: Notification(name: NSText.didEndEditingNotification, object: field))
            field.stringValue = ""
        }
        scope.selectItem(at: 2)
        let changeScope = NSSelectorFromString("variableTypeChanged:")
        XCTAssertEqual(scope.action, changeScope)
        XCTAssertTrue(scope.target as AnyObject? === action)
        action.perform(changeScope, with: scope)
        scope.selectItem(at: 0)
        XCTAssertTrue(action.actionConfigurationView() === view)
        XCTAssertEqual(name.stringValue, "fixture")
        XCTAssertEqual(value.stringValue, "sample")
        XCTAssertEqual(scope.indexOfSelectedItem, 2)

        weak var releasedView: NSView?
        try autoreleasepool {
            let temporary = type.init()
            releasedView = try XCTUnwrap(temporary.actionConfigurationView())
            XCTAssertNotNil(releasedView)
        }
        XCTAssertNil(releasedView)
    }

    func testIntervalConditionEditorsKeepEditedIntervals() throws {
        for (className, initialInterval) in [("Condition_ComputerIdle", 600.0),
                                             ("Condition_Timer", 60.0),
                                             ("Condition_WorldIdle", 600.0)] {
            let type = try XCTUnwrap(NSClassFromString(className) as? BaseCondition.Type, className)
            let condition = type.init()
            let view = try XCTUnwrap(condition.conditionConfigurationView(), className)
            let field = try XCTUnwrap(condition.value(forKey: "rdActualText") as? NSTextField, className)
            XCTAssertTrue(field.isDescendant(of: view), className)
            XCTAssertTrue(field.delegate === condition, className)
            XCTAssertEqual(field.doubleValue, initialInterval, className)

            field.doubleValue = 15.5
            condition.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                              with: Notification(name: NSText.didEndEditingNotification, object: field))
            field.doubleValue = 0
            XCTAssertTrue(condition.conditionConfigurationView() === view, className)
            XCTAssertEqual(field.doubleValue, 15.5, className)

            let data = try NSKeyedArchiver.archivedData(withRootObject: condition, requiringSecureCoding: false)
            let decoder = try NSKeyedUnarchiver(forReadingFrom: data)
            decoder.requiresSecureCoding = false
            let restored = try XCTUnwrap(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? BaseCondition)
            decoder.finishDecoding()
            XCTAssertNotNil(restored.conditionConfigurationView(), className)
            let restoredField = try XCTUnwrap(restored.value(forKey: "rdActualText") as? NSTextField, className)
            XCTAssertEqual(restoredField.doubleValue, 15.5, className)

            weak var releasedView: NSView?
            try autoreleasepool {
                let temporary = type.init()
                releasedView = try XCTUnwrap(temporary.conditionConfigurationView(), className)
                XCTAssertNotNil(releasedView, className)
            }
            XCTAssertNil(releasedView, className)
        }
    }

    func testOpenLogKeepsSelectedFormatWithoutPerActionOptions() throws {
        let actionType = try XCTUnwrap(NSClassFromString("Action_OpenLog") as? BaseAction.Type)
        let action = actionType.init()
        let selector = NSSelectorFromString("actionConfigurationView")
        let view = try XCTUnwrap(action.perform(selector)?.takeUnretainedValue() as? NSView)
        let formats = try XCTUnwrap(action.value(forKey: "rdLogTypes") as? NSPopUpButton)
        XCTAssertEqual(formats.titleOfSelectedItem, "Plain Text")
        XCTAssertFalse(view.subviews.compactMap { $0 as? NSButton }.contains { $0.title == "Options" })

        for title in ["HTML", "Plain Text (Formatted)"] {
            XCTAssertNotNil(formats.item(withTitle: title))
            formats.selectItem(withTitle: title)
            action.perform(NSSelectorFromString("logTypeChanged:"), with: formats)
            XCTAssertTrue(action.perform(selector)?.takeUnretainedValue() === view)
            XCTAssertEqual(formats.titleOfSelectedItem, title)
        }

        let defaults = RDAtlantisDefaults()
        let defaultsKey = "log.formatted.defaults"
        let original = defaults.object(forKey: defaultsKey)
        defaults.set(["indent": 5, "wrapchars": 57, "wrap": true], forKey: defaultsKey)
        defer { defaults.set(original, forKey: defaultsKey) }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let filename = try XCTUnwrap(action.value(forKey: "rdFilename") as? NSTextField)
        filename.stringValue = directory.appendingPathComponent("output.txt").path
        action.perform(NSSelectorFromString("controlTextDidEndEditing:"),
                       with: Notification(name: NSText.didEndEditingNotification, object: filename))

        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                          withBasePath: "Open Log \(UUID())"))
        defer { world.closeAndRemove() }
        let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: world.mainSpawn()))
        _ = action.execute(for: state)
        let logger = try XCTUnwrap(world.logfiles()?.first as? RDFormattedText)
        XCTAssertEqual(logger.options()?["wrapchars"] as? Int, 57)
    }

    func testSavedHighBitEncodingIsUsedAndPreferredInCharsetNegotiation() async throws {
        let big5 = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue))
        XCTAssertGreaterThan(big5, UInt(Int32.max))
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        try await waitFor("loopback listener") { (fixture.listener.port?.rawValue ?? 0) > 0 }
        let port = try XCTUnwrap(fixture.listener.port)
        let name = "Big 5 \(UUID())"
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference("127.0.0.1", forKey: "atlantis.world.host", withCharacter: nil)
        preferences.setPreference(Int(port.rawValue), forKey: "atlantis.world.port", withCharacter: nil)
        // The Formatting tab saves encodings as unsigned 32-bit numbers.
        preferences.setPreference(NSNumber(value: UInt32(big5)), forKey: "atlantis.encoding", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.text.linefeed", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        // A wrong negotiation would offer to save its encoding in a modal prompt.
        preferences.setPreference(true, forKey: "atlantis.encoding.negotiationPrompted", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: name))
        defer { world.closeAndRemove() }
        let spawn = try XCTUnwrap(world.mainSpawn())
        let output = spawn.controller.outputView
        let encoding = String.Encoding(rawValue: big5)

        world.connect()
        try await waitFor("session to connect") { fixture.connections.count > 0 && world.isConnected() }
        XCTAssertEqual(world.stringEncoding(), big5)

        fixture.send(try XCTUnwrap("Big5 \u{4f60}\u{597d}\r\n".data(using: encoding)), to: 0)
        try await waitFor("Big 5 text to appear") {
            _ = output.commit()
            return output.string.contains("Big5 \u{4f60}\u{597d}")
        }
        world.processInputString("say \u{4f60}\u{597d}", on: spawn)
        let command = try XCTUnwrap("say \u{4f60}\u{597d}\r\n".data(using: encoding))
        try await waitFor("command bytes to arrive") { fixture.received[0].count >= command.count }
        XCTAssertEqual(fixture.received[0], command)

        // Without UTF-8 or ASCII on offer, the world's own encoding wins.
        let offerStart = fixture.received[0].count
        fixture.send(Data([255, 250, 42, 1] + Array(";EUC-KR;BIG5".utf8) + [255, 240]), to: 0)
        let accepted = Data([255, 250, 42, 2] + Array("BIG5".utf8) + [255, 240])
        try await waitFor("charset reply") { fixture.received[0].count >= offerStart + accepted.count }
        XCTAssertEqual(fixture.received[0].subdata(in: offerStart..<fixture.received[0].count), accepted)
        XCTAssertEqual(world.stringEncoding(), big5)

        world.disconnect()
        try await waitFor("session to disconnect") { !world.isConnected() && fixture.closed.contains(0) }

        // A value archived as a signed 32-bit number selects the same encoding.
        preferences.setPreference(NSNumber(value: Int32(bitPattern: UInt32(big5))),
                                  forKey: "atlantis.encoding", withCharacter: nil)
        world.connect()
        try await waitFor("second session to connect") { fixture.connections.count > 1 && world.isConnected() }
        XCTAssertEqual(world.stringEncoding(), big5)
        world.disconnect()
        try await waitFor("second session to disconnect") { !world.isConnected() && fixture.closed.contains(1) }
    }

    func testControllerSavesProfileArchivesInTheLegacyFormat() throws {
        try XCTSkipUnless(RDAtlantisHasProfile(), "Requires a disposable Atlantis profile")
        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let globals = try XCTUnwrap(controller.globalWorld())
        let markerKey = "atlantis.smoke.archiveMarker"
        let marker = "Archive smoke \(UUID())"
        globals.setPreference(marker, forKey: markerKey, withCharacter: nil)
        defer {
            globals.removePreference(forKey: markerKey, withCharacter: nil)
            controller.saveGlobals()
        }

        controller.saveGlobals()
        controller.saveKeyBindings()
        controller.saveToolbarEvents()

        func decode<Root>(_ name: String, as type: Root.Type) throws -> Root {
            // Decode independently of the app's reader, as an older build would.
            let data = try Data(contentsOf: URL(fileURLWithPath: RDAtlantisStoragePath(name)))
            let decoder = try NSKeyedUnarchiver(forReadingFrom: data)
            decoder.requiresSecureCoding = false
            defer { decoder.finishDecoding() }
            return try XCTUnwrap(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? Root, name)
        }
        let savedGlobals = try decode("globals.awd", as: RDAtlantisWorldPreferences.self)
        XCTAssertEqual(savedGlobals.preference(forKey: markerKey, withCharacter: nil) as? String, marker)
        let hotkeys = try decode("hotkeys.akb", as: HotkeyCollection.self)
        XCTAssertEqual(hotkeys.events()?.count, controller.hotkeyBindings()?.events()?.count)
        let toolbar = try decode("toolbarEvents.atb", as: ToolbarCollection.self)
        XCTAssertEqual(toolbar.events()?.count, controller.toolbarUserEvents()?.events()?.count)

        // The launch reader accepts each file and rejects one of the wrong class.
        XCTAssertNotNil(RDAtlantisReadArchive(RDAtlantisStoragePath("globals.awd"), RDAtlantisWorldPreferences.self))
        XCTAssertNotNil(RDAtlantisReadArchive(RDAtlantisStoragePath("hotkeys.akb"), HotkeyCollection.self))
        XCTAssertNil(RDAtlantisReadArchive(RDAtlantisStoragePath("hotkeys.akb"), ToolbarCollection.self))
    }

    func testAddressBookConfirmsASecondConnection() async throws {
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        try await waitFor("fixture to listen") { (fixture.listener.port?.rawValue ?? 0) > 0 }
        let port = try XCTUnwrap(fixture.listener.port)
        let name = "Address Book copy \(UUID())"
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference("127.0.0.1", forKey: "atlantis.world.host", withCharacter: nil)
        preferences.setPreference(Int(port.rawValue), forKey: "atlantis.world.port", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let worldID = try XCTUnwrap(preferences.uuid())
        defer { RDAtlantisDefaults().removeObject(forKey: "addressbook.expands:\(worldID)") }
        var directories: [URL] = []
        defer { for directory in directories { try? FileManager.default.removeItem(at: directory) } }
        func makeCollection() throws -> WorldCollection {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            directories.append(directory)
            return try XCTUnwrap(WorldCollection(worldDirectory: directory.path))
        }
        let collection = try makeCollection()
        collection.addWorld(preferences)

        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: name))
        defer { world.closeAndRemove() }
        world.connect()
        try await waitFor("first session to connect") { fixture.connections.count == 1 && world.isConnected() }

        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let copyName = "\(name) (2)"
        defer { controller.connectedWorld(copyName)?.closeAndRemove() }
        let book = AddressBook()
        let window = try XCTUnwrap(book.window)
        defer { window.orderOut(nil) }
        book.setWorldCollection(collection)
        window.orderFront(nil)

        func presentConfirmation() throws -> NSView {
            book.focusWorld(preferences, forCharacter: nil)
            book.connectWorld(nil)
            let content = try XCTUnwrap(window.attachedSheet?.contentView)
            func texts(in view: NSView) -> [String] {
                ((view as? NSTextField).map { [$0.stringValue] } ?? []) + view.subviews.flatMap { texts(in: $0) }
            }
            XCTAssertTrue(texts(in: content).contains("Connect Another Copy?"))
            return content
        }
        func click(_ title: String, in content: NSView) throws {
            func findButton(in view: NSView) -> NSButton? {
                if let button = view as? NSButton, button.title == title { return button }
                return view.subviews.lazy.compactMap { findButton(in: $0) }.first
            }
            try XCTUnwrap(findButton(in: content)).performClick(nil)
        }
        func sheetClosed() async -> Bool {
            do { try await waitFor("confirmation to close") { window.attachedSheet == nil } } catch { return false }
            return true
        }

        try click("No", in: try presentConfirmation())
        let declined = await sheetClosed()
        XCTAssertTrue(declined)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(fixture.connections.count, 1)
        XCTAssertNil(controller.connectedWorld(copyName))

        _ = try presentConfirmation()
        book.setWorldCollection(try makeCollection())
        let cancelled = await sheetClosed()
        XCTAssertTrue(cancelled, "Replacing the collection left the confirmation attached")
        if let sheet = window.attachedSheet {
            // Recover from a failed cancellation. The No result never reads the record.
            window.endSheet(sheet, returnCode: .alertSecondButtonReturn)
        }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(fixture.connections.count, 1)
        XCTAssertNil(controller.connectedWorld(copyName))

        book.setWorldCollection(collection)
        try click("Yes", in: try presentConfirmation())
        let accepted = await sheetClosed()
        XCTAssertTrue(accepted)
        try await waitFor("second session to connect") { fixture.connections.count == 2 }
        let copy = try XCTUnwrap(controller.connectedWorld(copyName))
        try await waitFor("copy to report connected") { copy.isConnected() }
        XCTAssertTrue(world.isConnected())
    }

    func testWorldConnectsDisplaysOutputAndReconnects() async throws {
        let environment = ProcessInfo.processInfo.environment
        if let profile = environment["ATLANTIS_SMOKE_PROFILE"] {
            XCTAssertTrue(RDAtlantisHasProfile())
            XCTAssertEqual(Bundle.main.bundleIdentifier, environment["ATLANTIS_SMOKE_BUNDLE_ID"])
            let expected = URL(fileURLWithPath: profile).appendingPathComponent("worlds")
            let actual = URL(fileURLWithPath: RDAtlantisStoragePath("worlds"))
            XCTAssertEqual(actual.resolvingSymlinksInPath().path, expected.resolvingSymlinksInPath().path)
        }
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        try await waitFor("fixture to listen") { (fixture.listener.port?.rawValue ?? 0) > 0 }
        let port = try XCTUnwrap(fixture.listener.port)
        let name = "Smoke \(UUID())"
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference("127.0.0.1", forKey: "atlantis.world.host", withCharacter: nil)
        preferences.setPreference(Int(port.rawValue), forKey: "atlantis.world.port", withCharacter: nil)
        preferences.setPreference(String.Encoding.utf8.rawValue, forKey: "atlantis.encoding", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.text.linefeed", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: name))
        defer { world.closeAndRemove() }
        let spawn = try XCTUnwrap(world.mainSpawn())
        let output = spawn.controller.outputView

        for index in 0..<2 {
            world.connect()
            try await waitFor("session \(index + 1) to connect") {
                fixture.connections.count > index && world.isConnected()
            }

            let banner = "Smoke \(index + 1)"
            fixture.send(Data("\u{1B}[31m\(banner)\u{1B}[0m\r\n\u{1B}[38;2;12;34;".utf8), to: index)
            try await waitFor("banner to appear") {
                _ = output.commit()
                return output.string.contains(banner)
            }
            let prompt = "Prompt \(index + 1)> "
            // Telnet Go Ahead marks the end of a prompt without a trailing newline.
            var promptBytes = Data("56m\(prompt)\u{1B}[0m".utf8)
            promptBytes.append(contentsOf: [255, 249])
            fixture.send(promptBytes, to: index)
            try await waitFor("split prompt to appear") {
                _ = output.commit()
                return output.string.contains(prompt)
            }
            let storage = try XCTUnwrap(output.textStorage)
            let location = (storage.string as NSString).range(of: prompt).location
            let color = try XCTUnwrap(storage.attribute(.foregroundColor, at: location, effectiveRange: nil) as? NSColor)
            let rgb = try XCTUnwrap(color.usingColorSpace(.sRGB))
            XCTAssertEqual(rgb.redComponent, 12.0 / 255.0, accuracy: 0.01)
            XCTAssertEqual(rgb.greenComponent, 34.0 / 255.0, accuracy: 0.01)
            XCTAssertEqual(rgb.blueComponent, 56.0 / 255.0, accuracy: 0.01)

            world.processInputString("say smoke", on: spawn)
            world.processInputString("say café", on: spawn)
            let expected = Data("say smoke\r\nsay café\r\n".utf8)
            try await waitFor("command bytes to arrive") {
                fixture.received[index].count >= expected.count
            }
            XCTAssertEqual(fixture.received[index], expected)
            world.disconnect()
            try await waitFor("session \(index + 1) to disconnect") {
                !world.isConnected() && fixture.closed.contains(index)
            }
            XCTAssertEqual(fixture.received[index], expected)
        }
    }

    private func waitFor(_ description: String, condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                throw SmokeError.timeout(description)
            }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    /// This fork ships no update feed. Check for Updates explains that
    /// instead of starting Sparkle.
    @MainActor
    func testUpdateFeedIsDisabledAndCheckForUpdatesExplainsWhy() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        XCTAssertNil(info["SUFeedURL"])
        XCTAssertNil(info["SUPublicEDKey"])

        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let item = try XCTUnwrap(NSApp.mainMenu?.items.lazy.compactMap { $0.submenu }
            .flatMap(\.items).first { $0.action == NSSelectorFromString("checkForUpdates:") })
        XCTAssertTrue(item.target === controller)

        let selector = NSSelectorFromString("updatesUnavailableAlert")
        XCTAssertTrue(controller.responds(to: selector))
        guard controller.responds(to: selector) else { return }
        let alert = try XCTUnwrap(controller.perform(selector)?.takeUnretainedValue() as? NSAlert)
        XCTAssertEqual(alert.alertStyle, .informational)
        XCTAssertEqual(alert.messageText, "Updates Are Not Available")
        XCTAssertTrue(alert.informativeText.contains("pre-production fork"))
        XCTAssertTrue(alert.informativeText.contains("building the project from source"))
        XCTAssertEqual(alert.buttons.map(\.title), ["OK"])
    }

    private enum SmokeError: LocalizedError {
        case timeout(String)

        var errorDescription: String? {
            switch self {
            case .timeout(let description): return "Timed out waiting for \(description)"
            }
        }
    }
}

private final class MCPConnectableWorld: RDAtlantisWorldInstance {
    var sent: [String] = []
    var connected = false
    var disconnectsOnSend = false
    var unsentOutput = false

    override func isConnected() -> Bool { connected }
    override func mcpNegotiated() -> Bool { connected }
    override func hasUnsentOutput() -> Bool { unsentOutput }
    override func send(_ string: String!) {
        sent.append(string)
        if disconnectsOnSend { connected = false }
    }
}

private final class UploadRecordingWorld: RDAtlantisWorldInstance {
    var sent: [String] = []

    // #127: uploads need a connection.
    override func isConnected() -> Bool { true }
    override func send(_ string: String!) { sent.append(string) }
}

private final class MCPRecordingWorld: RDAtlantisWorldInstance {
    var sent: [String] = []
    var connected = true
    var negotiated = true

    override func isConnected() -> Bool { connected }
    override func mcpNegotiated() -> Bool { negotiated }
    override func send(_ string: String!) { sent.append(string) }
    override func mcpSessionKey() -> String! { "mcpkey" }
    override func closeAndRemove() {}
}

/// Stands in for the save panel a log was chosen in.
private final class LogSavePanelStub: NSObject {
    private let selection: URL

    init(_ selection: URL) { self.selection = selection }

    @objc(URL) func selectedURL() -> URL { selection }
}
