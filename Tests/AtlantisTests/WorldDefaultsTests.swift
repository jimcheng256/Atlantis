import AppKit
import XCTest
@testable import Atlantis

final class WorldDefaultsTests: XCTestCase {
    @MainActor
    func testGlobalDefaultsCommitKeepsStatusBarAndHighBitCodepage() throws {
        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let global = try XCTUnwrap(controller.globalWorld())
        let keys = ["atlantis.mainview.statusBar", "atlantis.encoding", "atlantis.spawns"]
        let original = keys.map { global.preference(forKey: $0, withCharacter: nil, fallback: false) }
        let wasDirty = global.dirty()
        defer {
            for (key, value) in zip(keys, original) {
                if let value {
                    global.setPreference(value, forKey: key, withCharacter: nil)
                } else {
                    global.removePreference(forKey: key, withCharacter: nil)
                }
            }
            global.setDirty(wasDirty)
        }
        let encoding = String.Encoding.utf16BigEndian.rawValue
        global.setPreference(false, forKey: keys[0], withCharacter: nil)
        global.setPreference(NSNumber(value: UInt32(encoding)), forKey: keys[1], withCharacter: nil)
        global.removePreference(forKey: keys[2], withCharacter: nil)

        let editor = RDCreateGlobalWorldConfigurationEditor()
        editor.commitAll()

        XCTAssertEqual(global.preference(forKey: keys[0], withCharacter: nil, fallback: false) as? Bool, false)
        XCTAssertEqual((global.preference(forKey: keys[1], withCharacter: nil, fallback: false) as? NSNumber)?.uintValue, encoding)
        editor.finishEditing()
    }

    @MainActor
    func testMainTabLegacyMCPEditCheckboxSavesWorldWide() throws {
        // #28: keyless MCP 1.0 edits are off unless the world turns them on.
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference("MCP fixture", forKey: "atlantis.world.name", withCharacter: nil)
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let (tabs, window) = try showEditor(editor, selecting: "Main")
        defer { window.close() }
        let main = try configurationPage(editor, named: "Main")
        let checkbox = try XCTUnwrap(main.value(forKey: "rdMcpLegacyEdit") as? NSButton)
        XCTAssertEqual(checkbox.title, "Allow MCP 1.0 editing without a session key.")
        XCTAssertEqual(checkbox.state, .off)
        let view = try XCTUnwrap(main.configTabView())
        XCTAssertTrue(view.bounds.contains(checkbox.convert(checkbox.bounds, to: view)), "\(checkbox.frame) in \(view.bounds)")
        XCTAssertNotNil(tabs)

        checkbox.performClick(nil)
        XCTAssertEqual(preferences.preference(forKey: "atlantis.mcp.legacyEdit", withCharacter: nil, fallback: false) as? Bool, true)

        preferences.setPreference(false, forKey: "atlantis.mcp.legacyEdit", withCharacter: nil)
        XCTAssertEqual(checkbox.state, .off, "the checkbox follows the saved setting")
        editor.finishEditing()
        XCTAssertEqual(preferences.preference(forKey: "atlantis.mcp.legacyEdit", withCharacter: nil, fallback: false) as? Bool, false)
    }

