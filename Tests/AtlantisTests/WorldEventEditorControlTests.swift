import AppKit
import XCTest
@testable import Atlantis

/// Checks every control in the world event condition and action views, and
/// the event editor's own controls.
///
/// Each control is set, and its value is then checked in four places: the
/// condition or action, the same view after its event is selected again, a
/// copy loaded back from an archive of the world preferences, and the view
/// that copy shows. `WorldEventConditionTests` and `WorldEventActionTests`
/// check what each item does; only effects they leave out are checked here.
@MainActor
final class WorldEventEditorControlTests: WorldEventFunctionalTestCase {
    /// A value to give a control, and to expect it to show later.
    private enum Setting: Equatable {
        case text(String)
        case item(String)
        case checked(Bool)
        case color(NSColor)
    }

    private struct Case {
        let title: String
        /// Controls by outlet, in the order to set them.
        var controls: [(key: String, value: Setting)]
        /// What the condition or action stores, by key path.
        var stored: [String: NSObject]
    }

    private let red = NSColor(deviceRed: 1, green: 0, blue: 0, alpha: 1)
    private let blue = NSColor(deviceRed: 0, green: 0, blue: 1, alpha: 1)

    // MARK: - Setting and reading controls

    private func apply(_ setting: Setting, to key: String, of object: NSObject) throws {
        switch setting {
        case .text(let text): try setText(text, in: key, of: object)
        case .item(let title): try choose(title, in: key, of: object)
        case .checked(let on): try setChecked(on, in: key, of: object)
        case .color(let color): try setColor(color, in: key, of: object)
        }
    }

    /// Reads the control as the same kind of setting as `expected`.
    private func shown(_ key: String, of object: NSObject, like expected: Setting) throws -> Setting {
        switch expected {
        case .text:
            let target = try XCTUnwrap(object.value(forKey: key) as? NSObject, key)
            return .text((target as? NSTextView)?.string ?? (target as? NSTextField)?.stringValue ?? "<no text>")
        case .item:
            return .item(try control(key, of: object, as: NSPopUpButton.self).titleOfSelectedItem ?? "<none>")
        case .checked:
            return .checked(try control(key, of: object, as: NSButton.self).state == .on)
        case .color:
            return .color(try control(key, of: object, as: NSColorWell.self).color)
        }
    }

    /// Changes what a control shows without sending its action, so a later
    /// match shows that the editor filled it in from the stored value.
    private func scramble(_ key: String, of object: NSObject) throws {
        switch try XCTUnwrap(object.value(forKey: key) as? NSObject, key) {
        case let popup as NSPopUpButton: popup.selectItem(at: -1)
        case let well as NSColorWell: well.color = .green
        case let button as NSButton: button.state = button.state == .on ? .off : .on
        case let view as NSTextView: view.string = "scrambled"
        case let field as NSTextField: field.stringValue = "scrambled"
        case let other: XCTFail("\(key) is a \(type(of: other))")
        }
    }

    private func assertControls(_ item: Case, of object: NSObject, _ stage: String, line: UInt = #line) throws {
        for (key, value) in item.controls {
            XCTAssertEqual(try shown(key, of: object, like: value), value, "\(item.title) \(key), \(stage)", line: line)
        }
    }

    private func assertStored(_ item: Case, in object: NSObject, _ stage: String, line: UInt = #line) {
        for (path, value) in item.stored {
            XCTAssertEqual(object.value(forKeyPath: path) as? NSObject, value,
                           "\(item.title) \(path), \(stage)", line: line)
        }
    }

    /// Selects a new second event and then the first one again, which
    /// rebuilds both lists. The table always keeps a selection.
    private func reselectFirstEvent(in session: EventEditorSession) throws {
        try addEvent(in: session)
        select(row: 0, in: session)
    }

    private func select(row: Int, in session: EventEditorSession) {
        session.table.selectRowIndexes([row], byExtendingSelection: false)
        XCTAssertEqual(session.table.selectedRow, row)
    }

