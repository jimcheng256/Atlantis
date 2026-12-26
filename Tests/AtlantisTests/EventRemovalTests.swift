import AppKit
import AVFoundation
import UniformTypeIdentifiers
import XCTest
@testable import Atlantis

final class EventRemovalTests: XCTestCase {
    @MainActor
    func testUserVariableButtonsRequireConfirmationBeforeRemoving() throws {
        let preferences = RDAtlantisWorldPreferences()
        let editor = try XCTUnwrap(WorldUserconfEditor(world: preferences, forCharacter: nil))
        let view = try XCTUnwrap(editor.configTabView())
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let buttons = view.subviews.compactMap { $0 as? NSButton }
        let add = try XCTUnwrap(buttons.first { $0.title == "Add Variable" })
        let remove = try XCTUnwrap(buttons.first { $0.title == "Remove Variable" })
        let window = NSWindow(
            contentRect: view.frame,
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFront(nil)
        defer { window.close() }

        XCTAssertGreaterThanOrEqual(add.frame.width, add.intrinsicContentSize.width)
        XCTAssertGreaterThanOrEqual(remove.frame.width, remove.intrinsicContentSize.width)
        XCTAssertEqual(table.selectedRow, -1)
        remove.performClick(nil)
        XCTAssertNil(window.attachedSheet)
        add.performClick(nil)
        XCTAssertEqual(table.numberOfRows, 1)
        XCTAssertEqual(table.selectedRow, 0)

        remove.performClick(nil)
        let cancelSheet = try XCTUnwrap(window.attachedSheet)
        XCTAssertEqual(table.numberOfRows, 1)
        window.endSheet(cancelSheet, returnCode: .alertFirstButtonReturn)
        XCTAssertEqual(table.numberOfRows, 1)

        remove.performClick(nil)
        let confirmSheet = try XCTUnwrap(window.attachedSheet)
        XCTAssertEqual(table.numberOfRows, 1)
        window.endSheet(confirmSheet, returnCode: .alertSecondButtonReturn)
        XCTAssertEqual(table.numberOfRows, 0)

        editor.finalCommit()
        let saved = preferences.preference(forKey: "atlantis.userconf", withCharacter: nil, fallback: false)
        XCTAssertEqual(saved as? [String: String], [:])
    }

    @MainActor
    func testRemoveHighlightWaitsForConfirmationBeforeSaving() throws {
        let preferences = RDAtlantisWorldPreferences()
        let editor = try XCTUnwrap(WorldHighlightEditor(world: preferences, forCharacter: nil))
        let view = try XCTUnwrap(editor.configTabView())
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let window = NSWindow(
            contentRect: view.frame,
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFront(nil)
        defer { window.close() }

        let details = try XCTUnwrap(view.subviews.compactMap { $0 as? NSBox }.first?.contentView)
        let patternField = try XCTUnwrap(details.subviews.compactMap { $0 as? NSTextField }.first { $0.isEditable })
        let patternColumn = try XCTUnwrap(table.tableColumns.first { $0.identifier.rawValue == "highlightPattern" })
        XCTAssertEqual(table.selectedRow, -1)
        editor.removeHighlight(nil)
        XCTAssertNil(window.attachedSheet)
        editor.addHighlight(nil)
        XCTAssertEqual(table.selectedRow, 0)
        XCTAssertTrue(patternField.isEnabled)
        table.dataSource?.tableView?(table, setObjectValue: "updated pattern", for: patternColumn, row: 0)
        XCTAssertEqual(patternField.stringValue, "updated pattern")
        editor.finalCommit()
        let key = "atlantis.highlights"

        editor.removeHighlight(nil)
        let cancelSheet = try XCTUnwrap(window.attachedSheet)
        XCTAssertEqual(table.numberOfRows, 1)
        window.endSheet(cancelSheet, returnCode: .alertFirstButtonReturn)
        XCTAssertEqual(table.numberOfRows, 1)
        XCTAssertEqual((preferences.preference(forKey: key, withCharacter: nil, fallback: false) as? [Any])?.count, 1)

        editor.removeHighlight(nil)
        let confirmSheet = try XCTUnwrap(window.attachedSheet)
        XCTAssertEqual(table.numberOfRows, 1)
        window.endSheet(confirmSheet, returnCode: .alertSecondButtonReturn)
        XCTAssertEqual(table.numberOfRows, 0)
        XCTAssertNil(preferences.preference(forKey: key, withCharacter: nil, fallback: false))
    }

    @MainActor
    func testRemoveEventWaitsForConfirmation() throws {
        let collection = ToolbarCollection()
        let editor = EventEditor()
        editor.confirmsEventRemoval = true
        editor.setDataRepresentation(collection)
        editor.setForEventType(ToolbarUserEvent())
        let delegate = ToolbarEventEditorDelegate(editor: editor, collection: collection)
        delegate.addEvent()
        let event = try XCTUnwrap(collection.events()?.first as? ToolbarUserEvent)
        let view = try XCTUnwrap(editor.editorView())
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let window = NSWindow(
            contentRect: view.frame,
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFront(nil)
        defer { window.close() }

        let dataSource = try XCTUnwrap(table.dataSource)
        let column = try XCTUnwrap(table.tableColumns.first { $0.identifier.rawValue == "eventName" })
        XCTAssertEqual(table.numberOfRows, 1)
        dataSource.tableView?(table, setObjectValue: "Hosted event", for: column, row: 0)
        dataSource.tableView?(table, setObjectValue: "Invalid edit", for: column, row: Int(UInt32.max) + 1)
        XCTAssertEqual(dataSource.tableView?(table, objectValueFor: column, row: 0) as? String, "Hosted event")

        editor.removeEvent(nil)
        let cancelSheet = try XCTUnwrap(window.attachedSheet)
        XCTAssertEqual(collection.eventsCount(), 1)
        window.endSheet(cancelSheet, returnCode: .alertFirstButtonReturn)
        XCTAssertTrue(collection.events()?.first as AnyObject === event)

        editor.removeEvent(nil)
        let confirmSheet = try XCTUnwrap(window.attachedSheet)
        XCTAssertEqual(collection.eventsCount(), 1)
        window.endSheet(confirmSheet, returnCode: .alertSecondButtonReturn)
        XCTAssertEqual(collection.eventsCount(), 0)
    }

    @MainActor
    func testToolbarChainRemovalsWaitForConfirmation() throws {
        let collection = ToolbarCollection()
        let pane = ToolbarEventPreferences(collection: collection, save: {})
        try assertChainRemovalsWaitForConfirmation(
            in: pane.preferencePaneView(), supportsConditions: true,
            addEvent: { $0.addEvent(nil) },
            event: { try XCTUnwrap(collection.events()?.first as? EventDataProtocol) }
        )
    }

    @MainActor
    func testHotkeyChainRemovalsWaitForConfirmation() throws {
        let collection = HotkeyCollection()
        let archive = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension("akb")
        defer { try? FileManager.default.removeItem(at: archive) }
        let pane = HotkeyPreferences(collection: collection, archiveURL: archive)
        try assertChainRemovalsWaitForConfirmation(
            in: pane.preferencePaneView(), supportsConditions: false,
            addEvent: { addTestHotkey(to: $0) },
            event: { try XCTUnwrap(collection.events()?.first as? EventDataProtocol) }
        )
    }

    @MainActor
    func testPaneRemoveEventWaitsForConfirmation() throws {
        let toolbar = ToolbarCollection()
        let archive = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathExtension("akb")
        defer { try? FileManager.default.removeItem(at: archive) }
        let hotkeys = HotkeyCollection()
        let toolbarPane = ToolbarEventPreferences(collection: toolbar, save: {})
        let hotkeyPane = HotkeyPreferences(collection: hotkeys, archiveURL: archive)
        defer { withExtendedLifetime((toolbarPane, hotkeyPane)) {} }
        let cases: [(NSView, EventCollection, (EventEditor) -> Void)] = [
            (toolbarPane.preferencePaneView(), toolbar, { $0.addEvent(nil) }),
            (hotkeyPane.preferencePaneView(), hotkeys, addTestHotkey),
        ]
        for (view, collection, addEvent) in cases {
            let editor = try XCTUnwrap(testPreferenceTable(in: view)?.dataSource as? EventEditor)
            let window = testHostWindow(for: view)
            defer { window.close() }

            addEvent(editor)
            XCTAssertEqual(collection.eventsCount(), 1)
            editor.removeEvent(nil)
            let cancelSheet = try XCTUnwrap(window.attachedSheet)
            window.endSheet(cancelSheet, returnCode: .alertFirstButtonReturn)
            XCTAssertEqual(collection.eventsCount(), 1)
            editor.removeEvent(nil)
            let confirmSheet = try XCTUnwrap(window.attachedSheet)
            window.endSheet(confirmSheet, returnCode: .alertSecondButtonReturn)
            XCTAssertEqual(collection.eventsCount(), 0)
        }
    }

    @MainActor
    func testRemovingAnEventShowsTheNewlySelectedEvent() throws {
        // #124: the selected row number doesn't change, so the table sends no
        // selection change.
        let preferences = RDAtlantisWorldPreferences()
        let collection = EventCollection()
        let reconnect = try XCTUnwrap(NSClassFromString("Action_WorldSend") as? BaseAction.Type)
        for _ in 0..<3 {
            let event = WorldEvent()
            event.eventAddAction(reconnect.init())
            collection.addEvent(event)
        }
        preferences.setPreference(collection, forKey: "atlantis.events", withCharacter: nil)
        let tab = try XCTUnwrap(WorldEventEditor(world: preferences, forCharacter: nil))
        defer { withExtendedLifetime(tab) {} }
        let view = try XCTUnwrap(tab.configTabView())
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let editor = try XCTUnwrap(table.dataSource as? EventEditor)
        let window = testHostWindow(for: view)
        defer { window.close() }
        @MainActor func shownActions() throws -> [NSObject] {
            let chain = try XCTUnwrap(editor.value(forKey: "rdActionChainView") as? NSView)
            let selector = NSSelectorFromString("itemAction")
            return chain.subviews.filter { $0.responds(to: selector) }
                .compactMap { $0.perform(selector)?.takeUnretainedValue() as? NSObject }
        }
        let events = try XCTUnwrap(editor.value(forKey: "rdEventData") as? EventCollection)

        // The first two removals move another event into the selected row.
        table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        for (remaining, row) in [(2, 1), (1, 0), (0, -1)] {
            if remaining == 1 { table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false) }
            editor.removeEvent(nil)
            window.endSheet(try XCTUnwrap(window.attachedSheet), returnCode: .alertSecondButtonReturn)
            XCTAssertEqual(events.eventsCount(), remaining)
            XCTAssertEqual(table.selectedRow, row)
            let expected = row < 0 ? [] : (events.event(at: UInt(row))?.eventActions() as? [NSObject] ?? [])
            XCTAssertEqual(expected.count, row < 0 ? 0 : 1)
            let shown = try shownActions()
            XCTAssertEqual(shown.count, expected.count, "\(remaining) events left")
            XCTAssertTrue(zip(shown, expected).allSatisfy { $0 === $1 }, "\(remaining) events left")
        }
    }

    @MainActor
    func testEventPickerMenusAddToTheSelectedEvent() throws {
        let preferences = RDAtlantisWorldPreferences()
        let collection = EventCollection()
        let event = WorldEvent()
        collection.addEvent(event)
        preferences.setPreference(collection, forKey: "atlantis.events", withCharacter: nil)
        let tab = try XCTUnwrap(WorldEventEditor(world: preferences, forCharacter: nil))
        defer { withExtendedLifetime(tab) {} }
        let view = try XCTUnwrap(tab.configTabView())
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let editor = try XCTUnwrap(table.dataSource as? EventEditor)
        let window = testHostWindow(for: view)
        defer { window.close() }
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        XCTAssertEqual(table.selectedRow, 0)

        for (key, title) in [("rdAddActionButton", "Connection: Reconnect"),
                             ("rdAddConditionButton", "Spawn: Is/Is Not Active Spawn")] {
            let button = try XCTUnwrap(editor.value(forKey: key) as? NSSegmentedControl)
            let item = try XCTUnwrap(button.menu(forSegment: 0)?.item(withTitle: title))
            let action = try XCTUnwrap(item.action)
            XCTAssertTrue(item.target === editor)
            XCTAssertTrue(NSApp.sendAction(action, to: item.target, from: item))
            XCTAssertNil(window.attachedSheet)
        }

        XCTAssertEqual(event.eventActions()?.count, 1)
        XCTAssertEqual(event.eventConditions()?.count, 1)
    }

    @MainActor
    func testNegatedConditionShowsChildTypesWithoutSettings() throws {
        // #110: types without settings threw partway through the change.
        let preferences = RDAtlantisWorldPreferences()
        let collection = EventCollection()
        let event = WorldEvent()
        collection.addEvent(event)
        preferences.setPreference(collection, forKey: "atlantis.events", withCharacter: nil)
        let tab = try XCTUnwrap(WorldEventEditor(world: preferences, forCharacter: nil))
        defer { withExtendedLifetime(tab) {} }
        let view = try XCTUnwrap(tab.configTabView())
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let editor = try XCTUnwrap(table.dataSource as? EventEditor)
        let window = testHostWindow(for: view)
        defer { window.close() }
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        let add = try XCTUnwrap(editor.value(forKey: "rdAddConditionButton") as? NSSegmentedControl)
        let menuItem = try XCTUnwrap(add.menu(forSegment: 0)?.item(withTitle: "Logic: Negated Condition"))
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(menuItem.action), to: menuItem.target, from: menuItem))
        let negated = try XCTUnwrap(event.eventConditions()?.first as? BaseCondition)
        let picker = try XCTUnwrap(negated.value(forKey: "rdConditionPicker") as? NSPopUpButton)
        let chain = try XCTUnwrap(negated.value(forKey: "rdDisplayView") as? RDChainedListView)

        // Alternate with a type that has settings, so each change resizes the view.
        let tall = "Variable: Matches Pattern"
        for title in ["World: World is a MUSH", "Spawn: Is Specific Spawn", "Atlantis: Not Active Application"] {
            for choice in [title, tall] {
                picker.selectItem(withTitle: choice)
                XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(picker.action), to: picker.target, from: picker), choice)
                let child = try XCTUnwrap(negated.value(forKey: "rdChildCondition") as? BaseCondition)
                XCTAssertEqual(child.conditionName(), choice)
                XCTAssertEqual(picker.titleOfSelectedItem, choice)
                let item = try XCTUnwrap(chain.item(atPosition: 0), choice)
                XCTAssertNil(chain.item(atPosition: 1), choice)
                XCTAssertEqual(item.title(), choice)
                XCTAssertTrue(item.superview === chain, choice)
                XCTAssertFalse(item.showsAlternate(), choice)
                let settings = child.conditionConfigurationView()
                XCTAssertEqual(settings?.isHidden ?? false, false, choice)
                XCTAssertEqual(settings?.isDescendant(of: item) ?? true, true, choice)
                XCTAssertEqual(chain.frame.height, item.frame.maxY + 4, accuracy: 1, choice)
                XCTAssertGreaterThanOrEqual(item.frame.height, settings?.frame.height ?? 0, choice)
                let outer = try XCTUnwrap(sequence(first: chain.superview, next: { $0?.superview })
                    .first { $0 is RDChainedListItem } as? RDChainedListItem)
                XCTAssertTrue(outer.bounds.contains(chain.convert(chain.bounds, to: outer)), choice)
            }
        }
    }

    @MainActor
    func testNewComplexConditionStoresTheChildItDisplays() throws {
        let collection = ToolbarCollection()
        let pane = ToolbarEventPreferences(collection: collection, save: {})
        defer { withExtendedLifetime(pane) {} }
        let view = try XCTUnwrap(pane.preferencePaneView())
        let editor = try XCTUnwrap(testPreferenceTable(in: view)?.dataSource as? EventEditor)
        let window = testHostWindow(for: view)
        defer { window.close() }
        editor.addEvent(nil)
        let event = try XCTUnwrap(collection.events()?.first as? EventDataProtocol)
        let complexType = try XCTUnwrap(NSClassFromString("Condition_CollectedConditions") as? BaseCondition.Type)
        let complexPick = NSMenuItem()
        complexPick.representedObject = complexType
        editor.addCondition(complexPick)
        let fromMenu = try XCTUnwrap(event.eventConditions()?.first as? BaseCondition)

        let childPick = NSMenuItem()
        childPick.representedObject = try XCTUnwrap(NSClassFromString("Condition_ViewActive") as? BaseCondition.Type)
        for condition in [fromMenu, complexType.init()] {
            XCTAssertNotNil(condition.conditionConfigurationView())
            condition.perform(NSSelectorFromString("addCondition:"), with: childPick)
            let chain = try XCTUnwrap(condition.value(forKey: "rdConditionsChain") as? RDChainedListView)
            XCTAssertNotNil(chain.item(atPosition: 0), "Both editors display the added child")
            let children = condition.value(forKey: "rdConditions") as? [BaseCondition]
            XCTAssertEqual(children?.count, 1)

            condition.perform(NSSelectorFromString("addCondition:"), with: nil)
            XCTAssertEqual((condition.value(forKey: "rdConditions") as? [BaseCondition])?.count, 1)
        }
    }

    /// The event owns what the add menus create, so removing it frees it.
    @MainActor
    func testConditionsAndActionsFromTheAddMenusAreReleased() throws {
        weak var condition: BaseCondition?
        weak var action: BaseAction?
        try autoreleasepool {
            let collection = ToolbarCollection()
            let pane = ToolbarEventPreferences(collection: collection, save: {})
            let view = try XCTUnwrap(pane.preferencePaneView())
            let editor = try XCTUnwrap(testPreferenceTable(in: view)?.dataSource as? EventEditor)
            let window = testHostWindow(for: view)
            defer {
                window.contentView = nil
                window.close()
            }
            editor.addEvent(nil)
            let event = try XCTUnwrap(collection.events()?.first as? EventDataProtocol)
            let pick = NSMenuItem()
            pick.representedObject = try XCTUnwrap(NSClassFromString("Condition_HasWorld") as? BaseCondition.Type)
            editor.addCondition(pick)
            pick.representedObject = try XCTUnwrap(NSClassFromString("Action_Beep") as? BaseAction.Type)
            editor.addAction(pick)
            condition = event.eventConditions()?.first as? BaseCondition
            action = event.eventActions()?.first as? BaseAction
            XCTAssertNotNil(condition)
            XCTAssertNotNil(action)
            event.eventRemoveCondition(condition)
            event.eventRemoveAction(action)
            editor.updateDataRepresentation()
            editor.perform(NSSelectorFromString("tableViewSelectionDidChange:"), with: nil)
            withExtendedLifetime(pane) {}
        }
        XCTAssertNil(condition)
        XCTAssertNil(action)
    }

    @MainActor
    func testNestedConditionEditorsReleaseTheirViews() throws {
        for className in ["Condition_CollectedConditions", "Condition_Negate"] {
            weak var parentView: NSView?
            weak var childView: NSView?
            weak var childCondition: BaseCondition?
            try autoreleasepool {
                let type = try XCTUnwrap(NSClassFromString(className) as? BaseCondition.Type)
                let parent = type.init()
                let view = try XCTUnwrap(parent.conditionConfigurationView())
                parentView = view
                let window = testHostWindow(for: view)
                defer {
                    window.contentView = nil
                    window.close()
                }

                if className == "Condition_CollectedConditions" {
                    let childType = try XCTUnwrap(NSClassFromString("Condition_StringMatch") as? BaseCondition.Type)
                    let child = childType.init()
                    parent.perform(NSSelectorFromString("newConditionPicked:context:"), with: child, with: nil)
                    let chain = try XCTUnwrap(parent.value(forKey: "rdConditionsChain") as? RDChainedListView)
                    childView = try XCTUnwrap(chain.item(atPosition: 0)?.mainContentView())
                    childCondition = child
                    XCTAssertTrue(child.conditionConfigurationView() === childView)
                } else {
                    let picker = try XCTUnwrap(parent.value(forKey: "rdConditionPicker") as? NSPopUpButton)
                    let chain = try XCTUnwrap(parent.value(forKey: "rdDisplayView") as? RDChainedListView)
                    picker.selectItem(withTitle: "Text: Matches Pattern")
                    XCTAssertEqual(picker.titleOfSelectedItem, "Text: Matches Pattern")
                    parent.perform(try XCTUnwrap(picker.action), with: picker)
                    let oldRow = try XCTUnwrap(chain.item(atPosition: 0))
                    XCTAssertNotNil(oldRow.mainContentView())

                    picker.selectItem(withTitle: "Variable: Matches Pattern")
                    XCTAssertEqual(picker.titleOfSelectedItem, "Variable: Matches Pattern")
                    parent.perform(try XCTUnwrap(picker.action), with: picker)
                    XCTAssertNil(oldRow.mainContentView())
                    childView = try XCTUnwrap(chain.item(atPosition: 0)?.mainContentView())
                    childCondition = try XCTUnwrap(parent.value(forKey: "rdChildCondition") as? BaseCondition)
                }
                XCTAssertNotNil(childView)
                XCTAssertNotNil(childCondition)
                XCTAssertTrue(parent.conditionConfigurationView() === view)
            }
            XCTAssertNil(parentView, className)
            XCTAssertNil(childView, className)
            XCTAssertNil(childCondition, className)
        }
    }

    @MainActor
    func testPatternConditionViewsReleaseAfterRemoval() throws {
        let collection = ToolbarCollection()
        let pane = ToolbarEventPreferences(collection: collection, save: {})
        defer { withExtendedLifetime(pane) {} }
        let editorView = try XCTUnwrap(pane.preferencePaneView())
        let editor = try XCTUnwrap(testPreferenceTable(in: editorView)?.dataSource as? EventEditor)
        let window = testHostWindow(for: editorView)
        defer { window.close() }
        editor.addEvent(nil)
        let event = try XCTUnwrap(collection.events()?.first as? EventDataProtocol)
        let tabs = try XCTUnwrap(testTabView(in: editorView))
        tabs.selectTabViewItem(withIdentifier: "eventConds")
        let chain = try XCTUnwrap(testChainedListView(in: try XCTUnwrap(tabs.selectedTabViewItem?.view)))

        for className in ["Condition_StringMatch", "Condition_VariableMatch"] {
            weak var removedCondition: BaseCondition?
            weak var removedView: NSView?
            try autoreleasepool {
                let type = try XCTUnwrap(NSClassFromString(className) as? BaseCondition.Type)
                let condition = type.init()
                event.eventAddCondition(condition)
                editor.refreshSelection()
                let originalItem = try XCTUnwrap(chain.item(atPosition: 0))
                let view = try XCTUnwrap(originalItem.mainContentView())
                editor.refreshSelection()
                let item = try XCTUnwrap(chain.item(atPosition: 0))
                XCTAssertNil(originalItem.mainContentView())
                XCTAssertTrue(item.mainContentView() === view)
                XCTAssertTrue(condition.conditionConfigurationView() === view)
                removedCondition = condition
                removedView = view

                let point = item.convert(NSPoint(x: item.bounds.midX, y: item.bounds.midY), to: nil)
                let click = try XCTUnwrap(NSEvent.mouseEvent(
                    with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                ))
                chain.mouseDown(with: click)
                XCTAssertTrue(chain.currentActiveItem() === item)
                editor.removeCondition(nil)
                let cancel = try XCTUnwrap(window.attachedSheet)
                window.endSheet(cancel, returnCode: .alertFirstButtonReturn)
                XCTAssertEqual(event.eventConditions()?.count, 1)
                XCTAssertTrue(item.mainContentView() === view)

                editor.removeCondition(nil)
                let confirm = try XCTUnwrap(window.attachedSheet)
                window.endSheet(confirm, returnCode: .alertSecondButtonReturn)
                XCTAssertEqual(event.eventConditions()?.count, 0)
                XCTAssertNil(view.window)
            }
            XCTAssertNil(removedCondition, className)
            XCTAssertNil(removedView, className)
        }
    }

    @MainActor
    func testDetachedSoundConfigurationViewReleasesWithAction() throws {
        weak var releasedAction: NSObject?
        weak var releasedView: NSView?
        try autoreleasepool {
            let type = try XCTUnwrap(NSClassFromString("Action_SoundPlay") as? NSObject.Type)
            let action = type.init()
            let view = try XCTUnwrap(action.perform(NSSelectorFromString("actionConfigurationView"))?
                .takeUnretainedValue() as? NSView)
            let window = testHostWindow(for: view)
            releasedAction = action
            releasedView = view
            XCTAssertTrue(view.window === window)
            window.contentView = nil
            window.close()
        }
        XCTAssertNil(releasedAction)
        XCTAssertNil(releasedView, "The detached configuration view should release with its action")
    }

    @MainActor
    func testSoundActionReusesItsViewAndReleasesItOnRemoval() throws {
        weak var removedAction: AnyObject?
        weak var removedView: NSView?
        try autoreleasepool {
            try withSoundActionEditor { editor, table, chain, event, window in
                let action = try XCTUnwrap(event.eventActions()?.first as AnyObject?)
                let row = table.selectedRow
                let view = try XCTUnwrap(chain.item(atPosition: 0)?.mainContentView())
                removedAction = action
                removedView = view

                let otherRow = row == 0 ? 1 : 0
                table.selectRowIndexes(IndexSet(integer: otherRow), byExtendingSelection: false)
                editor.refreshSelection()
                XCTAssertEqual(table.selectedRow, otherRow)
                XCTAssertNil(chain.item(atPosition: 0))
                XCTAssertNil(view.window)
                table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                editor.refreshSelection()

                let item = try XCTUnwrap(chain.item(atPosition: 0))
                XCTAssertTrue(item.mainContentView() === view)
                XCTAssertTrue(view.window === window)
                let browse = try XCTUnwrap(view.subviews.compactMap { $0 as? NSButton }.first)
                XCTAssertTrue(browse.target as AnyObject? === action)
                XCTAssertEqual(browse.action, NSSelectorFromString("browseForFile:"))

                let point = item.convert(NSPoint(x: item.bounds.midX, y: item.bounds.midY), to: nil)
                let click = try XCTUnwrap(NSEvent.mouseEvent(
                    with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                ))
                chain.mouseDown(with: click)
                XCTAssertTrue(chain.currentActiveItem() === item)
                editor.removeAction(nil)
                let sheet = try XCTUnwrap(window.attachedSheet)
                window.endSheet(sheet, returnCode: .alertSecondButtonReturn)
                XCTAssertEqual(event.eventActions()?.count, 0)
                XCTAssertNil(view.window)
            }
        }
        XCTAssertNil(removedAction)
        XCTAssertNil(removedView, "parent: \(String(describing: removedView?.superview)), window: \(String(describing: removedView?.window))")
    }

    @MainActor
    func testClosingEventEditorEndsSoundBrowseAndReleasesItsAction() throws {
        weak var closedAction: AnyObject?
        weak var closedView: NSView?
        try autoreleasepool {
            try withSoundActionEditor { _, _, chain, event, window in
                let action = try XCTUnwrap(event.eventActions()?.first as? NSObject)
                let view = try XCTUnwrap(chain.item(atPosition: 0)?.mainContentView())
                closedAction = action
                closedView = view
                let browse = try XCTUnwrap(view.subviews.compactMap { $0 as? NSButton }.first)
                browse.performClick(nil)
                XCTAssertNotNil(window.attachedSheet)
                XCTAssertEqual(action.value(forKey: "rdPanelIsOpen") as? Bool, true)

                window.close()
                waitForSoundTeardown {
                    window.attachedSheet == nil && action.value(forKey: "rdPanelIsOpen") as? Bool == false
                }
                XCTAssertNil(window.attachedSheet)
                XCTAssertEqual(action.value(forKey: "rdPanelIsOpen") as? Bool, false)
            }
        }
        waitForSoundTeardown { closedAction == nil && closedView == nil }
        XCTAssertNil(closedAction)
        XCTAssertNil(closedView, "parent: \(String(describing: closedView?.superview)), window: \(String(describing: closedView?.window))")
    }

    @MainActor
    func testPlaySoundAcceptsAndPlaysModernFormats() throws {
        // #59
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let formats: [(String, AudioFormatID)] = [
            ("wav", kAudioFormatLinearPCM), ("aiff", kAudioFormatLinearPCM), ("caf", kAudioFormatLinearPCM),
            ("m4a", kAudioFormatMPEG4AAC), ("m4a", kAudioFormatAppleLossless), ("flac", kAudioFormatFLAC),
        ]
        var sounds: [URL] = []
        for (index, (fileExtension, format)) in formats.enumerated() {
            let url = directory.appendingPathComponent("silence-\(index).\(fileExtension)")
            // The file is complete once its AVAudioFile is released.
            try autoreleasepool {
                let file = try AVAudioFile(forWriting: url, settings: [
                    AVFormatIDKey: format, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
                ])
                let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 44100))
                buffer.frameLength = 44100
                try file.write(from: buffer)
            }
            sounds.append(url)
        }

        try withSoundActionEditor { _, _, _, event, window in
            let action = try XCTUnwrap(event.eventActions()?.first as? NSObject)
            _ = action.perform(NSSelectorFromString("browseForFile:"), with: nil)
            let panel = try XCTUnwrap(window.attachedSheet as? NSOpenPanel)
            let allowed = panel.allowedContentTypes
            window.endSheet(panel, returnCode: .cancel)
            waitForSoundTeardown { window.attachedSheet == nil }
            for name in ["wav", "aif", "aiff", "snd", "mp3", "aac", "m4a", "flac", "caf"] {
                let type = try XCTUnwrap(UTType(filenameExtension: name))
                XCTAssertTrue(allowed.contains { type.conforms(to: $0) }, name)
            }
        }

        let actionType = try XCTUnwrap(NSClassFromString("Action_SoundPlay") as? NSObject.Type)
        for sound in sounds {
            let action = actionType.init()
            action.setValue(sound.path, forKey: "rdSoundFilename")
            let archive = try NSKeyedArchiver.archivedData(withRootObject: action, requiringSecureCoding: false)
            let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archive)
            unarchiver.requiresSecureCoding = false
            let reloaded = try XCTUnwrap(unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? NSObject)
            XCTAssertEqual(reloaded.value(forKey: "rdSoundFilename") as? String, sound.path)
            _ = reloaded.perform(NSSelectorFromString("executeForState:"), with: nil)
            let player = try XCTUnwrap(reloaded.value(forKey: "rdSound") as? AVAudioPlayer, sound.lastPathComponent)
            XCTAssertEqual(player.duration, 1, accuracy: 0.1, sound.lastPathComponent)
            XCTAssertTrue(player.isPlaying, sound.lastPathComponent)
            player.stop()
        }
    }

    @MainActor
    func testUnplayableSoundKeepsTheWorkingSelection() throws {
        // #58
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let broken = directory.appendingPathComponent("broken.wav")
        try Data("not a sound".utf8).write(to: broken)
        // One second of silence: 8-bit mono at 8 kHz.
        func little<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        var wave = Data("RIFF".utf8) + little(UInt32(36 + 8000)) + Data("WAVEfmt ".utf8) + little(UInt32(16))
        wave += little(UInt16(1)) + little(UInt16(1)) + little(UInt32(8000)) + little(UInt32(8000))
        wave += little(UInt16(1)) + little(UInt16(8)) + Data("data".utf8) + little(UInt32(8000))
        wave += Data(repeating: 128, count: 8000)
        let working = directory.appendingPathComponent("working.wav")
        let other = directory.appendingPathComponent("other.wav")
        try wave.write(to: working)
        try wave.write(to: other)

        let directoryKey = "action.sound.lastDirectory"
        let defaults = try XCTUnwrap(RDAtlantisDefaults())
        let savedDirectory = defaults.object(forKey: directoryKey)
        defer { defaults.set(savedDirectory, forKey: directoryKey) }

        try withSoundActionEditor { _, _, chain, event, window in
            let action = try XCTUnwrap(event.eventActions()?.first as? NSObject)
            let view = try XCTUnwrap(chain.item(atPosition: 0)?.mainContentView())
            let field = try XCTUnwrap(action.value(forKey: "rdSoundFilenameField") as? NSTextField)
            XCTAssertTrue(field.isDescendant(of: view))

            typealias Complete = @convention(c) (AnyObject, Selector, AnyObject, Int) -> Void
            let selector = NSSelectorFromString("completeSoundPanel:response:")
            let method = try XCTUnwrap(class_getInstanceMethod(type(of: action), selector))
            let complete = unsafeBitCast(method_getImplementation(method), to: Complete.self)
            func choose(_ url: URL) {
                complete(action, selector, SoundPanelStub(url), NSApplication.ModalResponse.OK.rawValue)
            }
            func assertSelected(_ url: URL?, line: UInt = #line) {
                XCTAssertEqual(action.value(forKey: "rdSoundFilename") as? String, url?.path, line: line)
                XCTAssertEqual(action.value(forKey: "rdSound") != nil, url != nil, line: line)
                XCTAssertEqual(defaults.string(forKey: directoryKey), url?.deletingLastPathComponent().path, line: line)
            }
            @MainActor func dismissAlert(line: UInt = #line) throws {
                let sheet = try XCTUnwrap(window.attachedSheet, "no error was shown", line: line)
                window.endSheet(sheet)
                waitForSoundTeardown { window.attachedSheet == nil }
            }

            defaults.removeObject(forKey: directoryKey)
            choose(broken)
            assertSelected(nil)
            try dismissAlert()

            choose(working)
            assertSelected(working)
            XCTAssertEqual(field.stringValue, working.path)
            XCTAssertNil(window.attachedSheet)

            for unusable in [broken, directory.appendingPathComponent("missing.wav")] {
                choose(unusable)
                assertSelected(working)
                XCTAssertEqual(field.stringValue, working.path)
                try dismissAlert()
            }

            choose(other)
            assertSelected(other)
            XCTAssertNil(window.attachedSheet)
        }
    }

    @MainActor
    private func waitForSoundTeardown(_ finished: () -> Bool) {
        let deadline = Date().addingTimeInterval(2)
        while !finished() && Date() < deadline {
            autoreleasepool { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        }
    }

    @MainActor
    private func withSoundActionEditor(
        _ body: (EventEditor, NSTableView, RDChainedListView, ToolbarUserEvent, NSWindow) throws -> Void
    ) throws {
        let collection = ToolbarCollection()
        let editor = EventEditor()
        editor.confirmsActionRemoval = true
        editor.setDataRepresentation(collection)
        editor.setForEventType(ToolbarUserEvent())
        let delegate = ToolbarEventEditorDelegate(editor: editor, collection: collection)
        let view = try XCTUnwrap(editor.editorView())
        let window = testHostWindow(for: view)
        defer {
            window.contentView = nil
            window.close()
            withExtendedLifetime(delegate) {}
        }
        delegate.addEvent()
        let event = try XCTUnwrap(collection.events()?.first as? ToolbarUserEvent)
        let actionType = try XCTUnwrap(NSClassFromString("Action_SoundPlay") as? NSObject.Type)
        let action = try XCTUnwrap(actionType.init() as? EventActionProtocol)
        event.eventAddAction(action)
        delegate.addEvent()
        editor.selectEvent(event)
        editor.refreshSelection()
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let tabs = try XCTUnwrap(testTabView(in: view))
        tabs.selectTabViewItem(withIdentifier: "eventActs")
        let chain = try XCTUnwrap(testChainedListView(in: try XCTUnwrap(tabs.selectedTabViewItem?.view)))
        try body(editor, table, chain, event, window)
    }

    @MainActor
    private func assertChainRemovalsWaitForConfirmation(
        in view: NSView,
        supportsConditions: Bool,
        addEvent: (EventEditor) -> Void,
        event currentEvent: () throws -> EventDataProtocol
    ) throws {
        let table = try XCTUnwrap(testPreferenceTable(in: view))
        let editor = try XCTUnwrap(table.dataSource as? EventEditor)
        let window = testHostWindow(for: view)
        defer { window.close() }

        addEvent(editor)
        let event = try currentEvent()
        let conditionPick = NSMenuItem()
        conditionPick.representedObject = BaseCondition.self
        editor.addCondition(conditionPick)
        let actionPick = NSMenuItem()
        actionPick.representedObject = BaseAction.self
        editor.addAction(actionPick)

        let tabs = try XCTUnwrap(testTabView(in: view))
        var cases: [(String, String, () -> Int, (Any?) -> Void)] = [
            ("eventActs", "action", { event.eventActions()?.count ?? -1 }, editor.removeAction),
        ]
        if supportsConditions {
            cases.insert(("eventConds", "condition", { event.eventConditions()?.count ?? -1 }, editor.removeCondition), at: 0)
        } else {
            XCTAssertEqual(tabs.indexOfTabViewItem(withIdentifier: "eventConds"), NSNotFound)
        }
        for (tab, type, count, remove) in cases {
            tabs.selectTabViewItem(withIdentifier: tab)
            let chain = try XCTUnwrap(testChainedListView(in: try XCTUnwrap(tabs.selectedTabViewItem?.view)))
            let item = try XCTUnwrap(chain.item(atPosition: 0))
            XCTAssertEqual(count(), 1)

            remove(nil)
            XCTAssertNil(window.attachedSheet, "No active \(type) item means nothing to remove")

            let point = item.convert(NSPoint(x: item.bounds.midX, y: item.bounds.midY), to: nil)
            let click = try XCTUnwrap(NSEvent.mouseEvent(
                with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            chain.mouseDown(with: click)
            XCTAssertTrue(chain.currentActiveItem() === item)

            remove(nil)
            let cancelSheet = try XCTUnwrap(window.attachedSheet)
            XCTAssertEqual(testAlertMessage(in: cancelSheet.contentView), "Are you sure you want to remove this \(type)?")
            window.endSheet(cancelSheet, returnCode: .alertFirstButtonReturn)
            XCTAssertEqual(count(), 1)
            XCTAssertEqual(chain.position(of: item), 0)

            remove(nil)
            let confirmSheet = try XCTUnwrap(window.attachedSheet)
            window.endSheet(confirmSheet, returnCode: .alertSecondButtonReturn)
            XCTAssertEqual(count(), 0)
            XCTAssertEqual(chain.position(of: item), UInt32.max)
        }
    }
}

@MainActor
private func addTestHotkey(to editor: EventEditor) {
    (editor.delegate() as? HotkeyEditorDelegate)?.addKey(PTKeyCombo(keyCode: 12, modifiers: 256))
}

@MainActor
private func testHostWindow(for view: NSView) -> NSWindow {
    let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = view
    window.orderFront(nil)
    return window
}

@MainActor
private func testAlertMessage(in view: NSView?) -> String? {
    guard let view else { return nil }
    if let field = view as? NSTextField, field.stringValue.hasPrefix("Are you sure") {
        return field.stringValue
    }
    return view.subviews.lazy.compactMap { testAlertMessage(in: $0) }.first
}

@MainActor
private func testTabView(in view: NSView) -> NSTabView? {
    if let tabs = view as? NSTabView { return tabs }
    return view.subviews.lazy.compactMap { testTabView(in: $0) }.first
}

@MainActor
private func testChainedListView(in view: NSView) -> RDChainedListView? {
    if let chain = view as? RDChainedListView { return chain }
    return view.subviews.lazy.compactMap { testChainedListView(in: $0) }.first
}

private final class UploadPanelTestWorld: RDAtlantisWorldInstance {
    override func isConnected() -> Bool { true }
    override func closeAndRemove() {}
}

extension EventRemovalTests {
    @MainActor
    func testUploadPanelReleasesItsOwnerAfterCancelOrWindowClose() throws {
        for closeParent in [false, true] {
            weak var releasedOpener: UploadPanel?
            weak var releasedAccessory: NSView?
            try autoreleasepool {
                let window = testHostWindow(for: NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 400)))
                defer { window.close() }
                window.makeKeyAndOrderFront(nil)
                let world = UploadPanelTestWorld()
                let state = try XCTUnwrap(AtlantisState(string: nil, inWorld: world, for: nil))
                var opener = UploadPanel(state: state)
                releasedOpener = opener
                XCTAssertTrue(try XCTUnwrap(opener).open(in: window))
                opener = nil
                XCTAssertNotNil(releasedOpener)
                let panel = try XCTUnwrap(window.attachedSheet as? NSOpenPanel)
                releasedAccessory = try XCTUnwrap(panel.accessoryView)
                if closeParent {
                    window.close()
                } else {
                    panel.cancel(nil)
                }
                let deadline = Date().addingTimeInterval(3)
                while panel.accessoryView != nil && Date() < deadline {
                    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
                }
                XCTAssertNil(window.attachedSheet)
                XCTAssertNil(panel.accessoryView)
                XCTAssertNil(panel.delegate)
            }
            XCTAssertNil(releasedOpener)
            XCTAssertNil(releasedAccessory)
        }
    }

    @MainActor
    func testUploadPanelRejectsMissingState() throws {
        weak var releasedOpener: UploadPanel?
        try autoreleasepool {
            let opener = try XCTUnwrap(UploadPanel(state: nil))
            releasedOpener = opener
            XCTAssertFalse(opener.open())
        }
        XCTAssertNil(releasedOpener)
    }
}

/// Stands in for the open panel a sound was chosen in.
private final class SoundPanelStub: NSObject {
    private let selection: URL

    init(_ selection: URL) { self.selection = selection }

    @objc(URL) func selectedURL() -> URL { selection }
    @objc func directoryURL() -> URL { selection.deletingLastPathComponent() }
    @objc func orderOut(_ sender: Any?) {}
}