    @MainActor
    func testMainTabDiscardsDraftOnConnectionStatsUpdate() throws {
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference("Main fixture", forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference("saved.example", forKey: "atlantis.world.host", withCharacter: nil)
        preferences.setPreference(4000, forKey: "atlantis.world.port", withCharacter: nil)
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let (_, window) = try showEditor(editor, selecting: "Main")
        defer { window.close() }
        let main = try configurationPage(editor, named: "Main")
        let host = try XCTUnwrap(main.value(forKey: "rdHostName") as? NSTextField)
        let port = try XCTUnwrap(main.value(forKey: "rdHostPort") as? NSTextField)
        host.stringValue = "draft.example"
        port.stringValue = "5000"

        preferences.setPreference(1, forKey: "atlantis.stats.totalConnections", withCharacter: nil)

        XCTAssertEqual(host.stringValue, "saved.example")
        XCTAssertEqual(port.stringValue, "4000")
        editor.finishEditing()
        XCTAssertEqual(preferences.preference(forKey: "atlantis.world.host", withCharacter: nil, fallback: false) as? String,
                       "saved.example")
    }

    @MainActor
    func testFormattingTabDiscardsDraftOnUnrelatedUpdate() throws {
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference("Formatting fixture", forKey: "atlantis.world.name", withCharacter: nil)
        let utf8 = Int(String.Encoding.utf8.rawValue)
        preferences.setPreference(NSNumber(value: UInt32(utf8)), forKey: "atlantis.encoding", withCharacter: nil)
        preferences.setPreference(4, forKey: "atlantis.formatting.indent", withCharacter: nil)
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let (_, window) = try showEditor(editor, selecting: "Formatting")
        defer { window.close() }
        let formatting = try configurationPage(editor, named: "Formatting")
        let codepage = try XCTUnwrap(formatting.value(forKey: "rdCodepage") as? NSPopUpButton)
        let indent = try XCTUnwrap(formatting.value(forKey: "rdIndent") as? NSTextField)
        XCTAssertTrue(codepage.selectItem(withTag: Int(String.Encoding.isoLatin1.rawValue)))
        indent.stringValue = "9"

        preferences.setPreference(false, forKey: "atlantis.mainview.statusBar", withCharacter: nil)

        XCTAssertEqual(codepage.selectedItem?.tag, utf8)
        XCTAssertEqual(indent.stringValue, "4")
        editor.finishEditing()
    }

    @MainActor
    func testEventAndAliasTabsAdoptExternalRemovals() throws {
        for key in ["atlantis.events", "atlantis.aliases"] {
            let preferences = RDAtlantisWorldPreferences()
            preferences.setPreference("Removal fixture", forKey: "atlantis.world.name", withCharacter: nil)
            let collection = EventCollection()
            collection.addEvent(WorldEvent())
            preferences.setPreference(collection, forKey: key, withCharacter: nil)
            let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))

            preferences.removePreference(forKey: key, withCharacter: nil)
            editor.finishEditing()

            XCTAssertNil(preferences.preference(forKey: key, withCharacter: nil, fallback: false), key)
        }
    }

    @MainActor
    func testEventAndAliasTabsKeepFirstCollectionsThroughAnUnrelatedUpdate() throws {
        for (key, tabName, ivar) in [("atlantis.events", "Events", "rdEvents"), ("atlantis.aliases", "Aliases", "rdAliases")] {
            let preferences = RDAtlantisWorldPreferences()
            preferences.setPreference("First collection fixture", forKey: "atlantis.world.name", withCharacter: nil)
            let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
            let tab = try configurationPage(editor, named: tabName)
            let draft = try XCTUnwrap(tab.value(forKey: ivar) as? EventCollection)
            draft.addEvent(WorldEvent())

            preferences.setPreference(1, forKey: "atlantis.stats.totalConnections", withCharacter: nil)
            editor.finishEditing()

            let saved = preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? EventCollection
            XCTAssertTrue(saved === draft, key)
        }
    }

    @MainActor
    private func infoFixture() throws -> (RDAtlantisWorldPreferences, WorldConfigurationEditor, NSTabView, NSWindow,
                                          WorldConfigurationTab, NSImage) {
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference("Info fixture", forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference("https://saved.example", forKey: "atlantis.world.website", withCharacter: nil)
        preferences.setPreference("Saved description", forKey: "atlantis.world.description", withCharacter: nil)
        preferences.setPreference(NSImage(size: NSSize(width: 16, height: 16)), forKey: "atlantis.info.icon", withCharacter: nil)
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let (tabs, window) = try showEditor(editor, selecting: "Info")
        let info = try configurationPage(editor, named: "Info")
        let website = try XCTUnwrap(info.value(forKey: "rdWebsite") as? NSTextField)
        let description = try XCTUnwrap(info.value(forKey: "rdDescription") as? NSTextView)
        let icon = try XCTUnwrap(info.value(forKey: "rdIconWell") as? NSImageView)
        let draftIcon = NSImage(size: NSSize(width: 32, height: 32))
        website.stringValue = "https://draft.example"
        description.string = "Draft description"
        icon.image = draftIcon
        return (preferences, editor, tabs, window, info, draftIcon)
    }

    @MainActor
    private func assertInfoDraftSaved(_ preferences: RDAtlantisWorldPreferences, icon: NSImage,
                                      file: StaticString = #filePath, line: UInt = #line) {
        func saved(_ key: String) -> Any? { preferences.preference(forKey: key, withCharacter: nil, fallback: false) }
        XCTAssertEqual(saved("atlantis.world.website") as? String, "https://draft.example", file: file, line: line)
        XCTAssertEqual(saved("atlantis.world.description") as? String, "Draft description", file: file, line: line)
        XCTAssertTrue(saved("atlantis.info.icon") as? NSImage === icon, file: file, line: line)
    }

    @MainActor
    func testInfoTabSwitchSavesEveryChangedField() throws {
        let (preferences, editor, tabs, window, _, icon) = try infoFixture()
        defer { window.close() }

        tabs.selectTabViewItem(try XCTUnwrap(tabs.tabViewItems.first { $0.label == "Main" }))

        assertInfoDraftSaved(preferences, icon: icon)
        editor.finishEditing()
    }

    @MainActor
    func testInfoCommitOutsideASyncUpdateSavesEveryChangedField() throws {
        let (preferences, editor, _, window, info, icon) = try infoFixture()
        defer { window.close() }

        // The website save posts an update that reloads the tab before the rest is saved.
        info.finalCommit()

        assertInfoDraftSaved(preferences, icon: icon)
        editor.finishEditing()
    }

    @MainActor
    func testWorldVariablesDiscardsDraftWhenVariablesAreSavedElsewhere() throws {
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference("Variables fixture", forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference(["a": "1"], forKey: "atlantis.userconf", withCharacter: nil)
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let (_, window) = try showEditor(editor, selecting: "User Variables")
        defer { window.close() }
        let variables = try configurationPage(editor, named: "User Variables")
        let table = try XCTUnwrap(variables.value(forKey: "rdUserConfTable") as? NSTableView)
        let valueColumn = try XCTUnwrap(table.tableColumns.first { $0.identifier.rawValue == "userconfValue" })
        let source = try XCTUnwrap(variables as? NSTableViewDataSource)
        source.tableView?(table, setObjectValue: "edited", for: valueColumn, row: 0)
        XCTAssertEqual(source.tableView?(table, objectValueFor: valueColumn, row: 0) as? String, "edited")

        preferences.setPreference(["a": "1", "b": "2"], forKey: "atlantis.userconf", withCharacter: nil)

        XCTAssertEqual(table.numberOfRows, 2)
        editor.finishEditing()
        XCTAssertEqual(preferences.preference(forKey: "atlantis.userconf", withCharacter: nil, fallback: false)
                       as? [String: String], ["a": "1", "b": "2"])
    }

    @MainActor
    func testSpawnEditorDiscardsDraftAndReplacesRecordsOnUnrelatedUpdate() throws {
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference("Spawn draft fixture", forKey: "atlantis.world.name", withCharacter: nil)
        let record = try XCTUnwrap(RDSpawnConfigRecord(
            path: "Child", forPatterns: nil, withExceptions: nil,
            weight: 1, defaultsActive: true, activePatterns: nil, maxLines: 0,
            prefix: nil, statusBar: true))
        preferences.setPreference(["Child": record], forKey: "atlantis.spawns", withCharacter: nil)
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let spawns = try configurationPage(editor, named: "Spawns")
        let root = try XCTUnwrap(spawns.value(forKey: "rdRootSpawn") as? NSObject)
        let child = try XCTUnwrap((root.value(forKey: "subSpawns") as? [NSObject])?.first)
        child.setValue(7, forKey: "weight")

        preferences.setPreference(1, forKey: "atlantis.stats.totalConnections", withCharacter: nil)

        let current = try XCTUnwrap((root.value(forKey: "subSpawns") as? [NSObject])?.first)
        XCTAssertFalse(current === child)
        XCTAssertEqual(current.value(forKey: "weight") as? Int, 1)
        editor.finishEditing()
        let saved = try XCTUnwrap(preferences.preference(forKey: "atlantis.spawns", withCharacter: nil, fallback: false)
                                  as? [String: RDSpawnConfigRecord])
        XCTAssertEqual(saved["Child"]?.weight(), 1)
    }

    @MainActor
    func testOpeningSpawnEditorKeepsHiddenStatusBars() throws {
        for hasChildSpawn in [false, true] {
            let preferences = RDAtlantisWorldPreferences()
            preferences.setPreference("Status bar fixture", forKey: "atlantis.world.name", withCharacter: nil)
            preferences.setPreference(false, forKey: "atlantis.mainview.statusBar", withCharacter: nil)
            if hasChildSpawn {
                let record = try XCTUnwrap(RDSpawnConfigRecord(
                    path: "Child", forPatterns: nil, withExceptions: nil,
                    weight: 1, defaultsActive: true, activePatterns: nil, maxLines: 0,
                    prefix: nil, statusBar: false))
                preferences.setPreference(["Child": record], forKey: "atlantis.spawns", withCharacter: nil)
                XCTAssertFalse(record.statusBar())
            }

            let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
            let tabs = try XCTUnwrap(editor.configView() as? NSTabView)
            tabs.selectTabViewItem(withIdentifier: "Spawns")
            editor.finishEditing()

            let rootVisible = try XCTUnwrap(preferences.preference(forKey: "atlantis.mainview.statusBar",
                                                                  withCharacter: nil, fallback: false) as? Bool)
            XCTAssertFalse(rootVisible)
            if hasChildSpawn {
                let saved = try XCTUnwrap(preferences.preference(forKey: "atlantis.spawns", withCharacter: nil,
                                                                 fallback: false) as? [String: RDSpawnConfigRecord])
                XCTAssertFalse(try XCTUnwrap(saved["Child"]).statusBar())
            }
        }
    }

    @MainActor
    func testUnrelatedUpdateWhileEditingAnUnsavedRowIsSafe() throws {
        // #71: Add doesn't save the new row, so an unrelated update reloads a
        // shorter list while that row is selected or being edited.
        func pattern(_ item: Any?) -> String? {
            ((item as? NSObject)?.value(forKey: "pattern") as? RDStringPattern)?.pattern()
        }
        for editing in ["table", "field", "none"] {
            let preferences = RDAtlantisWorldPreferences()
            preferences.setPreference("Fixture", forKey: "atlantis.world.name", withCharacter: nil)
            preferences.setPreference("host.example", forKey: "atlantis.world.host", withCharacter: nil)
            preferences.setPreference(4201, forKey: "atlantis.world.port", withCharacter: nil)
            let highlightType = try XCTUnwrap(NSClassFromString("HighlightEvent") as? NSObject.Type)
            let saved = highlightType.init()
            saved.setValue(RDStringPattern(string: "saved", type: Int32(RDPatternContains)), forKey: "pattern")
            preferences.setPreference([saved], forKey: "atlantis.highlights", withCharacter: nil)
            preferences.setPreference(["name": "value"], forKey: "atlantis.userconf", withCharacter: nil)

            for tab in ["Highlights", "User Variables"] {
                let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
                let tabs = try XCTUnwrap(editor.configView() as? NSTabView)
                let page = try configurationPage(editor, named: tab)
                let window = NSWindow(contentRect: tabs.frame, styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = tabs
                window.makeKeyAndOrderFront(nil)
                defer { window.close() }
                tabs.selectTabViewItem(withIdentifier: tab)

                let isHighlight = tab == "Highlights"
                let table = try XCTUnwrap(page.value(forKey: isHighlight ? "rdHighlightsTable" : "rdUserConfTable") as? NSTableView)
                page.perform(NSSelectorFromString(isHighlight ? "addHighlight:" : "addButton:"), with: nil)
                XCTAssertEqual(table.numberOfRows, 2, tab)
                XCTAssertEqual(table.selectedRow, 1, tab)
                if editing == "table" {
                    let column = table.column(withIdentifier: NSUserInterfaceItemIdentifier(isHighlight ? "highlightPattern" : "userconfValue"))
                    table.editColumn(column, row: 1, with: nil, select: true)
                    XCTAssertEqual(table.editedRow, 1, tab)
                    (window.firstResponder as? NSText)?.string = "typed"
                } else if editing == "field", isHighlight {
                    let field = try XCTUnwrap(page.value(forKey: "rdHighlightPattern") as? NSTextField)
                    XCTAssertTrue(window.makeFirstResponder(field))
                    (window.firstResponder as? NSText)?.string = "typed"
                }

                preferences.setPreference("unrelated", forKey: "atlantis.world.description", withCharacter: nil)
                XCTAssertTrue(window.makeFirstResponder(nil), "\(tab) \(editing)")
                window.displayIfNeeded()
                if isHighlight {
                    let field = try XCTUnwrap(page.value(forKey: "rdHighlightPattern") as? NSTextField)
                    XCTAssertEqual(table.numberOfRows, 2, editing)
                    XCTAssertEqual(table.selectedRow, 1, editing)
                    XCTAssertEqual(field.stringValue, editing == "none" ? "" : "typed", editing)
                    for action in ["toggleForeground:", "toggleBackground:", "changePatternType:", "changeColor:"] {
                        page.perform(NSSelectorFromString(action), with: nil)
                    }
                }
                if isHighlight {
                    // Another writer replaces the list while its last row is edited.
                    table.editColumn(table.column(withIdentifier: NSUserInterfaceItemIdentifier("highlightPattern")),
                                     row: 1, with: nil, select: true)
                    (window.firstResponder as? NSText)?.string = "stale"
                    preferences.setPreference([saved], forKey: "atlantis.highlights", withCharacter: nil)
                    window.displayIfNeeded()
                    XCTAssertEqual(table.numberOfRows, 1, editing)
                    let remove = try XCTUnwrap(page.value(forKey: "rdRemoveHighlightButton") as? NSButton)
                    XCTAssertEqual(remove.isEnabled, table.selectedRow == 0, editing)
                }
                page.finalCommit()
                editor.finishEditing()
            }
            let highlights = preferences.preference(forKey: "atlantis.highlights", withCharacter: nil) as? [Any]
            XCTAssertEqual(highlights?.compactMap(pattern), ["saved"], editing)
        }
    }

    @MainActor
    func testVariableAndHighlightViewsReleaseAfterSavingOnEditorTeardown() throws {
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(["key": "original"], forKey: "atlantis.userconf", withCharacter: nil)
        weak var variablesView: NSView?
        weak var highlightsView: NSView?
        try autoreleasepool {
            let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
            let tabs = try XCTUnwrap(editor.configView() as? NSTabView)
            let window = NSWindow(contentRect: tabs.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = tabs
            defer {
                window.contentView = nil
                window.close()
            }
            let pages = try XCTUnwrap(editor.value(forKey: "rdConfigPages") as? [WorldConfigurationTab])
            let variables = try XCTUnwrap(pages.first { $0.configTabName() == "User Variables" })
            let highlights = try XCTUnwrap(pages.first { $0.configTabName() == "Highlights" } as? WorldHighlightEditor)
            variablesView = try XCTUnwrap(variables.configTabView())
            highlightsView = try XCTUnwrap(highlights.configTabView())

            tabs.selectTabViewItem(withIdentifier: "User Variables")
            let variablesTable = try XCTUnwrap(variables.value(forKey: "rdUserConfTable") as? NSTableView)
            let valueColumn = try XCTUnwrap(variablesTable.tableColumns.first { $0.identifier.rawValue == "userconfValue" })
            variablesTable.dataSource?.tableView?(variablesTable, setObjectValue: "edited", for: valueColumn, row: 0)

            tabs.selectTabViewItem(withIdentifier: "Highlights")
            highlights.addHighlight(nil)
            let highlightsTable = try XCTUnwrap(highlights.value(forKey: "rdHighlightsTable") as? NSTableView)
            let patternColumn = try XCTUnwrap(highlightsTable.tableColumns.first { $0.identifier.rawValue == "highlightPattern" })
            highlightsTable.dataSource?.tableView?(highlightsTable, setObjectValue: "edited pattern", for: patternColumn, row: 0)
            editor.finishEditing()
        }

        XCTAssertEqual(preferences.preference(forKey: "atlantis.userconf", withCharacter: nil) as? [String: String],
                       ["key": "edited"])
        let savedHighlights = try XCTUnwrap(preferences.preference(forKey: "atlantis.highlights", withCharacter: nil) as? [NSObject])
        let savedPattern = try XCTUnwrap(savedHighlights.first?.value(forKey: "pattern") as? NSObject)
        XCTAssertEqual(savedPattern.value(forKey: "pattern") as? String, "edited pattern")
        XCTAssertNil(variablesView)
        XCTAssertNil(highlightsView)
    }

    @MainActor
    func testWorldVariablesAdoptsAnExternalRemoval() throws {
        let preferences = RDAtlantisWorldPreferences()
        let key = "atlantis.userconf"
        preferences.setPreference(["saved": "before removal"], forKey: key, withCharacter: nil)
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let variables = try configurationPage(editor, named: "User Variables")
        let table = try XCTUnwrap(variables.value(forKey: "rdUserConfTable") as? NSTableView)
        XCTAssertEqual(table.numberOfRows, 1)

        preferences.removePreference(forKey: key, withCharacter: nil)

        XCTAssertEqual(table.numberOfRows, 0)
        editor.finishEditing()
        let saved = preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? [String: String]
        XCTAssertEqual(saved ?? [:], [:])
    }

    @MainActor
    func testWorldVariablesKeepsFirstVariablesThroughAnUnrelatedUpdate() throws {
        let preferences = RDAtlantisWorldPreferences()
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let (_, window) = try showEditor(editor, selecting: "User Variables")
        defer { window.close() }
        let variables = try configurationPage(editor, named: "User Variables")
        let table = try XCTUnwrap(variables.value(forKey: "rdUserConfTable") as? NSTableView)
        variables.perform(NSSelectorFromString("addButton:"), with: nil)
        window.makeFirstResponder(window)
        XCTAssertEqual(table.numberOfRows, 1)

        preferences.setPreference(1, forKey: "atlantis.stats.totalConnections", withCharacter: nil)

        XCTAssertEqual(table.numberOfRows, 1)
        editor.finishEditing()
        XCTAssertEqual(preferences.preference(forKey: "atlantis.userconf", withCharacter: nil, fallback: false)
                       as? [String: String], ["<name>": "<value>"])
    }

    @MainActor
    func testMainAndInfoViewsReleaseAfterSavingOnEditorTeardown() throws {
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference("Saved world", forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference("Saved description", forKey: "atlantis.world.description", withCharacter: nil)
        weak var mainView: NSView?
        weak var infoView: NSView?
        try autoreleasepool {
            let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
            let tabs = try XCTUnwrap(editor.configView() as? NSTabView)
            let window = NSWindow(contentRect: tabs.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = tabs
            defer {
                window.contentView = nil
                window.close()
            }
            let pages = try XCTUnwrap(editor.value(forKey: "rdConfigPages") as? [WorldConfigurationTab])
            let main = try XCTUnwrap(pages.first { $0.configTabName() == "Main" })
            let info = try XCTUnwrap(pages.first { $0.configTabName() == "Info" })
            mainView = try XCTUnwrap(main.configTabView())
            infoView = try XCTUnwrap(info.configTabView())
            let name = try XCTUnwrap(main.value(forKey: "rdWorldName") as? NSTextField)
            let description = try XCTUnwrap(info.value(forKey: "rdDescription") as? NSTextView)
            XCTAssertEqual(name.stringValue, "Saved world")
            XCTAssertEqual(description.string, "Saved description")
            XCTAssertTrue(name.delegate === main)
            XCTAssertTrue(description.delegate === info)

            tabs.selectTabViewItem(withIdentifier: "Main")
            name.stringValue = "Edited world"
            tabs.selectTabViewItem(withIdentifier: "Info")
            description.string = "Edited description"
            editor.finishEditing()
        }

        XCTAssertEqual(preferences.preference(forKey: "atlantis.world.name", withCharacter: nil) as? String, "Edited world")
        XCTAssertEqual(preferences.preference(forKey: "atlantis.world.description", withCharacter: nil) as? String,
                       "Edited description")
        XCTAssertNil(mainView)
        XCTAssertNil(infoView)
    }

    @MainActor
    func testEventAndAliasTabsReleaseTheirEditors() throws {
        let preferences = RDAtlantisWorldPreferences()
        weak var eventsTab: NSObject?
        weak var aliasesTab: NSObject?
        weak var eventsEditor: EventEditor?
        weak var aliasesEditor: EventEditor?

        try autoreleasepool {
            let events = try XCTUnwrap(WorldEventEditor(world: preferences, forCharacter: nil))
            let aliases = try XCTUnwrap(WorldAliasEditor(world: preferences, forCharacter: nil))
            for tab in [events, aliases] as [WorldConfigurationTab] {
                let table = try XCTUnwrap(testPreferenceTable(in: tab.configTabView()))
                let editor = try XCTUnwrap(table.dataSource as? EventEditor)
                XCTAssertTrue((editor.delegate() as? NSObject) === tab)

                editor.addEvent(nil)
                XCTAssertEqual(table.numberOfRows, 1)
                if tab === events {
                    eventsTab = tab
                    eventsEditor = editor
                } else {
                    aliasesTab = tab
                    aliasesEditor = editor
                }
            }
        }
        XCTAssertNil(eventsTab)
        XCTAssertNil(aliasesTab)
        XCTAssertNil(eventsEditor)
        XCTAssertNil(aliasesEditor)
        for key in ["atlantis.events", "atlantis.aliases"] {
            let events = preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? EventCollection
            XCTAssertEqual(events?.eventsCount(), 1, key)
        }
    }

    @MainActor
    func testEventAndAliasTabsEditTheReplacementCollection() throws {
        for key in ["atlantis.events", "atlantis.aliases"] {
            func makeTab(_ preferences: RDAtlantisWorldPreferences) throws -> WorldConfigurationTab {
                if key == "atlantis.events" {
                    return try XCTUnwrap(WorldEventEditor(world: preferences, forCharacter: nil))
                }
                return try XCTUnwrap(WorldAliasEditor(world: preferences, forCharacter: nil))
            }

            func addEvent(to tab: WorldConfigurationTab, in preferences: RDAtlantisWorldPreferences,
                          name: String) throws -> (EventCollection, BaseEvent) {
                let table = try XCTUnwrap(testPreferenceTable(in: tab.configTabView()))
                let editor = try XCTUnwrap(table.dataSource as? EventEditor)
                editor.addEvent(nil)
                tab.finalCommit()
                let collection = try XCTUnwrap(
                    preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? EventCollection)
                let event = try XCTUnwrap(collection.events()?.first as? BaseEvent)
                event.eventSetName(name)
                return (collection, event)
            }

            let preferences = RDAtlantisWorldPreferences()
            let tab = try makeTab(preferences)
            let (_, oldEvent) = try addEvent(to: tab, in: preferences, name: "original")
            let donorPreferences = RDAtlantisWorldPreferences()
            let donor = try makeTab(donorPreferences)
            let (replacement, newEvent) = try addEvent(to: donor, in: donorPreferences, name: "replacement")
            let view = try XCTUnwrap(tab.configTabView())
            let table = try XCTUnwrap(testPreferenceTable(in: view))
            let dataSource = try XCTUnwrap(table.dataSource)
            let column = try XCTUnwrap(table.tableColumns.first { $0.identifier.rawValue == "eventName" })
            let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            window.orderFront(nil)
            defer { window.close() }
            let editor = try XCTUnwrap(dataSource as? EventEditor)
            editor.selectEvent(oldEvent)
            XCTAssertEqual(table.numberOfRows, 1, key)
            XCTAssertEqual(table.selectedRow, 0, key)
            XCTAssertEqual(dataSource.tableView?(table, objectValueFor: column, row: 0) as? String, "original", key)
            let actionsTab = try XCTUnwrap(descendants(of: view).compactMap { $0 as? NSTabView }.first)
            actionsTab.selectTabViewItem(withIdentifier: "eventActs")
            let actionView = try XCTUnwrap(actionsTab.selectedTabViewItem?.view)
            let chain = try XCTUnwrap(descendants(of: actionView).compactMap { $0 as? RDChainedListView }.first)
            let actionPick = NSMenuItem()
            actionPick.representedObject = BaseAction.self
            editor.addAction(actionPick)
            XCTAssertEqual(oldEvent.eventActions()?.count, 1, key)
            XCTAssertNotNil(chain.item(atPosition: 0), key)

            preferences.setPreference(replacement, forKey: key, withCharacter: nil)
            XCTAssertEqual(table.numberOfRows, 1, key)
            XCTAssertEqual(dataSource.tableView?(table, objectValueFor: column, row: 0) as? String, "replacement", key)
            XCTAssertNil(chain.item(atPosition: 0), key)

            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            dataSource.tableView?(table, setObjectValue: "edited", for: column, row: 0)
            tab.finalCommit()

            let saved = preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? EventCollection
            XCTAssertTrue(saved === replacement, key)
            XCTAssertEqual(oldEvent.eventName(), "original", key)
            XCTAssertEqual(newEvent.eventName(), "edited", key)
        }
    }

    @MainActor
    func testGlobalEditorKeepsSharedTabsInTheirOriginalOrder() throws {
        let pane = WorldDefaults()
        let view = try XCTUnwrap(pane.preferencePaneView() as? NSTabView)
        XCTAssertEqual(view.tabViewItems.map(\.label), ["Formatting", "Highlights", "Spawns", "Events", "Aliases", "User Variables"])
        XCTAssertEqual(view.frame.size, NSSize(width: 900, height: 700))
        view.selectTabViewItem(at: 1)
        XCTAssertTrue(view === pane.preferencePaneView())
        XCTAssertEqual(view.selectedTabViewItem?.label, "Highlights")
    }

    @MainActor
    func testSpawnEditorSavesEditedRecordAndReleasesViewOnClose() throws {
        let preferences = RDAtlantisWorldPreferences()
        weak var releasedView: NSView?
        weak var releasedRecord: AnyObject?
        try autoreleasepool {
            try withSpawnEditor(preferences: preferences) { window, outline, content in
                try addSpawn(in: outline, content: content)
                XCTAssertTrue(window.makeFirstResponder(window))
                let record = try XCTUnwrap(outline.item(atRow: 1) as AnyObject?)
                let column = try XCTUnwrap(outline.tableColumns.first)
                outline.dataSource?.outlineView?(outline, setObjectValue: "Saved child", for: column, byItem: record)
                releasedView = content
                releasedRecord = record
                window.contentView = nil
            }
        }
        let saved = try XCTUnwrap(preferences.preference(forKey: "atlantis.spawns", withCharacter: nil,
                                                         fallback: false) as? [String: RDSpawnConfigRecord])
        XCTAssertEqual(saved["Saved child"]?.path(), "Saved child")
        XCTAssertNil(releasedView)
        XCTAssertNil(releasedRecord)
    }

    @MainActor
    func testSpawnOutlineClickReportsTheHitItemAndColumn() throws {
        let pane = WorldDefaults()
        let tabs = try XCTUnwrap(pane.preferencePaneView() as? NSTabView)
        let spawnTab = try XCTUnwrap(tabs.tabViewItems.first { $0.label == "Spawns" })
        tabs.selectTabViewItem(spawnTab)
        let content = try XCTUnwrap(spawnTab.view)
        let outline = try XCTUnwrap(descendants(of: content).compactMap { $0 as? NSOutlineView }.first)
        let window = NSWindow(contentRect: tabs.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = tabs
        window.orderFront(nil)
        defer {
            window.close()
            withExtendedLifetime(pane) {}
        }

        let expectedItem = try XCTUnwrap(outline.item(atRow: 0) as AnyObject?)
        let expectedColumn = try XCTUnwrap(outline.tableColumns.first)
        let oldDelegate = outline.delegate
        let delegate = OutlineClickDelegate()
        outline.delegate = delegate
        defer { outline.delegate = oldDelegate }

        let cell = outline.frameOfCell(atColumn: 0, row: 0)
        let point = NSPoint(x: cell.midX, y: cell.midY)
        XCTAssertEqual(outline.row(at: point), 0)
        XCTAssertEqual(outline.column(at: point), 0)
        let location = outline.convert(point, to: nil)
        let down = try XCTUnwrap(NSEvent.mouseEvent(
            with: .leftMouseDown, location: location, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
        ))
        let up = try XCTUnwrap(NSEvent.mouseEvent(
            with: .leftMouseUp, location: location, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 0
        ))
        NSApp.postEvent(up, atStart: true)
        defer {
            if NSApp.nextEvent(matching: .leftMouseUp, until: .distantPast, inMode: .eventTracking, dequeue: false) === up {
                _ = NSApp.nextEvent(matching: .leftMouseUp, until: .distantPast, inMode: .eventTracking, dequeue: true)
            }
        }
        _ = try XCTUnwrap(NSApp.nextEvent(
            matching: .leftMouseUp, until: .distantPast, inMode: .eventTracking, dequeue: false
        ))
        outline.mouseDown(with: down)

        XCTAssertTrue(delegate.item === expectedItem)
        XCTAssertTrue(delegate.column === expectedColumn)
    }

    @MainActor
    func testSpawnOutlineKeepsTheAddedSpawnSelectedAfterRename() throws {
        try withSpawnEditor { window, outline, content in
            let root = try XCTUnwrap(outline.item(atRow: 0) as AnyObject?)
            XCTAssertEqual(outline.numberOfRows, 1)
            try addSpawn(in: outline, content: content)
            XCTAssertEqual(outline.numberOfRows, 2)
            XCTAssertEqual(outline.selectedRow, 1)
            let spawn = try XCTUnwrap(outline.item(atRow: 1) as AnyObject?)
            XCTAssertTrue(outline.parent(forItem: spawn) as AnyObject? === root)

            XCTAssertTrue(window.makeFirstResponder(window))
            let column = try XCTUnwrap(outline.tableColumns.first)
            outline.dataSource?.outlineView?(outline, setObjectValue: "Renamed", for: column, byItem: spawn)
            XCTAssertEqual(outline.selectedRow, 1)
            XCTAssertTrue(outline.item(atRow: outline.selectedRow) as AnyObject? === spawn)
            XCTAssertEqual(outline.dataSource?.outlineView?(outline, objectValueFor: column, byItem: spawn) as? String, "Renamed")
        }
    }

    @MainActor
    func testRenamingASpawnToAPathInUseIsRefused() throws {
        // #122: records are saved by path, so one of the two was lost.
        let preferences = RDAtlantisWorldPreferences()
        let paths = ["Chat", "Chat:Public", "Pages"]
        let records = Dictionary(uniqueKeysWithValues: paths.map { path in
            (path, RDSpawnConfigRecord(path: path, forPatterns: [RDStringPattern(string: path, type: 0) as Any], withExceptions: [],
                                       weight: 1, defaultsActive: true, activePatterns: nil, maxLines: 0, prefix: nil, statusBar: true)!)
        })
        preferences.setPreference(records, forKey: "atlantis.spawns", withCharacter: nil)
        try autoreleasepool {
            try withSpawnEditor(preferences: preferences) { _, outline, _ in
                outline.expandItem(nil, expandChildren: true)
                let column = try XCTUnwrap(outline.tableColumns.first)
                @MainActor func name(_ row: Int) -> String? {
                    outline.dataSource?.outlineView?(outline, objectValueFor: column, byItem: outline.item(atRow: row)) as? String
                }
                @MainActor func rename(_ old: String, to new: String) throws {
                    let row = try XCTUnwrap((1..<outline.numberOfRows).first { name($0) == old })
                    outline.dataSource?.outlineView?(outline, setObjectValue: new, for: column, byItem: outline.item(atRow: row))
                    outline.expandItem(nil, expandChildren: true)
                }
                // A colon in a name makes a path too.
                for (old, new) in [("Chat", "Pages"), ("Pages", "Chat"), ("Pages", "Chat:Public")] {
                    try rename(old, to: new)
                    XCTAssertEqual(Set((1..<outline.numberOfRows).compactMap(name)), ["Chat", "Public", "Pages"], "\(old) to \(new)")
                }
                // The same name under another parent is a different path.
                try rename("Pages", to: "Public")
                try rename("Chat", to: "Chat")
                XCTAssertEqual((1..<outline.numberOfRows).compactMap(name).sorted(), ["Chat", "Public", "Public"])
            }
        }
        let saved = try XCTUnwrap(preferences.preference(forKey: "atlantis.spawns", withCharacter: nil,
                                                         fallback: false) as? [String: RDSpawnConfigRecord])
        XCTAssertEqual(saved.keys.sorted(), ["Chat", "Chat:Public", "Public"])
        XCTAssertEqual((saved["Public"]?.patterns()?.first as? RDStringPattern)?.pattern(), "Pages")
    }

    @MainActor
    func testSpawnPatternAndExceptionTablesSelectAndRemoveAddedRows() throws {
        try withSpawnEditor { window, outline, content in
            try addSpawn(in: outline, content: content)
            XCTAssertTrue(window.makeFirstResponder(window))
            let tabs = try XCTUnwrap(descendants(of: content).compactMap { $0 as? NSTabView }.first)

            for (label, tag, addAction, removeAction, text) in [
                ("Patterns", 1, "addPattern:", "removePattern:", "match this"),
                ("Exceptions", 2, "addException:", "removeException:", "except this")
            ] {
                let tab = try XCTUnwrap(tabs.tabViewItems.first { $0.label == label })
                tabs.selectTabViewItem(tab)
                let view = try XCTUnwrap(tab.view)
                let controls = descendants(of: view)
                let table = try XCTUnwrap(controls.compactMap { $0 as? NSTableView }.first { $0.tag == tag })
                let buttons = controls.compactMap { $0 as? NSButton }
                let add = try XCTUnwrap(buttons.first { $0.action == NSSelectorFromString(addAction) })
                let remove = try XCTUnwrap(buttons.first { $0.action == NSSelectorFromString(removeAction) })
                let column = try XCTUnwrap(table.tableColumns.first { $0.identifier.rawValue == "matchPattern" })

                XCTAssertEqual(table.numberOfRows, 0)
                add.performClick(nil)
                XCTAssertEqual(table.numberOfRows, 1)
                XCTAssertEqual(table.selectedRow, 0)
                XCTAssertTrue(window.makeFirstResponder(window))
                table.dataSource?.tableView?(table, setObjectValue: text, for: column, row: 0)
                XCTAssertEqual(table.dataSource?.tableView?(table, objectValueFor: column, row: 0) as? String, text)
                remove.performClick(nil)
                XCTAssertEqual(table.numberOfRows, 0)
            }
        }
    }

    @MainActor
    func testSpawnRemovalSheetCancelsAndConfirmsTheSelectedRow() throws {
        try withSpawnEditor { window, outline, content in
            try addSpawn(in: outline, content: content)
            XCTAssertTrue(window.makeFirstResponder(window))
            XCTAssertEqual(outline.selectedRow, 1)
            let spawn = try XCTUnwrap(outline.item(atRow: 1) as AnyObject?)
            let remove = try XCTUnwrap(descendants(of: content).compactMap { $0 as? NSButton }.first {
                $0.action == NSSelectorFromString("removeSpawn:")
            })

            for (title, expectedRows) in [("No", 2), ("Yes", 1)] {
                remove.performClick(nil)
                XCTAssertEqual(outline.numberOfRows, 2)
                let sheet = try XCTUnwrap(window.attachedSheet)
                let alertView = try XCTUnwrap(sheet.contentView)
                let button = try XCTUnwrap(descendants(of: alertView).compactMap { $0 as? NSButton }.first {
                    $0.title == title
                })
                button.performClick(nil)
                XCTAssertNil(window.attachedSheet)
                XCTAssertEqual(outline.numberOfRows, expectedRows)
                XCTAssertEqual(outline.row(forItem: spawn), expectedRows == 2 ? 1 : -1)
            }
        }
    }

    @MainActor
    func testSpawnRemovalTracksTheConfirmedItemAfterRowsShift() throws {
        try withSpawnEditor { window, outline, content in
            let buttons = descendants(of: content).compactMap { $0 as? NSButton }
            let add = try XCTUnwrap(buttons.first { $0.action == NSSelectorFromString("addSpawn:") })
            let remove = try XCTUnwrap(buttons.first { $0.action == NSSelectorFromString("removeSpawn:") })
            try addSpawn(in: outline, content: content)
            XCTAssertTrue(window.makeFirstResponder(window))
            let parent = try XCTUnwrap(outline.item(atRow: outline.selectedRow) as AnyObject?)
            try addSpawn(in: outline, content: content)
            XCTAssertTrue(window.makeFirstResponder(window))
            let sibling = try XCTUnwrap(outline.item(atRow: outline.selectedRow) as AnyObject?)
            outline.selectRowIndexes(IndexSet(integer: outline.row(forItem: parent)), byExtendingSelection: false)
            add.performClick(nil)
            XCTAssertTrue(window.makeFirstResponder(window))
            let target = try XCTUnwrap(outline.item(atRow: outline.selectedRow) as AnyObject?)
            let confirmedRow = outline.selectedRow
            remove.performClick(nil)
            let sheet = try XCTUnwrap(window.attachedSheet)
            outline.collapseItem(parent)
            XCTAssertTrue(outline.item(atRow: confirmedRow) as AnyObject? === sibling)
            let alertView = try XCTUnwrap(sheet.contentView)
            let yes = try XCTUnwrap(descendants(of: alertView).compactMap { $0 as? NSButton }.first {
                $0.title == "Yes"
            })
            yes.performClick(nil)

            outline.expandItem(parent)
            XCTAssertGreaterThanOrEqual(outline.row(forItem: sibling), 0, "Keep the unrelated sibling")
            XCTAssertEqual(outline.row(forItem: target), -1, "Remove the confirmed spawn")
        }
    }

    @MainActor
    private func withSpawnEditor(
        preferences: RDAtlantisWorldPreferences = RDAtlantisWorldPreferences(),
        _ exercise: (NSWindow, NSOutlineView, NSView) throws -> Void
    ) throws {
        let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let tabs = try XCTUnwrap(editor.configView() as? NSTabView)
        let spawnTab = try XCTUnwrap(tabs.tabViewItems.first { $0.label == "Spawns" })
        tabs.selectTabViewItem(spawnTab)
        let content = try XCTUnwrap(spawnTab.view)
        let controls = descendants(of: content)
        let outline = try XCTUnwrap(controls.compactMap { $0 as? NSOutlineView }.first)
        let window = NSWindow(contentRect: content.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = tabs
        window.orderFront(nil)
        defer {
            window.close()
            withExtendedLifetime(editor) {}
        }
        try exercise(window, outline, content)
    }

    @MainActor
    private func addSpawn(in outline: NSOutlineView, content: NSView) throws {
        let buttons = descendants(of: content).compactMap { $0 as? NSButton }
        let add = try XCTUnwrap(buttons.first { $0.action == NSSelectorFromString("addSpawn:") })
        outline.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        add.performClick(nil)
    }

    @MainActor
    func testFormattingEditorSavesSelectedCodepageAndReleasesView() throws {
        let preferences = RDAtlantisWorldPreferences()
        let key = "atlantis.encoding"
        preferences.setPreference(0, forKey: key, withCharacter: nil)
        weak var releasedView: NSView?
        try autoreleasepool {
            let editor = try XCTUnwrap(WorldFormattingEditor(world: preferences, forCharacter: nil))
            let view = try XCTUnwrap(editor.configTabView())
            let picker = try XCTUnwrap(editor.value(forKey: "rdCodepage") as? NSPopUpButton)
            let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            let encoding = Int(String.Encoding.utf8.rawValue)
            XCTAssertTrue(picker.selectItem(withTag: encoding))
            XCTAssertTrue(view.window === window)
            releasedView = view
            window.contentView = nil
            window.close()
        }

        let saved = try XCTUnwrap(preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? NSNumber)
        XCTAssertEqual(saved.uintValue, String.Encoding.utf8.rawValue)
        XCTAssertNil(releasedView)
    }

    @MainActor
    func testFormattingEditorLoadsAndSavesTheRhostSetting() throws {
        let key = "atlantis.world.rhost"
        for stored in [nil, false, true] as [Bool?] {
            let preferences = RDAtlantisWorldPreferences()
            if let stored {
                preferences.setPreference(stored, forKey: key, withCharacter: nil)
            }
            let editor = try XCTUnwrap(WorldFormattingEditor(world: preferences, forCharacter: nil))
            let checkbox = try XCTUnwrap(editor.value(forKey: "rdRhost") as? NSButton)
            let label = "stored \(String(describing: stored))"
            XCTAssertEqual(checkbox.state, stored == true ? .on : .off, label)

            editor.finalCommit()
            XCTAssertEqual(preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? Bool,
                           stored ?? false, label)

            checkbox.state = stored == true ? .off : .on
            editor.finalCommit()
            XCTAssertEqual(preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? Bool,
                           stored != true, label)
            editor.finishEditing()
        }
    }

    @MainActor
    func testUnrelatedUpdateKeepsAnUnsavedRhostClick() throws {
        let key = "atlantis.world.rhost"
        for stored in [nil, false, true] as [Bool?] {
            let preferences = RDAtlantisWorldPreferences()
            if let stored {
                preferences.setPreference(stored, forKey: key, withCharacter: nil)
            }
            let editor = try XCTUnwrap(WorldFormattingEditor(world: preferences, forCharacter: nil))
            let checkbox = try XCTUnwrap(editor.value(forKey: "rdRhost") as? NSButton)
            let label = "stored \(String(describing: stored))"
            let clicked = stored != true

            // The click isn't saved until the tab commits.
            checkbox.state = clicked ? .on : .off
            preferences.setPreference("unrelated", forKey: "atlantis.world.description", withCharacter: nil)
            XCTAssertEqual(checkbox.state, clicked ? .on : .off, label)
            editor.finalCommit()
            XCTAssertEqual(preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? Bool, clicked, label)

            // A change to the setting itself is still shown.
            for value in [!clicked, clicked] {
                preferences.setPreference(value, forKey: key, withCharacter: nil)
                XCTAssertEqual(checkbox.state, value ? .on : .off, label)
            }
            editor.finishEditing()
        }
    }

    @MainActor
    func testFormattingCommitPreservesSavedHighBitCodepage() throws {
        let key = "atlantis.encoding"
        let encoding = String.Encoding.utf16BigEndian.rawValue
        XCTAssertGreaterThan(encoding, UInt(Int32.max))
        // The Formatting tab saves UInt32, negotiation saves NSUInteger, and
        // older archives may hold the same bits as a signed 32-bit number.
        let stored = [NSNumber(value: UInt32(encoding)), NSNumber(value: encoding),
                      NSNumber(value: Int32(bitPattern: UInt32(encoding)))]
        for value in stored {
            let preferences = RDAtlantisWorldPreferences()
            preferences.setPreference(value, forKey: key, withCharacter: nil)
            let editor = try XCTUnwrap(WorldFormattingEditor(world: preferences, forCharacter: nil))
            let picker = try XCTUnwrap(editor.value(forKey: "rdCodepage") as? NSPopUpButton)
            XCTAssertEqual(picker.selectedTag(), Int(encoding), "stored \(value)")

            editor.finalCommit()

            let saved = try XCTUnwrap(preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? NSNumber)
            XCTAssertEqual(saved.uint32Value, UInt32(encoding), "stored \(value)")
            editor.finishEditing()
        }
    }

    @MainActor
    func testFormattingCommitKeepsSavedCodepageMissingFromMenu() throws {
        let key = "atlantis.encoding"
        let unknown = NSNumber(value: UInt32(0x8FFF_FF01))
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(unknown, forKey: key, withCharacter: nil)
        let editor = try XCTUnwrap(WorldFormattingEditor(world: preferences, forCharacter: nil))
        let picker = try XCTUnwrap(editor.value(forKey: "rdCodepage") as? NSPopUpButton)
        XCTAssertEqual(picker.indexOfItem(withTag: Int(unknown.uint32Value)), -1)
        XCTAssertEqual(picker.indexOfSelectedItem, -1)

        editor.finalCommit()

        let saved = try XCTUnwrap(preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? NSNumber)
        XCTAssertEqual(saved.uint32Value, unknown.uint32Value)
        editor.finishEditing()
    }

    @MainActor
    func testFormattingDefaultsRestoreInheritedColorsAndLockControlsWithoutDimming() throws {
        let preferences = RDAtlantisWorldPreferences()
        let character = "Test Character"
        preferences.addCharacter(character)
        let ansiKey = "atlantis.colors.ansi"
        let boldKey = "atlantis.formatting.boldIntense"
        let colorKeys = ["url", "system", "background", "default", "selection"].map { "atlantis.colors." + $0 }

        preferences.setPreference(Array(repeating: NSColor.blue, count: 16), forKey: ansiKey, withCharacter: nil)
        preferences.setPreference(Array(repeating: NSColor.red, count: 16), forKey: ansiKey, withCharacter: character)
        preferences.setPreference(true, forKey: boldKey, withCharacter: nil)
        preferences.setPreference(false, forKey: boldKey, withCharacter: character)
        for key in colorKeys {
            preferences.setPreference(NSColor.blue, forKey: key, withCharacter: nil)
            preferences.setPreference(NSColor.red, forKey: key, withCharacter: character)
        }

        let editor = try XCTUnwrap(WorldFormattingEditor(world: preferences, forCharacter: character))
        let view = try XCTUnwrap(editor.configTabView())
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFront(nil)
        defer { window.close() }

        let controls = descendants(of: view)
        let wells = controls.compactMap { $0 as? NSColorWell }
        let buttons = controls.compactMap { $0 as? NSButton }
        let useDefaults = try XCTUnwrap(buttons.first { $0.title == "Use defaults" })
        let bolding = try XCTUnwrap(buttons.first { $0.title == "Display intense colors bolded" })
        let firstWell = try XCTUnwrap(wells.first)

        XCTAssertEqual(wells.count, 21)
        XCTAssertEqual(useDefaults.state, .off)
        XCTAssertEqual(bolding.state, .off)
        XCTAssertTrue(wells.allSatisfy { $0.color == .red })
        firstWell.activate(false)
        XCTAssertTrue(firstWell.isActive)

        useDefaults.performClick(nil)

        XCTAssertEqual(useDefaults.state, .on)
        XCTAssertEqual(bolding.state, .on)
        XCTAssertFalse(firstWell.isActive)
        for control in wells as [NSControl] + [bolding] {
            XCTAssertTrue(control.isEnabled)
            XCTAssertEqual(control.alphaValue, 1)
            XCTAssertFalse(control.acceptsFirstResponder)
            XCTAssertNotNil(control.hitTest(NSPoint(x: control.frame.midX, y: control.frame.midY)))
            control.performClick(nil)
        }
        XCTAssertFalse(firstWell.isActive)
        XCTAssertEqual(bolding.state, .on)
        XCTAssertTrue(wells.allSatisfy { $0.color == .blue })
        for key in [ansiKey, boldKey] + colorKeys {
            XCTAssertNil(preferences.preference(forKey: key, withCharacter: character, fallback: false))
        }

        XCTAssertNil(editor.value(forKey: "rdColorMappingHint"))
        for control in [firstWell, bolding] as [NSControl] {
            XCTAssertNil(control.toolTip)
            let click = try XCTUnwrap(NSEvent.mouseEvent(
                with: .leftMouseDown,
                location: control.convert(NSPoint(x: control.bounds.midX, y: control.bounds.midY), to: nil),
                modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(click)
            let hint = try XCTUnwrap(editor.value(forKey: "rdColorMappingHint") as? NSPopover)
            XCTAssertTrue(hint.isShown)
            XCTAssertEqual(hint.positioningRect, control.bounds)
            XCTAssertTrue(descendants(of: try XCTUnwrap(hint.contentViewController?.view))
                .compactMap { $0 as? NSTextField }
                .contains { $0.stringValue == "Uncheck Use defaults to configure a custom color mapping." })
            XCTAssertFalse(firstWell.isActive)
            XCTAssertEqual(bolding.state, .on)
            if control === firstWell {
                let deadline = Date().addingTimeInterval(7)
                while hint.isShown && Date() < deadline {
                    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                }
                XCTAssertFalse(hint.isShown, "The hint should dismiss itself after five seconds")
            }
        }

        useDefaults.performClick(nil)

        XCTAssertEqual(useDefaults.state, .off)
        XCTAssertFalse((editor.value(forKey: "rdColorMappingHint") as? NSPopover)?.isShown ?? true)
        XCTAssertNotNil(firstWell.hitTest(NSPoint(x: firstWell.frame.midX, y: firstWell.frame.midY)))
        firstWell.activate(false)
        XCTAssertTrue(firstWell.isActive)
        firstWell.deactivate()
        bolding.performClick(nil)
        XCTAssertEqual(bolding.state, .off)
    }

    @MainActor
    private func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }

    private func archivedValue(_ value: Any?) -> Data? {
        guard let value else { return nil }
        return try? NSKeyedArchiver.archivedData(withRootObject: value, requiringSecureCoding: false)
    }

    private func preferenceSnapshot(_ preferences: RDAtlantisWorldPreferences, character: String?) -> [String: Any] {
        if let character {
            let characters = preferences.value(forKey: "rdCharacterPreferences") as? NSDictionary
            return (characters?[character] as? [String: Any]) ?? [:]
        }
        return (preferences.value(forKey: "rdWorldPreferences") as? [String: Any]) ?? [:]
    }

    /// Keys whose stored value differs between two snapshots, labeled added,
    /// removed or changed. A value that compares equal but archives
    /// differently, such as a Swift array saved back as an NSArray, is ignored.
    private func roundTripDifferences(_ before: [String: Any], _ after: [String: Any]) -> [String: String] {
        var differences: [String: String] = [:]
        for key in Set(before.keys).union(after.keys) {
            switch (before[key], after[key]) {
            case (nil, .some):
                differences[key] = "added"
            case (.some, nil):
                differences[key] = "removed"
            case let (.some(old), .some(new)):
                if archivedValue(old) == archivedValue(new) || (old as AnyObject).isEqual(new) { continue }
                differences[key] = "changed"
            case (nil, nil):
                continue
            }
        }
        return differences
    }

    @MainActor
    private func populateRoundTripFixture(_ preferences: RDAtlantisWorldPreferences) throws {
        func set(_ value: Any, _ key: String, _ character: String? = nil) {
            preferences.setPreference(value, forKey: key, withCharacter: character)
        }
        set("Round trip", "atlantis.world.name")
        set("host.example", "atlantis.world.host")
        set(4201, "atlantis.world.port")
        set(true, "atlantis.world.ssl")
        set(2, "atlantis.network.keepalive")
        set("Login", "atlantis.world.character")
        set("secret", "atlantis.world.password")
        set(true, "atlantis.world.autoconnect")
        set(1, "atlantis.world.codebase")
        set("https://round.example", "atlantis.world.website")
        set("Round trip description", "atlantis.world.description")

        let ansi = (0..<16).map { index in
            NSColor(calibratedRed: CGFloat(index) / 16, green: 0.25, blue: 0.5, alpha: 1)
        }
        set(ansi, "atlantis.colors.ansi")
        set(NSColor(calibratedRed: 0.1, green: 0.2, blue: 0.3, alpha: 1), "atlantis.colors.url")
        set(NSColor(calibratedRed: 0.2, green: 0.3, blue: 0.4, alpha: 1), "atlantis.colors.system")
        set(NSColor(calibratedRed: 0.3, green: 0.4, blue: 0.5, alpha: 1), "atlantis.colors.background")
        set(NSColor(calibratedRed: 0.4, green: 0.5, blue: 0.6, alpha: 1), "atlantis.colors.default")
        set(NSColor(calibratedRed: 0.5, green: 0.6, blue: 0.7, alpha: 1), "atlantis.colors.selection")
        set(true, "atlantis.formatting.boldIntense")
        set(6, "atlantis.formatting.indent")
        set(true, "atlantis.text.localEcho")
        set("~ ", "atlantis.text.localEchoPrefix")
        set(true, "atlantis.formatting.timestamps")
        set(try XCTUnwrap(NSFont(name: "Menlo", size: 13)), "atlantis.formatting.font")
        set(NSNumber(value: UInt32(String.Encoding.utf8.rawValue)), "atlantis.encoding")
        set(1, "atlantis.text.linefeed")
        set("Grabbed", "atlantis.grab.password")
        set(true, "atlantis.world.rhost")

        set(2, "atlantis.mainview.weight")
        set(false, "atlantis.mainview.activity")
        set(1000, "atlantis.mainview.lines")
        set(false, "atlantis.mainview.statusBar")
        let pattern = RDStringPattern(string: "says", type: Int32(RDPatternContains))
        let exception = RDStringPattern(string: "OOC", type: Int32(RDPatternContains))
        var spawns: [String: RDSpawnConfigRecord] = [:]
        for path in ["Chat", "Folder:Leaf"] {
            spawns[path] = try XCTUnwrap(RDSpawnConfigRecord(
                path: path, forPatterns: [pattern as Any], withExceptions: [exception as Any],
                weight: 3, defaultsActive: false, activePatterns: nil, maxLines: 500,
                prefix: "pre", statusBar: true))
        }
        set(spawns, "atlantis.spawns")

        set(["saved": "value"], "atlantis.userconf")
        let highlightType = try XCTUnwrap(NSClassFromString("HighlightEvent") as? NSObject.Type)
        let highlight = highlightType.init()
        highlight.setValue(pattern, forKey: "pattern")
        highlight.setValue(NSColor.red, forKey: "foreground")
        set([highlight], "atlantis.highlights")
        for key in ["atlantis.events", "atlantis.aliases"] {
            let collection = EventCollection()
            collection.addEvent(WorldEvent())
            set(collection, key)
        }

        preferences.addCharacter("Hero")
        set("HeroLogin", "atlantis.world.character", "Hero")
        set("heropass", "atlantis.world.password", "Hero")
        set(8, "atlantis.formatting.indent", "Hero")
        set(["hero": "value"], "atlantis.userconf", "Hero")
        set(false, "atlantis.mainview.statusBar", "Hero")
        set(300, "atlantis.mainview.lines", "Hero")
    }

    @MainActor
    func testUntouchedWorldAndCharacterCommitsRewriteSavedPreferences() throws {
        let preferences = RDAtlantisWorldPreferences()
        try populateRoundTripFixture(preferences)
        func commitUntouched(_ character: String?) throws -> (world: [String: String], character: [String: String]) {
            let worldBefore = preferenceSnapshot(preferences, character: nil)
            let characterBefore = preferenceSnapshot(preferences, character: "Hero")
            let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: character))
            editor.commitAll()
            editor.finishEditing()
            return (roundTripDifferences(worldBefore, preferenceSnapshot(preferences, character: nil)),
                    roundTripDifferences(characterBefore, preferenceSnapshot(preferences, character: "Hero")))
        }
        func value(_ key: String, _ character: String? = nil) -> Any? {
            preferences.preference(forKey: key, withCharacter: character, fallback: false)
        }

        let worldCommit = try commitUntouched(nil)
        XCTAssertEqual(worldCommit.world, ["atlantis.spawns": "changed"])
        XCTAssertEqual(worldCommit.character, [:])
        XCTAssertEqual(value("atlantis.world.rhost") as? Bool, true)
        let spawns = try XCTUnwrap(value("atlantis.spawns") as? [String: RDSpawnConfigRecord])
        XCTAssertEqual(spawns.keys.sorted(), ["Chat", "Folder", "Folder:Leaf"])
        let folder = try XCTUnwrap(spawns["Folder"])
        XCTAssertEqual(folder.weight(), 1)
        XCTAssertTrue(folder.defaultActive())
        XCTAssertEqual(folder.maxLines(), 0)
        XCTAssertNil(folder.prefix())

        let characterCommit = try commitUntouched("Hero")
        XCTAssertEqual(characterCommit.world, [:])
        XCTAssertEqual(characterCommit.character, [
            "atlantis.mainview.activity": "added",
            "atlantis.mainview.weight": "added",
            "atlantis.spawns": "added",
            "atlantis.world.autoconnect": "added",
            "atlantis.world.autoopen": "added",
        ])
        XCTAssertEqual(value("atlantis.mainview.statusBar", "Hero") as? Bool, false)
        XCTAssertEqual(value("atlantis.mainview.lines", "Hero") as? Int, 300)
        XCTAssertNil(value("atlantis.network.keepalive", "Hero"))
        XCTAssertEqual(value("atlantis.world.autoconnect", "Hero") as? Bool, false)
        XCTAssertEqual((value("atlantis.spawns", "Hero") as? [String: RDSpawnConfigRecord])?.count, 0)
    }

    @MainActor
    func testCharacterKeepaliveFollowsItsWorld() throws {
        // #76: older versions copied the world's value into the character.
        let key = "atlantis.network.keepalive"
        for copied in [nil, 1] {
            let preferences = RDAtlantisWorldPreferences()
            preferences.addCharacter("Hero")
            preferences.setPreference(2, forKey: key, withCharacter: nil)
            if let copied { preferences.setPreference(copied, forKey: key, withCharacter: "Hero") }
            func own() -> Int? { preferences.preference(forKey: key, withCharacter: "Hero", fallback: false) as? Int }

            let editor = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: "Hero"))
            let main = try configurationPage(editor, named: "Main")
            let picker = try XCTUnwrap(main.value(forKey: "rdKeepaliveLogic") as? NSPopUpButton)
            XCTAssertFalse(picker.isEnabled)
            XCTAssertEqual(picker.indexOfSelectedItem, 2)
            main.finalCommit()
            XCTAssertNil(own())

            // The character follows a later change to its world.
            preferences.setPreference(3, forKey: key, withCharacter: nil)
            XCTAssertEqual(picker.indexOfSelectedItem, 3)
            main.finalCommit()
            XCTAssertNil(own())
            XCTAssertEqual(preferences.preference(forKey: key, withCharacter: "Hero") as? Int, 3)
            XCTAssertEqual(preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? Int, 3)
            editor.finishEditing()
        }
    }

    @MainActor
    func testUntouchedGlobalCommitAddsDisplayedDefaults() throws {
        let controller = try XCTUnwrap(NSApp.delegate as? RDAtlantisMainController)
        let global = try XCTUnwrap(controller.globalWorld())
        let original = preferenceSnapshot(global, character: nil)
        let wasDirty = global.dirty()
        defer {
            let current = preferenceSnapshot(global, character: nil)
            for key in Set(original.keys).union(current.keys) {
                if let value = original[key] {
                    global.setPreference(value, forKey: key, withCharacter: nil)
                } else {
                    global.removePreference(forKey: key, withCharacter: nil)
                }
            }
            global.setDirty(wasDirty)
        }
        for key in ["atlantis.colors.background", "atlantis.colors.default", "atlantis.colors.selection",
                    "atlantis.formatting.boldIntense", "atlantis.formatting.timestamps", "atlantis.spawns",
                    "atlantis.mainview.activity", "atlantis.mainview.statusBar"] {
            global.removePreference(forKey: key, withCharacter: nil)
        }
        global.setPreference(6, forKey: "atlantis.formatting.indent", withCharacter: nil)
        global.setPreference(true, forKey: "atlantis.text.localEcho", withCharacter: nil)
        global.setPreference("~ ", forKey: "atlantis.text.localEchoPrefix", withCharacter: nil)
        global.setPreference(NSNumber(value: UInt32(String.Encoding.utf8.rawValue)), forKey: "atlantis.encoding", withCharacter: nil)
        global.setPreference(2, forKey: "atlantis.mainview.weight", withCharacter: nil)
        global.setPreference(1000, forKey: "atlantis.mainview.lines", withCharacter: nil)
        global.setPreference(["saved": "value"], forKey: "atlantis.userconf", withCharacter: nil)
        let before = preferenceSnapshot(global, character: nil)

        let editor = RDCreateGlobalWorldConfigurationEditor()
        editor.commitAll()
        editor.finishEditing()

        XCTAssertEqual(roundTripDifferences(before, preferenceSnapshot(global, character: nil)), [
            "atlantis.colors.background": "added",
            "atlantis.colors.default": "added",
            "atlantis.colors.selection": "added",
            "atlantis.formatting.boldIntense": "added",
            "atlantis.formatting.timestamps": "added",
            "atlantis.mainview.activity": "added",
            "atlantis.mainview.statusBar": "added",
            "atlantis.spawns": "added",
        ])
        XCTAssertEqual(global.preference(forKey: "atlantis.mainview.weight", withCharacter: nil, fallback: false) as? Int, 2)
        XCTAssertEqual(global.preference(forKey: "atlantis.mainview.lines", withCharacter: nil, fallback: false) as? Int, 1000)
    }

    @MainActor
    private func configurationPage(_ editor: WorldConfigurationEditor, named name: String) throws -> WorldConfigurationTab {
        let pages = try XCTUnwrap(editor.value(forKey: "rdConfigPages") as? [WorldConfigurationTab])
        return try XCTUnwrap(pages.first { $0.configTabName() == name })
    }

    @MainActor
    private func showEditor(_ editor: WorldConfigurationEditor, selecting label: String) throws -> (NSTabView, NSWindow) {
        let tabs = try XCTUnwrap(editor.configView() as? NSTabView)
        tabs.selectTabViewItem(try XCTUnwrap(tabs.tabViewItems.first { $0.label == label }))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = tabs
        window.orderFront(nil)
        return (tabs, window)
    }

    @MainActor
    func testPaneCommitsTheEditorAndReusesItsNativeView() {
        let editor = RecordingWorldEditor(view: NSTabView(frame: .zero))
        let pane = WorldDefaults(editor: editor)
        XCTAssertTrue(pane.preferencePaneView() === editor.view)
        XCTAssertEqual(editor.commits, 0)
        pane.preferencePaneCommit()
        XCTAssertEqual(editor.commits, 1)
    }
}

@MainActor
private final class OutlineClickDelegate: NSObject, NSOutlineViewDelegate {
    private(set) var item: AnyObject?
    private(set) var column: NSTableColumn?

    @objc(outlineView:clickedItem:inColumn:)
    func outlineView(_ outlineView: NSOutlineView, clickedItem item: AnyObject, inColumn column: NSTableColumn) -> Bool {
        self.item = item
        self.column = column
        return true
    }
}

private final class RecordingWorldEditor: WorldConfigurationEditor {
    let view: NSView
    var commits = 0

    init(view: NSView) {
        self.view = view
        super.init()
    }

    override func configView() -> NSView! { view }
    override func commitAll() { commits += 1 }
}