    /// Saves the tab, archives the world preferences, and opens the editor on
    /// a copy loaded from the archive.
    private func reload(_ session: EventEditorSession) throws -> EventEditorSession {
        commit(session)
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.encode(session.preferences, forKey: NSKeyedArchiveRootObjectKey)
        let decoder = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        decoder.requiresSecureCoding = false
        let copy = try XCTUnwrap(decoder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? RDAtlantisWorldPreferences)
        XCTAssertFalse(copy === session.preferences)
        let reopened = try openEventEditor(for: copy)
        reopened.table.selectRowIndexes([0], byExtendingSelection: false)
        return reopened
    }

    /// Checks each case on an event of its own, since adding an item rebuilds
    /// and animates every item before it.
    private func check(_ cases: [Case], add: (String, EventEditorSession) throws -> NSObject,
                       items: (EventDataProtocol) -> [Any]?) throws {
        for item in cases {
            let session = try openEventEditor(for: RDAtlantisWorldPreferences())
            try addEvent(in: session)
            let object = try add(item.title, session)
            for (key, value) in item.controls {
                try apply(value, to: key, of: object)
            }
            assertStored(item, in: object, "after setting it")

            for (key, _) in item.controls {
                try scramble(key, of: object)
            }
            try reselectFirstEvent(in: session)
            try assertControls(item, of: object, "after selecting the event again")
            assertStored(item, in: object, "after selecting the event again")

            let loaded = try XCTUnwrap(items(try reload(session).selectedEvent)?.first as? NSObject)
            XCTAssertEqual(loaded.className, object.className)
            assertStored(item, in: loaded, "after saving and loading")
            try assertControls(item, of: loaded, "after saving and loading")
        }
    }

    // MARK: - Conditions

    func testConditionControls() throws {
        let patternTypes: [(String, Int)] = [
            ("begins with", RDPatternBeginsWith), ("is", RDPatternIs),
            ("contains", RDPatternContains), ("matches regexp", RDPatternRegexp),
        ]
        var cases: [Case] = []
        for (title, type) in patternTypes {
            cases.append(Case(
                title: "Text: Matches Pattern",
                controls: [("rdPatternType", .item(title)), ("rdActualText", .text("text \(type)"))],
                stored: ["rdPattern.type": NSNumber(value: type), "rdPattern.pattern": "text \(type)" as NSString]))
            // The other order: the type changes after the pattern is typed.
            cases.append(Case(
                title: "Variable: Matches Pattern",
                controls: [("rdActualVariable", .text("temp.name\(type)")), ("rdActualText", .text("value \(type)")),
                           ("rdPatternType", .item(title))],
                stored: ["rdVariableName": "temp.name\(type)" as NSString, "rdPattern.type": NSNumber(value: type), "rdPattern.pattern": "value \(type)" as NSString]))
        }
        cases.append(Case(title: "Text: Line is Class", controls: [("rdLineClassField", .text("combat"))],
                          stored: ["rdLineClass": "combat" as NSString]))
        cases.append(Case(title: "Spawn: Is Specific Spawn", controls: [("rdActualText", .text("World:Chat"))],
                          stored: ["rdViewName": "World:Chat" as NSString]))
        for (title, seconds) in [("Timer: Event Runs Every ...", 90), ("World: User Idle for at least ...", 120),
                                 ("Computer: System has been idle for at least ...", 150)] {
            cases.append(Case(title: title, controls: [("rdActualText", .text("\(seconds)"))],
                              stored: ["rdInterval": NSNumber(value: Double(seconds))]))
        }
        try check(cases, add: { try self.addCondition($0, in: $1) }, items: { $0.eventConditions() })
    }

    /// Both choices of each two-way pop-up, by position, since the titles
    /// don't matter to what is stored.
    func testTwoWayConditionPopups() throws {
        for (title, key, stored, first) in [
            ("Spawn: Is/Is Not Active Spawn", "rdActivityChooser", "rdWantsActive", true),
            ("Logic: Complex Condition", "rdConditionsAndedPicker", "rdConditionsAnded", false),
        ] {
            for index in [0, 1] {
                let session = try openEventEditor(for: RDAtlantisWorldPreferences())
                try addEvent(in: session)
                let condition = try addCondition(title, in: session)
                XCTAssertEqual(try popupTitles(key, of: condition).count, 2)
                try choose(index: 1 - index, in: key, of: condition)
                try choose(index: index, in: key, of: condition)
                let expected = index == 0 ? first : !first
                XCTAssertEqual(condition.value(forKey: stored) as? Bool, expected, "\(title) \(index)")

                let loaded = try XCTUnwrap(try reload(session).selectedEvent.eventConditions()?.first as? BaseCondition)
                XCTAssertEqual(loaded.value(forKey: stored) as? Bool, expected, "\(title) \(index), loaded")
                XCTAssertEqual(try control(key, of: loaded, as: NSPopUpButton.self).indexOfSelectedItem, index, title)
            }
        }
    }

    func testNegatedConditionKeepsEachChildType() throws {
        let session = try openEventEditor(for: RDAtlantisWorldPreferences())
        try addEvent(in: session)
        let titles = try popupTitles("rdConditionPicker", of: addCondition("Logic: Negated Condition", in: session))
        let types = try XCTUnwrap(RDPreferenceMainController()?.eventConditions()?.conditions() as? [BaseCondition.Type])
        XCTAssertEqual(types.count, titles.count)
        for title in titles {
            let session = try openEventEditor(for: RDAtlantisWorldPreferences())
            try addEvent(in: session)
            let negated = try addCondition("Logic: Negated Condition", in: session)
            // Conditions without settings have no view. The first is already chosen.
            let type = try XCTUnwrap(types.first { $0.init().conditionName() == title }, title)
            if title != titles.first, type.init().conditionConfigurationView() == nil {
                try XCTExpectFailure("#110: choosing a negated condition without settings throws") {
                    try choose(title, in: "rdConditionPicker", of: negated)
                }
                // The exception skips the call that stops these.
                NSEvent.stopPeriodicEvents()
            } else {
                try choose(title, in: "rdConditionPicker", of: negated)
            }
            let child = try XCTUnwrap(negated.value(forKey: "rdChildCondition") as? BaseCondition, title)
            XCTAssertEqual(child.conditionName(), title)

            let settings: Case? = switch title {
            case "Variable: Matches Pattern":
                Case(title: title, controls: [("rdActualVariable", .text("temp.mode")), ("rdPatternType", .item("is")),
                                              ("rdActualText", .text("combat"))],
                     stored: ["rdVariableName": "temp.mode" as NSString, "rdPattern.type": NSNumber(value: RDPatternIs), "rdPattern.pattern": "combat" as NSString])
            case "Spawn: Is Specific Spawn":
                Case(title: title, controls: [("rdActualText", .text("Chat"))], stored: ["rdViewName": "Chat" as NSString])
            case "Text: Line is Class":
                Case(title: title, controls: [("rdLineClassField", .text("combat"))], stored: ["rdLineClass": "combat" as NSString])
            default: nil
            }
            for (key, value) in settings?.controls ?? [] {
                try apply(value, to: key, of: child)
            }

            let loaded = try XCTUnwrap(try reload(session).selectedEvent.eventConditions()?.first as? BaseCondition)
            let loadedChild = try XCTUnwrap(loaded.value(forKey: "rdChildCondition") as? BaseCondition, title)
            XCTAssertEqual(loadedChild.className, child.className)
            XCTAssertEqual(try control("rdConditionPicker", of: loaded, as: NSPopUpButton.self).titleOfSelectedItem, title)
            if let settings {
                assertStored(settings, in: loadedChild, "negated and loaded")
                try assertControls(settings, of: loadedChild, "negated and loaded")
            }
        }
    }

    func testComplexConditionKeepsAndRemovesSubconditions() throws {
        let session = try openEventEditor(for: RDAtlantisWorldPreferences())
        try addEvent(in: session)
        let complex = try addCondition("Logic: Complex Condition", in: session)
        let add: NSSegmentedControl = try control("rdAddConditionButton", of: complex)
        for title in ["Text: Line is Class", "World: World is a MUSH", "Spawn: Is Specific Spawn"] {
            try pick(title, fromMenuOf: add)
        }
        func children(of condition: BaseCondition) throws -> [BaseCondition] {
            try XCTUnwrap(condition.value(forKey: "rdConditions") as? [BaseCondition])
        }
        try setText("combat", in: "rdLineClassField", of: try children(of: complex)[0])
        try setText("Chat", in: "rdActualText", of: try children(of: complex)[2])

        let remove: NSSegmentedControl = try control("rdRemoveConditionButton", of: complex)
        let chain: RDChainedListView = try control("rdConditionsChain", of: complex)
        try activate(1, in: chain)
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(remove.action), to: remove.target, from: remove))
        XCTAssertEqual(try children(of: complex).map { $0.conditionName() },
                       ["Text: Line is Class", "Spawn: Is Specific Spawn"])

        let loaded = try XCTUnwrap(try reload(session).selectedEvent.eventConditions()?.first as? BaseCondition)
        let loadedChildren = try children(of: loaded)
        XCTAssertEqual(loadedChildren.map { $0.conditionName() }, ["Text: Line is Class", "Spawn: Is Specific Spawn"])
        XCTAssertEqual(try shown("rdLineClassField", of: loadedChildren[0], like: .text("")), .text("combat"))
        XCTAssertEqual(try shown("rdActualText", of: loadedChildren[1], like: .text("")), .text("Chat"))
    }

    /// The effect of the pattern types that `WorldEventConditionTests`
    /// doesn't use with variables.
    func testVariablePatternTypesMatchTheirValues() async throws {
        let name = "\(testID)mode"
        let preferences = try await makeWorldPreferences()
        let session = try openEventEditor(for: preferences)
        try addEvent(in: session)
        try addTextMatch(#"^mode (.+)$"#, type: RDPatternRegexp, in: session)
        try addSetTemporaryVariable(name, to: "%{regexp.1}", in: session)
        for (marker, type, pattern) in [("is", "is", "red ball"), ("contains", "contains", "d b"),
                                        ("regexp", "matches regexp", "^r.*l$")] {
            try addEvent(in: session)
            try addTextMatch("check", in: session)
            let condition = try addCondition("Variable: Matches Pattern", in: session)
            try setText("temp.\(name)", in: "rdActualVariable", of: condition)
            try choose(type, in: "rdPatternType", of: condition)
            try setText(pattern, in: "rdActualText", of: condition)
            try addSendText("\(marker) matched %{temp.\(name)}", in: session)
        }
        try addBarrierEvent(in: session)
        commit(session)
        _ = try await openWorld(preferences)

        for value in ["red ball", "a red ball", "rural", "blue"] {
            send("mode \(value)")
            send("check")
        }
        try await barrier()

        XCTAssertEqual(sentLines().filter { $0.contains(" matched ") }.sorted(), [
            "contains matched a red ball", "contains matched red ball", "is matched red ball",
            "regexp matched red ball", "regexp matched rural",
        ])
    }

    // MARK: - Actions

    func testActionControls() throws {
        var cases = [
            Case(title: "Connection: Send Text",
                 controls: [("rdActualText", .text("say hi;wave")), ("rdSplitLineToggle", .checked(true))],
                 stored: ["rdString": "say hi;wave" as NSString, "rdSplitLines": NSNumber(value: true)]),
            Case(title: "Connection: Send Text",
                 controls: [("rdActualText", .text("look")), ("rdSplitLineToggle", .checked(false))],
                 stored: ["rdString": "look" as NSString, "rdSplitLines": NSNumber(value: false)]),
            Case(title: "LineClass", controls: [("rdActualText", .text("combat"))], stored: ["rdString": "combat" as NSString]),
            Case(title: "Highlight", controls: [
                    ("rdFgColorActive", .checked(true)), ("rdFgColorPicker", .color(red)),
                    ("rdBgColorActive", .checked(true)), ("rdBgColorPicker", .color(blue))],
                 stored: ["rdFgColor": red, "rdBgColor": blue]),
            Case(title: "Substitution",
                 controls: [("rdRegisterField", .text("2")), ("rdSubstitutionField", .text("%{regexp.1}!"))],
                 stored: ["rdRegister": NSNumber(value: 2), "rdReplaceWith": "%{regexp.1}!" as NSString]),
            Case(title: "TextSpawn", controls: [("rdSpawnPathField", .text("Chat")), ("rdCopyTextButton", .item("Move"))],
                 stored: ["rdSpawnPath": "Chat" as NSString, "rdCopyText": NSNumber(value: false)]),
            Case(title: "TextSpawn", controls: [("rdSpawnPathField", .text("Log")), ("rdCopyTextButton", .item("Copy"))],
                 stored: ["rdSpawnPath": "Log" as NSString, "rdCopyText": NSNumber(value: true)]),
            Case(title: "StatusSend", controls: [("rdActualText", .text("Note")), ("rdActualTargetSpawn", .text("Chat"))],
                 stored: ["rdString": "Note" as NSString, "rdTarget": "Chat" as NSString]),
            Case(title: "ClearSpawn", controls: [("rdActualTargetSpawn", .text("Chat"))], stored: ["rdTarget": "Chat" as NSString]),
            Case(title: "SpawnFocus", controls: [("rdActualText", .text("Chat"))], stored: ["rdSpawnPath": "Chat" as NSString]),
            Case(title: "SpawnPrefix", controls: [("rdSpawnPathField", .text("Chat")), ("rdSpawnPrefixField", .text("+chat "))],
                 stored: ["rdSpawnPath": "Chat" as NSString, "rdSpawnPrefix": "+chat " as NSString]),
            Case(title: "Notification", controls: [("rdTitleText", .text("Page")), ("rdActualText", .text("From %{regexp.1}"))],
                 stored: ["rdNotificationTitle": "Page" as NSString, "rdNotificationBody": "From %{regexp.1}" as NSString]),
            Case(title: "TextSpeak", controls: [("rdActualText", .text("You were paged"))], stored: ["rdString": "You were paged" as NSString]),
        ]
        for (index, scope) in ["temp.", "worldtemp.", "userconf."].enumerated() {
            cases.append(Case(
                title: "Script: Set variable.",
                controls: [("rdVariableTypeField", .item(scope)), ("rdVariableNameField", .text("name\(index)")),
                           ("rdVariableValueField", .text("value\(index)"))],
                stored: ["rdVariableType": NSNumber(value: index), "rdVariableName": "name\(index)" as NSString, "rdVariableValue": "value\(index)" as NSString]))
        }
        try check(try cases.map(withMenuTitle), add: { try self.addAction($0, in: $1) }, items: { $0.eventActions() })
    }

    /// Replaces a class name, such as "TextSpawn" for Action_TextSpawn, with
    /// the action's menu title.
    private func withMenuTitle(_ item: Case) throws -> Case {
        guard !item.title.contains(":") else { return item }
        let name = ["Highlight": "TextHighlight", "Substitution": "Substitute"][item.title] ?? item.title
        let type = try XCTUnwrap(NSClassFromString("Action_\(name)") as? BaseAction.Type, name)
        return Case(title: type.init().actionName(), controls: item.controls, stored: item.stored)
    }

    func testScriptLanguageAndTextControls() throws {
        let title = "Script: Execute script function."
        let session = try openEventEditor(for: RDAtlantisWorldPreferences())
        try addEvent(in: session)
        let languages = try popupTitles("rdScriptLanguages", of: addAction(title, in: session))
        XCTAssertTrue(languages.contains("JavaScript"), "\(languages)")
        try check(languages.map { language in
            Case(title: title, controls: [("rdScriptLanguages", .item(language)), ("rdActualText", .text("go(\"\(language)\")\n-- 'x'"))],
                 stored: ["rdLanguage": language as NSString, "rdString": "go(\"\(language)\")\n-- 'x'" as NSString])
        }, add: { try self.addAction($0, in: $1) }, items: { $0.eventActions() })
    }

    func testOpenLogControls() throws {
        let type = try XCTUnwrap(NSClassFromString("Action_OpenLog") as? BaseAction.Type)
        let title = try XCTUnwrap(type.init().actionName())
        let session = try openEventEditor(for: RDAtlantisWorldPreferences())
        try addEvent(in: session)
        let formats = try popupTitles("rdLogTypes", of: addAction(title, in: session))
        XCTAssertGreaterThan(formats.count, 1)
        XCTAssertEqual(Set(formats).count, formats.count)
        var cases: [Case] = []
        for (index, format) in formats.enumerated() {
            let on = index.isMultiple(of: 2)
            var item = Case(
                title: title,
                controls: [("rdLogTypes", .item(format)), ("rdFilename", .text("/tmp/log\(index)")),
                           ("rdLogScrollback", .checked(on)), ("rdTimestampsEnabled", .checked(!on)),
                           ("rdSpawnEnabled", .checked(on))],
                stored: ["rdPath": "/tmp/log\(index)" as NSString, "rdScrollback": NSNumber(value: on), "rdTimestamps": NSNumber(value: !on)])
            if on {
                item.controls.append(("rdSpawnTextfield", .text("Chat")))
                item.stored["rdSpawnPath"] = "Chat" as NSString
            }
            cases.append(item)
        }
        try check(cases, add: { try self.addAction($0, in: $1) }, items: { $0.eventActions() })
    }

    func testUncheckingHighlightColorsClearsThem() throws {
        let session = try openEventEditor(for: RDAtlantisWorldPreferences())
        try addEvent(in: session)
        let type = try XCTUnwrap(NSClassFromString("Action_TextHighlight") as? BaseAction.Type)
        let action = try addAction(try XCTUnwrap(type.init().actionName()), in: session)
        for (active, picker, stored) in [("rdFgColorActive", "rdFgColorPicker", "rdFgColor"),
                                         ("rdBgColorActive", "rdBgColorPicker", "rdBgColor")] {
            try setChecked(true, in: active, of: action)
            try setColor(red, in: picker, of: action)
            XCTAssertEqual(action.value(forKey: stored) as? NSColor, red)
            try setChecked(false, in: active, of: action)
            XCTAssertNil(action.value(forKey: stored), active)
            XCTAssertFalse(try control(picker, of: action, as: NSColorWell.self).isEnabled)
        }
        let loaded = try XCTUnwrap(try reload(session).selectedEvent.eventActions()?.first as? BaseAction)
        for (active, stored) in [("rdFgColorActive", "rdFgColor"), ("rdBgColorActive", "rdBgColor")] {
            XCTAssertNil(loaded.value(forKey: stored))
            XCTAssertEqual(try control(active, of: loaded, as: NSButton.self).state, .off)
        }
    }

    /// The open panel itself can't be driven, so the path it would choose is
    /// set directly.
    func testPlaySoundKeepsItsPath() throws {
        let session = try openEventEditor(for: RDAtlantisWorldPreferences())
        try addEvent(in: session)
        let type = try XCTUnwrap(NSClassFromString("Action_SoundPlay") as? BaseAction.Type)
        let action = try addAction(try XCTUnwrap(type.init().actionName()), in: session)
        let browse: NSButton = try control("rdBrowseButton", of: action)
        XCTAssertTrue(browse.target === action)
        XCTAssertEqual(browse.action, NSSelectorFromString("browseForFile:"))
        action.setValue("/tmp/missing sound.aiff", forKey: "rdSoundFilename")

        try reselectFirstEvent(in: session)
        XCTAssertEqual(try shown("rdSoundFilenameField", of: action, like: .text("")), .text("/tmp/missing sound.aiff"))
        let loaded = try XCTUnwrap(try reload(session).selectedEvent.eventActions()?.first as? BaseAction)
        XCTAssertEqual(loaded.value(forKey: "rdSoundFilename") as? String, "/tmp/missing sound.aiff")
        XCTAssertEqual(try shown("rdSoundFilenameField", of: loaded, like: .text("")), .text("/tmp/missing sound.aiff"))
    }

    // MARK: - The event editor's controls

    func testAnyAllPopupIsStoredPerEvent() throws {
        let session = try openEventEditor(for: RDAtlantisWorldPreferences())
        try addEvent(in: session)
        try addEvent(in: session)
        let popup: NSPopUpButton = try control("rdConditionType", of: session.editor)
        XCTAssertEqual(popup.titleOfSelectedItem, "all")
        select(row: 0, in: session)
        try choose("any", in: "rdConditionType", of: session.editor)
        XCTAssertFalse(try session.selectedEvent.eventConditionsAnded())
        select(row: 1, in: session)
        XCTAssertEqual(popup.titleOfSelectedItem, "all")
        select(row: 0, in: session)
        XCTAssertEqual(popup.titleOfSelectedItem, "any")

        let reopened = try reload(session)
        let loaded: NSPopUpButton = try control("rdConditionType", of: reopened.editor)
        XCTAssertEqual(loaded.titleOfSelectedItem, "any")
        select(row: 1, in: reopened)
        XCTAssertEqual(loaded.titleOfSelectedItem, "all")
    }

    func testEventColumnsAndOrderAreSaved() throws {
        let session = try openEventEditor(for: RDAtlantisWorldPreferences())
        func value(_ column: String, _ row: Int, in session: EventEditorSession) throws -> String? {
            let column = try XCTUnwrap(session.table.tableColumns.first { $0.identifier.rawValue == column })
            return session.table.dataSource?.tableView?(session.table, objectValueFor: column, row: row) as? String
        }
        for (row, name) in ["one", "two", "three"].enumerated() {
            try addEvent(in: session)
            for (key, text) in [("eventName", name), ("eventDesc", "about \(name)")] {
                let column = try XCTUnwrap(session.table.tableColumns.first { $0.identifier.rawValue == key })
                XCTAssertTrue(column.isEditable, key)
                session.table.dataSource?.tableView?(session.table, setObjectValue: text, for: column, row: row)
                XCTAssertEqual(try value(key, row, in: session), text)
            }
        }
        func names(in session: EventEditorSession) throws -> [String?] {
            try (0..<session.table.numberOfRows).map { try value("eventName", $0, in: session) }
        }

        // "three" is selected, and stays selected as it moves.
        session.editor.moveEventUp(nil)
        XCTAssertEqual(try names(in: session), ["one", "three", "two"])
        XCTAssertEqual(session.table.selectedRow, 1)
        session.editor.moveEventUp(nil)
        session.editor.moveEventUp(nil)
        XCTAssertEqual(try names(in: session), ["three", "one", "two"], "the first event can't move up")
        XCTAssertEqual(session.table.selectedRow, 0)
        session.editor.moveEventDown(nil)
        XCTAssertEqual(try names(in: session), ["one", "three", "two"])
        session.editor.moveEventDown(nil)
        session.editor.moveEventDown(nil)
        XCTAssertEqual(try names(in: session), ["one", "two", "three"], "the last event can't move down")
        session.editor.moveEventUp(nil)

        let reopened = try reload(session)
        XCTAssertEqual(try names(in: reopened), ["one", "three", "two"])
        XCTAssertEqual(try value("eventDesc", 1, in: reopened), "about three")
    }

    /// Makes an item active, as a click on it does. Lemuria offers no other
    /// way to select one, so this hands the list a click directly.
    private func activate(_ index: UInt32, in chain: RDChainedListView) throws {
        let item = try XCTUnwrap(chain.item(atPosition: index))
        let click = try XCTUnwrap(NSEvent.mouseEvent(
            with: .leftMouseDown, location: item.convert(NSPoint(x: item.bounds.midX, y: item.bounds.midY), to: nil),
            modifierFlags: [], timestamp: 0, windowNumber: chain.window?.windowNumber ?? 0, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1))
        chain.mouseDown(with: click)
        XCTAssertTrue(chain.currentActiveItem() === item)
    }

    func testConditionAndActionLists() throws {
        for (tab, chainKey, removeKey, titles) in [
            ("eventConds", "rdConditionChainView", "rdRemoveConditionButton",
             ["Text: Matches Pattern", "Spawn: Is Specific Spawn", "Text: Line is Class"]),
            ("eventActs", "rdActionChainView", "rdRemoveActionButton",
             ["Connection: Send Text", "Script: Set variable.", "Connection: Reconnect"]),
        ] {
            let conditions = tab == "eventConds"
            let session = try openEventEditor(for: RDAtlantisWorldPreferences())
            try addEvent(in: session)
            for title in titles {
                if conditions { try addCondition(title, in: session) } else { try addAction(title, in: session) }
            }
            func names(in session: EventEditorSession) throws -> [String] {
                let event = try session.selectedEvent
                return conditions ? (event.eventConditions() ?? []).compactMap { ($0 as? BaseCondition)?.conditionName() }
                    : (event.eventActions() ?? []).compactMap { ($0 as? BaseAction)?.actionName() }
            }
            let tabs: NSTabView = try control("rdTabView", of: session.editor)
            tabs.selectTabViewItem(withIdentifier: tab)
            tabs.window?.layoutIfNeeded()
            let chain: RDChainedListView = try control(chainKey, of: session.editor)
            let remove: NSSegmentedControl = try control(removeKey, of: session.editor)
            func shownTitles() -> [String] { (0..<UInt32(titles.count)).compactMap { chain.item(atPosition: $0)?.title() } }
            XCTAssertEqual(shownTitles(), titles)
            XCTAssertFalse(remove.isEnabled)

            // Clicking an item expands it and collapses the one before.
            let first = try XCTUnwrap(chain.item(atPosition: 0))
            let second = try XCTUnwrap(chain.item(atPosition: 1))
            try activate(0, in: chain)
            XCTAssertTrue(remove.isEnabled)
            XCTAssertFalse(first.showsAlternate())
            let expanded = first.frame.height
            try activate(1, in: chain)
            XCTAssertTrue(first.showsAlternate())
            XCTAssertFalse(first.isActive())
            XCTAssertFalse(second.showsAlternate())
            XCTAssertGreaterThan(second.frame.minY, first.frame.maxY - 1)
            XCTAssertGreaterThan(expanded, 0)

            // Each item's arrows move it, and do nothing at the ends.
            func press(_ index: Int, on item: RDChainedListItem) throws {
                let buttons = try XCTUnwrap(item.value(forKey: "rdOptionButtons") as? [RDChainedListButton])
                XCTAssertEqual(buttons.count, 2)
                _ = (buttons[index].target() as AnyObject).perform(buttons[index].action(), with: item)
            }
            let (down, up) = (0, 1)
            try press(up, on: second)
            XCTAssertEqual(try names(in: session), [titles[1], titles[0], titles[2]])
            XCTAssertEqual(shownTitles(), try names(in: session))
            try press(up, on: second)
            XCTAssertEqual(try names(in: session), [titles[1], titles[0], titles[2]])
            try press(down, on: first)
            XCTAssertEqual(try names(in: session), [titles[1], titles[2], titles[0]])
            try press(down, on: first)
            XCTAssertEqual(try names(in: session), [titles[1], titles[2], titles[0]])
            XCTAssertEqual(shownTitles(), try names(in: session))

            // Remove asks first, and removes the active item.
            let window = try XCTUnwrap(chain.window)
            for (answer, expected) in [(NSApplication.ModalResponse.alertFirstButtonReturn, [titles[1], titles[2], titles[0]]),
                                       (.alertSecondButtonReturn, [titles[2], titles[0]])] {
                XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(remove.action), to: remove.target, from: remove))
                window.endSheet(try XCTUnwrap(window.attachedSheet), returnCode: answer)
                XCTAssertEqual(try names(in: session), expected)
            }

            XCTAssertEqual(try names(in: try reload(session)), [titles[2], titles[0]])
        }
    }
}
