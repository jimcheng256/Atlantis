import AppKit
import ObjectiveC.runtime
import SwiftUI
import XCTest
@testable import Atlantis

final class RDAtlantisSpawnTests: XCTestCase {
    @MainActor
    func testBackgroundSpawnActivityUpdatesApplicationDockBadge() throws {
        let controller = try XCTUnwrap(RDPreferenceMainController())
        let manager = RDSpawnViewManager()
        let dockTile = NSApplication.shared.dockTile
        let defaults = UserDefaults.standard
        let domain = try XCTUnwrap(Bundle.main.bundleIdentifier)
        let keys = ["atlantis.badge.inactive", "atlantis.badge.visible"]
        let previous = defaults.persistentDomain(forName: domain) ?? [:]
        for key in keys { defaults.set(false, forKey: key) }
        defer {
            for key in keys {
                if let value = previous[key] {
                    defaults.set(value, forKey: key)
                } else {
                    defaults.removeObject(forKey: key)
                }
            }
            controller.refreshBadge()
        }

        try withSpawn { background, _ in
            try withSpawn { _, _ in
                let baseline = try XCTUnwrap(manager.activeViews()).count
                controller.refreshBadge()
                XCTAssertEqual(dockTile.badgeLabel, baseline == 0 ? nil : String(baseline))
                defer { manager.view(background, hasActivity: false) }

                manager.view(background, hasActivity: true)
                XCTAssertEqual(dockTile.badgeLabel, String(baseline + 1))

                manager.view(background, hasActivity: true)
                XCTAssertEqual(dockTile.badgeLabel, String(baseline + 1))

                manager.view(background, hasActivity: false)
                XCTAssertEqual(dockTile.badgeLabel, baseline == 0 ? nil : String(baseline))
            }
        }
    }

    @MainActor
    func testHostedTerminalWiresLegacyTextViewsAndSelectors() throws {
        try withSpawn { spawn, world in
            XCTAssertTrue(NSClassFromString("RDAtlantisSpawn") == type(of: spawn))
            XCTAssertTrue(spawn.responds(to: NSSelectorFromString("initWithPath:forInstance:withPrefs:")))
            XCTAssertTrue(spawn.responds(to: NSSelectorFromString("textView:committedInput:")))
            XCTAssertTrue(spawn.responds(to: NSSelectorFromString("shouldShowTooltipFor:")))

            let split = spawn.controller.splitView
            XCTAssertTrue(spawn.view() is NSHostingView<SpawnView>)
            XCTAssertTrue(split.isDescendant(of: spawn.view()))
            XCTAssertEqual(split.subviews.count, 2)
            XCTAssertEqual(split.dividerThickness(), 8)
            let output = spawn.controller.outputView
            let input = spawn.controller.inputView
            XCTAssertTrue(output.enclosingScrollView is RDScrollView)
            XCTAssertTrue(output.enclosingScrollView?.verticalScroller is RDScroller)
            XCTAssertTrue(input.delegate === spawn)
            XCTAssertTrue(input.value(forKey: "passInputsTo") as AnyObject? === output)
            XCTAssertTrue(output.value(forKey: "_rdRedirectFocusOnKeyTo") as AnyObject? === input)
            XCTAssertFalse(output.isEditable)
            XCTAssertEqual(output.layoutManager?.allowsNonContiguousLayout, true)
            XCTAssertTrue(input.isEditable)
            XCTAssertTrue(spawn.world() === world)
            XCTAssertTrue((output.enclosingScrollView?.documentView) === output)
            XCTAssertTrue((input.enclosingScrollView?.documentView) === input)
        }
    }

    @MainActor
    func testSplitAndStatusBarFollowVisibilityAndPlacement() throws {
        try withSpawn { spawn, _ in
            let host = try XCTUnwrap(spawn.view())
            let split = spawn.controller.splitView
            @MainActor func margins() -> (top: CGFloat, bottom: CGFloat) {
                let frame = split.convert(split.bounds, to: host)
                let low = frame.minY - host.bounds.minY
                let high = host.bounds.maxY - frame.maxY
                return host.isFlipped ? (low, high) : (high, low)
            }

            spawn.setStatusBarHidden(false)
            spawn.setStatusBarBottom(false)
            XCTAssertTrue(waitForLayout(of: host) { abs(margins().top - 21) <= 1 && abs(margins().bottom) <= 1 })

            spawn.setStatusBarHidden(true)
            spawn.setStatusBarBottom(true)
            XCTAssertTrue(waitForLayout(of: host) { abs(margins().top) <= 1 && abs(margins().bottom) <= 1 })

            spawn.setStatusBarHidden(false)
            XCTAssertTrue(waitForLayout(of: host) { abs(margins().bottom - 21) <= 1 && abs(margins().top) <= 1 })

            let text = NSAttributedString(string: "Ready", attributes: [.foregroundColor: NSColor.red])
            spawn.setStatusBarUserText(text)
            XCTAssertTrue(waitForLayout(of: host) {
                self.statusMessageField(in: host)?.attributedStringValue.isEqual(to: text) == true
            })
            XCTAssertEqual(spawn.statusBarUserText(), "Ready")
            XCTAssertGreaterThan(spawn.screenWidth(), 0)
            XCTAssertGreaterThan(spawn.screenHeight(), 0)
            XCTAssertTrue(waitForLayout(of: host) {
                spawn.controller.status.tooltip.contains("\(spawn.screenWidth())x\(spawn.screenHeight()) screen size")
            })
        }
    }

    @MainActor
    func testToolbarSearchFindsOneMatchPerReturnInFocusedSpawn() throws {
        try withSpawn { spawn, _ in
            let toolbarType = try XCTUnwrap(NSClassFromString("ToolbarSearch") as? NSObject.Type)
            let toolbar = toolbarType.init()
            let item = try XCTUnwrap(toolbar.perform(NSSelectorFromString("toolbarItemForState:"), with: nil)?
                .takeUnretainedValue() as? NSToolbarItem)
            let searchView = try XCTUnwrap(item.view)
            let field = try XCTUnwrap(searchView.subviews.compactMap { $0 as? NSSearchField }.first)
            let window = try XCTUnwrap(spawn.view().window)
            let content = try XCTUnwrap(window.contentView)
            content.addSubview(searchView)
            defer { searchView.removeFromSuperview() }

            let output = spawn.controller.outputView
            spawn.appendStringNoTimestamp(NSAttributedString(string: "needle separator needle\n"))
            _ = output.commit()
            let text = output.string as NSString
            let first = text.range(of: "needle")
            let second = text.range(of: "needle", options: .backwards)
            XCTAssertNotEqual(first, second)
            output.setSelectedRange(NSRange(location: 0, length: 0))

            XCTAssertTrue(window.makeFirstResponder(field))
            let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
            editor.insertText("needle", replacementRange: editor.selectedRange())
            editor.doCommand(by: #selector(NSResponder.moveLeft(_:)))
            XCTAssertEqual(editor.selectedRange(), NSRange(location: 5, length: 0))
            XCTAssertEqual(output.selectedRange().length, 0)

            editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
            XCTAssertEqual(output.selectedRange(), first)
            XCTAssertTrue(field.currentEditor() === window.firstResponder)

            let nextEditor = try XCTUnwrap(field.currentEditor() as? NSTextView)
            nextEditor.doCommand(by: #selector(NSResponder.insertNewline(_:)))
            XCTAssertEqual(output.selectedRange(), second)
            XCTAssertTrue(field.currentEditor() === window.firstResponder)
        }
    }

    @MainActor
    func testSearchAndWorldStatusToolbarItemsKeepTheirNibWidths() throws {
        try withSeparateSearchWindows { spawn, _ in
            let window = try XCTUnwrap(spawn.view().window)
            let toolbar = try XCTUnwrap(window.toolbar)
            let search = NSToolbarItem.Identifier("spawnSearch")
            let status = NSToolbarItem.Identifier("worldStatus")
            for index in toolbar.items.indices.reversed() {
                toolbar.removeItem(at: index)
            }
            toolbar.insertItem(withItemIdentifier: search, at: 0)
            toolbar.insertItem(withItemIdentifier: status, at: 1)
            toolbar.displayMode = .iconOnly

            let searchView = try XCTUnwrap(toolbar.items.first { $0.itemIdentifier == search }?.view)
            let statusView = try XCTUnwrap(toolbar.items.first { $0.itemIdentifier == status }?.view)
            for width: CGFloat in [850, 550] {
                window.setContentSize(NSSize(width: width, height: 420))
                window.displayIfNeeded()
                XCTAssertTrue(searchView.window === window)
                XCTAssertTrue(statusView.window === window)
                XCTAssertEqual(searchView.frame.width, 139)
                XCTAssertEqual(statusView.frame.width, 140)
            }
        }
    }

    // #84: AppKit synchronizes toolbars that share an identifier, and a
    // world window's toolbar uses its window UID. A closed window's toolbar
    // must be released, or closing a window that reuses the UID applies its
    // toolbar teardown to the stale toolbar and asserts.
    @MainActor
    func testReopenedWindowReleasesEarlierToolbarAndCloses() throws {
        let windowUID = "Toolbar Reopen Tests \(UUID())"
        let paths = (0..<2).map { _ in "Toolbar Reopen Tests \(UUID())" }
        let keys = paths.map { "lemuria.viewWindow.\($0)" }
        for key in keys { UserDefaults.standard.set(windowUID, forKey: key) }
        defer {
            for (path, key) in zip(paths, keys) {
                UserDefaults.standard.removeObject(forKey: key)
                UserDefaults.standard.removeObject(forKey: "RBSplitView H \(path)")
            }
            UserDefaults.standard.removeObject(forKey: "NSToolbar Configuration \(windowUID)")
        }
        let search = NSToolbarItem.Identifier("spawnSearch")
        weak var earlierToolbar: NSToolbar?
        for path in paths {
            try autoreleasepool {
                try withSpawn(path: path) { spawn, _ in
                    let window = try XCTUnwrap(spawn.view().window as? RDNestedViewWindow)
                    XCTAssertEqual(window.windowUID(), windowUID)
                    let toolbar = try XCTUnwrap(window.toolbar)
                    if !toolbar.items.contains(where: { $0.itemIdentifier == search }) {
                        toolbar.insertItem(withItemIdentifier: search, at: toolbar.items.count)
                    }
                    if earlierToolbar == nil { earlierToolbar = toolbar }
                }
            }
            XCTAssertNil(RDSpawnViewManager().window(forUID: windowUID))
            // AppKit may release the closed window on the next run loop turn.
            let deadline = Date().addingTimeInterval(1)
            while earlierToolbar != nil && Date() < deadline {
                autoreleasepool {
                    RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                }
            }
            XCTAssertNil(earlierToolbar, "Closed window's toolbar is still alive")
        }
    }

    // #84: Closing must not depend on when AppKit releases an earlier
    // toolbar for the same UID, and must keep the saved configuration.
    @MainActor
    func testReopenedWindowClosesWhileEarlierToolbarIsAliveAndKeepsItsItems() throws {
        let windowUID = "Toolbar Reopen Tests \(UUID())"
        let paths = (0..<3).map { _ in "Toolbar Reopen Tests \(UUID())" }
        let keys = paths.map { "lemuria.viewWindow.\($0)" }
        for key in keys { UserDefaults.standard.set(windowUID, forKey: key) }
        defer {
            for (path, key) in zip(paths, keys) {
                UserDefaults.standard.removeObject(forKey: key)
                UserDefaults.standard.removeObject(forKey: "RBSplitView H \(path)")
            }
            UserDefaults.standard.removeObject(forKey: "NSToolbar Configuration \(windowUID)")
        }
        let status = NSToolbarItem.Identifier("worldStatus")
        var toolbars: [NSToolbar] = []
        for (index, path) in paths.enumerated() {
            try withSpawn(path: path) { spawn, _ in
                let window = try XCTUnwrap(spawn.view().window as? RDNestedViewWindow)
                XCTAssertEqual(window.windowUID(), windowUID)
                let toolbar = try XCTUnwrap(window.toolbar)
                if index == 0 {
                    toolbar.insertItem(withItemIdentifier: status, at: toolbar.items.count)
                }
                XCTAssertTrue(
                    toolbar.items.contains { $0.itemIdentifier == status },
                    "World Status missing from window \(index)"
                )
                XCTAssertNotNil(toolbar.items.first { $0.itemIdentifier == status }?.view)
                toolbars.append(toolbar)
            }
            XCTAssertNil(RDSpawnViewManager().window(forUID: windowUID))
        }
        XCTAssertEqual(Set(toolbars.map(ObjectIdentifier.init)).count, paths.count)
    }

    @MainActor
    func testClosedWindowReleasesSearchAndWorldStatusViews() throws {
        weak var searchView: NSView?
        weak var statusView: NSView?
        var windowUID: String!
        try autoreleasepool {
            try withSeparateSearchWindows { spawn, _ in
                let window = try XCTUnwrap(spawn.view().window as? RDNestedViewWindow)
                windowUID = try XCTUnwrap(window.windowUID())
                let toolbar = try XCTUnwrap(window.toolbar)
                let search = NSToolbarItem.Identifier("spawnSearch")
                let status = NSToolbarItem.Identifier("worldStatus")
                if !toolbar.items.contains(where: { $0.itemIdentifier == search }) {
                    toolbar.insertItem(withItemIdentifier: search, at: toolbar.items.count)
                }
                toolbar.insertItem(withItemIdentifier: status, at: toolbar.items.count)
                searchView = try XCTUnwrap(toolbar.items.first { $0.itemIdentifier == search }?.view)
                statusView = try XCTUnwrap(toolbar.items.first { $0.itemIdentifier == status }?.view)
            }
            let manager = RDSpawnViewManager()
            if let window = manager.window(forUID: windowUID) {
                manager.remove(window)
            }
        }
        XCTAssertNil(RDSpawnViewManager().window(forUID: windowUID))
        let controller = try XCTUnwrap(RDPreferenceMainController())
        let lookup = NSSelectorFromString("toolbarOptionForIdentifier:")
        for identifier in ["spawnSearch", "worldStatus"] {
            let option = try XCTUnwrap(controller.perform(lookup, with: identifier)?.takeUnretainedValue() as? NSObject)
            let items = try XCTUnwrap(option.value(forKey: "rdToolbarItemDict") as? [String: NSToolbarItem])
            XCTAssertNil(items[windowUID], "Closed window item still cached for \(identifier)")
        }
        // AppKit may finish removing toolbar item viewers on the next run loop turn.
        let deadline = Date().addingTimeInterval(1)
        while (searchView != nil || statusView != nil) && Date() < deadline {
            autoreleasepool {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
        }
        XCTAssertNil(searchView)
        XCTAssertNil(statusView)
    }

    @MainActor
    func testRenameSheetsKeepIndependentDraftsAndEndWithTheirWindow() throws {
        let panelClass: AnyClass = try XCTUnwrap(NSClassFromString("RenameWindowPanel"))
        let selector = NSSelectorFromString("presentForWindow:")
        let method = try XCTUnwrap(class_getClassMethod(panelClass, selector))
        typealias Present = @convention(c) (AnyClass, Selector, NSWindow) -> Void
        let present = unsafeBitCast(method_getImplementation(method), to: Present.self)
        let manager = RDSpawnViewManager()
        let windowByName = NSSelectorFromString("windowByName:")
        let names = (0..<2).map { _ in "Rename Tests \(UUID())" }
        let keys = names.map { "lemuria.windowName.\($0)" }
        defer { keys.forEach { UserDefaults.standard.removeObject(forKey: $0) } }
        let windows = try names.map { name in
            try XCTUnwrap(manager.perform(windowByName, with: name)?.takeUnretainedValue() as? RDNestedViewWindow)
        }
        defer {
            for (window, name) in zip(windows, names) where manager.window(forUID: name) === window {
                manager.remove(window)
            }
        }
        let first = windows[0]
        let second = windows[1]

        func edit(_ sheet: NSWindow, _ name: String) throws {
            let field = try XCTUnwrap(sheet.contentView?.subviews.compactMap { $0 as? NSTextField }
                .first(where: { $0.isEditable }))
            sheet.makeFirstResponder(nil)
            field.stringValue = name
        }

        func click(_ title: String, in sheet: NSWindow) throws {
            let button = try XCTUnwrap(sheet.contentView?.subviews.compactMap { $0 as? NSButton }
                .first(where: { $0.title == title }))
            button.performClick(nil)
        }

        present(panelClass, selector, first)
        let firstSheet = try XCTUnwrap(first.attachedSheet)
        try edit(firstSheet, "First draft")
        present(panelClass, selector, first)
        present(panelClass, selector, second)
        let secondSheet = try XCTUnwrap(second.attachedSheet)
        XCTAssertTrue(first.attachedSheet === firstSheet)
        XCTAssertTrue(firstSheet.sheetParent === first)
        XCTAssertTrue(secondSheet.sheetParent === second)
        XCTAssertFalse(firstSheet === secondSheet)
        XCTAssertFalse(firstSheet.isMovable)
        XCTAssertFalse(secondSheet.isMovable)

        try edit(secondSheet, "Discard this")
        try click("Cancel", in: secondSheet)
        try click("Rename", in: firstSheet)
        XCTAssertNil(first.attachedSheet)
        XCTAssertNil(second.attachedSheet)
        XCTAssertEqual(UserDefaults.standard.string(forKey: keys[0]), "First draft")
        XCTAssertNil(UserDefaults.standard.string(forKey: keys[1]))

        weak var closingController: NSObject?
        autoreleasepool {
            present(panelClass, selector, second)
            closingController = second.attachedSheet?.delegate as? NSObject
            XCTAssertNotNil(closingController)
            manager.remove(second)
        }
        for _ in 0..<40 where closingController != nil {
            autoreleasepool { RunLoop.main.run(until: Date().addingTimeInterval(0.025)) }
        }
        XCTAssertNil(second.attachedSheet)
        XCTAssertNil(closingController)
        XCTAssertNil(manager.window(forUID: names[1]))
        XCTAssertNil(UserDefaults.standard.string(forKey: keys[1]))
    }

    @MainActor
    func testToolbarSearchCreatesSeparateItemsForRequestingWindows() throws {
        try withSeparateSearchWindows { first, second in
            let manager = RDSpawnViewManager()
            manager.selectView(first)
            let firstToolbar = try XCTUnwrap(first.view().window?.toolbar)
            let secondToolbar = try XCTUnwrap(second.view().window?.toolbar)
            let identifier = NSToolbarItem.Identifier("spawnSearch")
            let firstItem = try XCTUnwrap(firstToolbar.delegate?.toolbar?(
                firstToolbar, itemForItemIdentifier: identifier, willBeInsertedIntoToolbar: true))
            let secondItem = try XCTUnwrap(secondToolbar.delegate?.toolbar?(
                secondToolbar, itemForItemIdentifier: identifier, willBeInsertedIntoToolbar: true))
            XCTAssertFalse(firstItem === secondItem)
            let firstView = try XCTUnwrap(firstItem.view)
            let secondView = try XCTUnwrap(secondItem.view)
            XCTAssertFalse(firstView === secondView)
        }
    }

    @MainActor
    func testToolbarSearchAndClearOnlyAffectTheirOwnWindow() throws {
        try withSeparateSearchWindows { first, second in
            let toolbarType = try XCTUnwrap(NSClassFromString("ToolbarSearch") as? NSObject.Type)
            let owners = [toolbarType.init(), toolbarType.init()]
            let fields = try zip(owners, [first, second]).map { owner, spawn in
                let item = try XCTUnwrap(owner.perform(NSSelectorFromString("toolbarItemForState:"), with: nil)?
                    .takeUnretainedValue() as? NSToolbarItem)
                let view = try XCTUnwrap(item.view)
                let field = try XCTUnwrap(view.subviews.compactMap { $0 as? NSSearchField }.first)
                let content = try XCTUnwrap(spawn.view().window?.contentView)
                content.addSubview(view)
                spawn.appendStringNoTimestamp(NSAttributedString(string: "needle separator needle\n"))
                spawn.controller.outputView.commit()
                spawn.controller.outputView.setSelectedRange(NSRange(location: 0, length: 0))
                field.stringValue = "needle"
                return field
            }
            defer { fields.forEach { $0.superview?.removeFromSuperview() } }

            let manager = RDSpawnViewManager()
            let firstOutput = first.controller.outputView
            let secondOutput = second.controller.outputView
            let firstMatch = (firstOutput.string as NSString).range(of: "needle")
            let secondMatch = (secondOutput.string as NSString).range(of: "needle", options: .backwards)
            let editor = NSTextView()
            let submit = #selector(NSResponder.insertNewline(_:))
            let firstDelegate = try XCTUnwrap(fields[0].delegate)
            let secondDelegate = try XCTUnwrap(fields[1].delegate)

            manager.selectView(second)
            XCTAssertTrue(manager.currentFocusedView() as AnyObject? === second)
            XCTAssertEqual(firstDelegate.control?(fields[0], textView: editor, doCommandBy: submit), true)
            XCTAssertEqual(firstOutput.selectedRange(), firstMatch)
            XCTAssertEqual(secondOutput.selectedRange().length, 0)

            manager.selectView(first)
            XCTAssertTrue(manager.currentFocusedView() as AnyObject? === first)
            XCTAssertEqual(secondDelegate.control?(fields[1], textView: editor, doCommandBy: submit), true)
            XCTAssertEqual(secondOutput.selectedRange(), (secondOutput.string as NSString).range(of: "needle"))

            manager.selectView(second)
            let cell = try XCTUnwrap(fields[0].cell as? NSSearchFieldCell)
            let cancel = try XCTUnwrap(cell.cancelButtonCell)
            let action = try XCTUnwrap(cancel.action)
            XCTAssertTrue(NSApp.sendAction(action, to: cancel.target, from: cancel))
            XCTAssertEqual(fields[0].stringValue, "")
            XCTAssertEqual(fields[1].stringValue, "needle")

            fields[0].stringValue = "needle"
            XCTAssertEqual(firstDelegate.control?(fields[0], textView: editor, doCommandBy: submit), true)
            XCTAssertEqual(firstOutput.selectedRange(), firstMatch)
            XCTAssertEqual(secondDelegate.control?(fields[1], textView: editor, doCommandBy: submit), true)
            XCTAssertEqual(secondOutput.selectedRange(), secondMatch)
        }
    }

    @MainActor
    func testEditorsRouteTypingAndScrolling() throws {
        try withSpawn { spawn, _ in
            let input = spawn.controller.inputView
            let output = spawn.controller.outputView
            spawn.stringIntoInput("")
            _ = output.perform(NSSelectorFromString("insertText:"), with: "draft")
            XCTAssertEqual(spawn.stringFromInput(), "draft")
            XCTAssertTrue(input.window?.firstResponder === input)

            spawn.appendStringNoTimestamp(NSAttributedString(string: String(repeating: "scrollback line\n", count: 300)))
            _ = output.commit()
            let clip = try XCTUnwrap(output.enclosingScrollView?.contentView)
            output.scrollToEndOfDocument(nil)
            XCTAssertGreaterThan(clip.bounds.minY, 0)
            input.doCommand(by: #selector(NSResponder.scrollToBeginningOfDocument(_:)))
            XCTAssertEqual(clip.bounds.minY, 0, accuracy: 1)
        }
    }

    @MainActor
    func testEditorsKeepDraftSelectionAndScrollbackAcrossUpdatesAndWindowMove() throws {
        try withSpawn { spawn, _ in
            let host = try XCTUnwrap(spawn.view())
            let input = spawn.controller.inputView
            let output = spawn.controller.outputView
            let previousSuperview = try XCTUnwrap(host.superview)
            let previousFrame = host.frame
            let secondWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
                                        styleMask: [.titled], backing: .buffered, defer: false)
            defer {
                secondWindow.contentView = nil
                previousSuperview.addSubview(host)
                host.frame = previousFrame
            }

            spawn.stringIntoInput("draft")
            input.setSelectedRange(NSRange(location: 1, length: 3))
            spawn.appendString(NSAttributedString(string: "received text"))
            _ = output.commit()
            output.setSelectedRange(NSRange(location: 0, length: 8))

            spawn.setStatusBarHidden(false)
            spawn.setStatusBarBottom(true)
            spawn.setStatusBarUserText(NSAttributedString(string: "Connected"))
            XCTAssertTrue(waitForLayout(of: host) { self.statusMessageField(in: host)?.stringValue == "Connected" })

            host.removeFromSuperview()
            secondWindow.contentView = host
            XCTAssertTrue(waitForLayout(of: host) { input.window === secondWindow && output.window === secondWindow })
            XCTAssertTrue(spawn.view() === host)
            XCTAssertTrue(spawn.controller.inputView === input)
            XCTAssertTrue(spawn.controller.outputView === output)
            XCTAssertEqual(spawn.stringFromInput(), "draft")
            XCTAssertEqual(spawn.stringFromInputSelection(), "raf")
            XCTAssertEqual(output.string, "received text")
            XCTAssertEqual(spawn.stringFromOutputSelection(), "received")
        }
    }

    @MainActor
    func testInputAndOutputRoundTrip() throws {
        try withSpawn { spawn, _ in
            let input = spawn.controller.inputView
            let output = spawn.controller.outputView
            spawn.stringIntoInput("say hello")
            input.setSelectedRange(NSRange(location: 4, length: 5))
            XCTAssertEqual(spawn.stringFromInputSelection(), "hello")
            spawn.stringInsertIntoInput("world")
            XCTAssertEqual(spawn.stringFromInput(), "say world")

            let omitted = NSAttributedString(string: "skip", attributes: [
                NSAttributedString.Key("RDScreenOmitLine"): true
            ])
            spawn.appendString(omitted)
            spawn.appendString(NSAttributedString(string: "first"))
            spawn.ensureNewline()
            spawn.ensureNewline()
            spawn.appendStringNoTimestamp(NSAttributedString(string: "second"))
            _ = output.commit()
            XCTAssertEqual(output.string, "first\nsecond")
            XCTAssertFalse(spawn.scrollbackData().isEmpty)
            output.setSelectedRange(NSRange(location: 6, length: 6))
            XCTAssertEqual(spawn.stringFromOutputSelection(), "second")
            spawn.clearScrollback()
            XCTAssertEqual(output.string, "")
        }
    }

    @MainActor
    func testCommittedInputAddsPrefixOnce() throws {
        try withSpawn { spawn, world in
            let input = spawn.controller.inputView
            spawn.setPrefix("radio")
            spawn.stringIntoInput("hello")
            let firstContext = inputCommitContext(input)
            input.insertNewline(nil)
            XCTAssertEqual(world.committedInput, "radio hello", firstContext)

            spawn.stringIntoInput("radio already prefixed")
            let secondContext = inputCommitContext(input)
            input.insertNewline(nil)
            XCTAssertEqual(world.committedInput, "radio already prefixed", secondContext)
        }
    }

    @MainActor
    func testEnterSubmissionDependsOnCurrentEventAndDelegate() throws {
        for (flags, removeDelegate, shouldSubmit) in [
            (NSEvent.ModifierFlags(), false, true),
            (.shift, false, false),
            ([], true, false),
        ] {
            try withSpawn { spawn, world in
                let input = spawn.controller.inputView
                let delegate = try XCTUnwrap(input.delegate)
                XCTAssertTrue(delegate === spawn)
                if removeDelegate {
                    input.delegate = nil
                }
                defer { input.delegate = delegate }

                let event = try XCTUnwrap(NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                    windowNumber: input.window?.windowNumber ?? 0,
                    context: nil, characters: "x", charactersIgnoringModifiers: "x",
                    isARepeat: false, keyCode: 7))
                let getter = try XCTUnwrap(class_getInstanceMethod(
                    type(of: NSApp!), #selector(getter: NSApplication.currentEvent)))
                let currentEvent: @convention(block) (NSApplication) -> NSEvent = { _ in event }
                let replacement = imp_implementationWithBlock(currentEvent)
                let original = method_setImplementation(getter, replacement)
                defer {
                    method_setImplementation(getter, original)
                    imp_removeBlock(replacement)
                }

                spawn.setPrefix("radio")
                spawn.stringIntoInput("hello")
                input.insertNewline(nil)
                XCTAssertEqual(world.committedInput, shouldSubmit ? "radio hello" : nil)
                if !shouldSubmit {
                    XCTAssertEqual(input.string.filter { $0 == "\n" }.count, 1)
                }
            }
        }
    }

    @MainActor
    private func inputCommitContext(_ input: NSTextView) -> String {
        let event = NSApp.currentEvent
        let type = event.map { String($0.type.rawValue) } ?? "none"
        let modifiers = event.map { String($0.modifierFlags.rawValue, radix: 16) } ?? "none"
        let delegate = input.delegate.map { String(describing: Swift.type(of: $0)) } ?? "none"
        return "Current event type \(type), modifier flags 0x\(modifiers), input delegate \(delegate)"
    }

    @MainActor
    func testTimestampAppliesOnlyAtLineStartAndPreservesAttributes() throws {
        let world = TestWorld()
        world.showTimestamps = true
        try withSpawn(world: world) { spawn, _ in
            let output = spawn.controller.outputView
            let marker = NSAttributedString.Key("RDOmitSpan")
            spawn.appendString(NSAttributedString(string: "first", attributes: [.foregroundColor: NSColor.red]))
            spawn.appendString(NSAttributedString(string: " continuation\n"))
            spawn.appendString(NSAttributedString(string: "second"))
            _ = output.commit()

            let storage = try XCTUnwrap(output.textStorage)
            let lines = storage.string.components(separatedBy: "\n")
            XCTAssertEqual(lines.count, 2)
            XCTAssertEqual(lines.first?.dropFirst(11), "first continuation")
            XCTAssertEqual(lines.last?.dropFirst(11), "second")
            XCTAssertEqual(storage.attribute(marker, at: 0, effectiveRange: nil) as? Bool, true)
            XCTAssertEqual(storage.attribute(.foregroundColor, at: 11, effectiveRange: nil) as? NSColor, .red)
        }
    }

    @MainActor
    func testSplitRestoresProportionsForSpawnPath() throws {
        let path = "Spawn Tests \(UUID())"
        defer { UserDefaults.standard.removeObject(forKey: "RBSplitView H \(path)") }
        var savedProportion: CGFloat = 0
        try withSpawn(path: path) { spawn, _ in
            spawn.setStatusBarHidden(false)
            let split = spawn.controller.splitView
            let inputPane = try XCTUnwrap(split.subviews.last as? RBSplitSubview)
            let initialHeight = inputPane.frame.height
            inputPane.setDimension(110)
            savedProportion = inputPane.frame.height / (split.bounds.height - split.dividerThickness())
            XCTAssertNotEqual(initialHeight, inputPane.frame.height)
            XCTAssertTrue(split.saveState(false))
        }

        try withSpawn(path: path) { spawn, _ in
            spawn.setStatusBarHidden(false)
            let split = spawn.controller.splitView
            let inputPane = try XCTUnwrap(split.subviews.last)
            let restoredProportion = inputPane.frame.height / (split.bounds.height - split.dividerThickness())
            XCTAssertEqual(restoredProportion, savedProportion, accuracy: 0.01)
        }
    }

    @MainActor
    func testWorldOutputCreatesCaptureSpawnUnderPlaceholderPath() throws {
        let preferences = RDAtlantisWorldPreferences()
        let pattern = try XCTUnwrap(RDStringPattern(string: "capture", type: Int32(RDPatternContains)))
        let record = try XCTUnwrap(RDSpawnConfigRecord(
            path: "Captured", forPatterns: [pattern], withExceptions: nil, weight: 1, defaultsActive: true,
            activePatterns: nil, maxLines: 0, prefix: nil, statusBar: true))
        preferences.setPreference(["Captured": record], forKey: "atlantis.spawns", withCharacter: nil)
        let basePath = "Spawn Capture Tests \(UUID())"
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: basePath))
        defer {
            world.closeAndRemove()
            for path in [basePath, "\(basePath):Captured"] {
                UserDefaults.standard.removeObject(forKey: "RBSplitView H \(path)")
            }
        }

        // Lemuria adds a placeholder for the parent path when the capture spawn's
        // collection does not hold the world view. Tab collections used to truncate
        // NSNotFound for that placeholder and throw while handling world output.
        world.handleOutput(NSAttributedString(string: "please capture this\n"))
        world.handleOutput(NSAttributedString(string: "ordinary line\n"))

        let captured = try XCTUnwrap(world.spawnEnumerator().allObjects
            .compactMap { $0 as? RDAtlantisSpawn }
            .first { $0.internalPath() == "Captured" })
        captured.controller.outputView.commit()
        world.mainSpawn().controller.outputView.commit()
        XCTAssertEqual(captured.viewPath(), "\(basePath):Captured")
        XCTAssertTrue(captured.controller.outputView.string.contains("please capture this"))
        XCTAssertFalse(captured.controller.outputView.string.contains("ordinary line"))
        XCTAssertTrue(world.mainSpawn().controller.outputView.string.contains("ordinary line"))
    }

    /// Matches every line from the world.
    private final class EveryLineCondition: BaseCondition {
        override func isTrue(for state: AtlantisState!) -> Bool {
            state.extraData(forKey: "event.cause") as? String == "line"
        }
    }

    /// Routes the line as scripts do, with ScriptBridge's setLineSpawn attributes.
    private final class ScriptCopyAction: BaseAction {
        override func execute(for state: AtlantisState!) -> Bool {
            let line = state.stringData()!
            let range = NSRange(location: 0, length: line.length)
            line.addAttribute(NSAttributedString.Key("RDExtraSpawns"), value: [""], range: range)
            line.addAttribute(NSAttributedString.Key("RDExtraSpawnMove"), value: false, range: range)
            return false
        }
    }

    /// Counts how often a line appears in the main and "Captured" spawns after
    /// an event runs `actions` on it. Lines with "capture" go to "Captured".
    @MainActor
    private func countLine(_ text: String, after actions: [BaseAction]) throws -> (main: Int, captured: Int) {
        let preferences = RDAtlantisWorldPreferences()
        let pattern = try XCTUnwrap(RDStringPattern(string: "capture", type: Int32(RDPatternContains)))
        let record = try XCTUnwrap(RDSpawnConfigRecord(
            path: "Captured", forPatterns: [pattern], withExceptions: nil, weight: 1, defaultsActive: true,
            activePatterns: nil, maxLines: 0, prefix: nil, statusBar: true))
        preferences.setPreference(["Captured": record], forKey: "atlantis.spawns", withCharacter: nil)
        let event = WorldEvent()
        event.eventSetEnabled(true)
        event.eventAddCondition(EveryLineCondition())
        for action in actions { event.eventAddAction(action) }
        let events = EventCollection()
        events.addEvent(event)
        preferences.setPreference(events, forKey: "atlantis.events", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        let world = try XCTUnwrap(RDAtlantisWorldInstance(world: preferences, forCharacter: nil,
                                                          withBasePath: "Spawn Copy Tests \(UUID())"))
        defer { world.closeAndRemove() }
        let captured = try XCTUnwrap(world.spawn(forPath: "Captured", withPreferences: record))

        world.handleOutput(NSAttributedString(string: "\(text)\n"))

        func count(_ spawn: RDAtlantisSpawn) -> Int {
            spawn.controller.outputView.commit()
            return spawn.controller.outputView.string.components(separatedBy: text).count - 1
        }
        return (count(world.mainSpawn()), count(captured))
    }

    @MainActor
    private func spawnAction(_ path: String, copy: Bool) throws -> BaseAction {
        let action = try XCTUnwrap(NSClassFromString("Action_TextSpawn") as? BaseAction.Type).init()
        action.setValue(path, forKey: "rdSpawnPath")
        action.setValue(copy, forKey: "rdCopyText")
        return action
    }

    @MainActor
    func testCopyToTheLinesOwnSpawnShowsItOnce() throws {
        // #97: the line is already in the main spawn.
        var counts = try countLine("ordinary line", after: [spawnAction("", copy: true)])
        XCTAssertEqual(counts.main, 1)
        XCTAssertEqual(counts.captured, 0)

        // A pattern routes this line to Captured.
        counts = try countLine("please capture this", after: [spawnAction("Captured", copy: true)])
        XCTAssertEqual(counts.main, 0)
        XCTAssertEqual(counts.captured, 1)
    }

    @MainActor
    func testCopyAndMoveStillReachOtherSpawns() throws {
        // Events run before spawn patterns, so this line isn't in the main spawn.
        var counts = try countLine("please capture this", after: [spawnAction("", copy: true)])
        XCTAssertEqual(counts.main, 1)
        XCTAssertEqual(counts.captured, 1)

        counts = try countLine("ordinary line", after: [spawnAction("Captured", copy: true)])
        XCTAssertEqual(counts.main, 1)
        XCTAssertEqual(counts.captured, 1)

        counts = try countLine("ordinary line", after: [spawnAction("", copy: false)])
        XCTAssertEqual(counts.main, 1, "a move to its own spawn keeps the line")

        counts = try countLine("ordinary line", after: [spawnAction("Captured", copy: false)])
        XCTAssertEqual(counts.main, 0)
        XCTAssertEqual(counts.captured, 1)
    }

    @MainActor
    func testScriptCopyToTheLinesOwnSpawnStillRepeatsIt() throws {
        var counts = try countLine("ordinary line", after: [ScriptCopyAction()])
        XCTAssertEqual(counts.main, 2)
        counts = try countLine("ordinary line", after: [ScriptCopyAction(), spawnAction("", copy: true)])
        XCTAssertEqual(counts.main, 2, "only the action's copy is skipped")
    }

    @MainActor
    private func statusMessageField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.accessibilityIdentifier() == "spawn-status-message" {
            return field
        }
        for subview in view.subviews {
            if let field = statusMessageField(in: subview) { return field }
        }
        return nil
    }

    @MainActor
    private func waitForLayout(of host: NSView, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(1)
        repeat {
            host.layoutSubtreeIfNeeded()
            if condition() { return true }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        } while Date() < deadline
        return false
    }

    // MARK: Scrollback limit

    private func lines(_ range: Range<Int>, _ text: (Int) -> String) -> String {
        range.map { text($0) + "\n" }.joined()
    }

    @MainActor
    func testScrollbackLimitTrimsOldestWholeLines() throws {
        try withSpawn { spawn, _ in
            let output = spawn.controller.outputView
            output.setMaxLines(10)
            spawn.appendStringNoTimestamp(NSAttributedString(string: lines(0..<20) { "line \($0)" }))
            _ = output.commit()

            // Reaching the limit removes the excess plus a quarter of the limit, rounded down.
            XCTAssertEqual(output.string, lines(12..<20) { "line \($0)" })
        }
    }

    @MainActor
    func testScrollbackLimitTrimsWholeLinesContainingNonASCIIText() throws {
        try withSpawn { spawn, _ in
            let output = spawn.controller.outputView
            output.setMaxLines(10)
            spawn.appendStringNoTimestamp(NSAttributedString(string: lines(0..<20) { "café 日本 🙂 \($0)" }))
            _ = output.commit()

            XCTAssertEqual(output.string, lines(12..<20) { "café 日本 🙂 \($0)" })
        }
    }

    @MainActor
    func testClearingScrollbackResetsTheLineCount() throws {
        try withSpawn { spawn, _ in
            let output = spawn.controller.outputView
            output.setMaxLines(10)
            spawn.appendStringNoTimestamp(NSAttributedString(string: lines(0..<9) { "old \($0)" }))
            _ = output.commit()
            spawn.clearScrollback()

            spawn.appendStringNoTimestamp(NSAttributedString(string: lines(0..<5) { "new \($0)" }))
            _ = output.commit()
            XCTAssertEqual(output.string, lines(0..<5) { "new \($0)" })
        }
    }

    @MainActor
    func testRepeatingASearchAfterClearingScrollbackStartsOver() throws {
        try withSpawn { spawn, _ in
            let output = spawn.controller.outputView
            let field = NSTextField(string: "needle")
            spawn.appendStringNoTimestamp(NSAttributedString(string: lines(0..<40) { "filler \($0)" } + "needle\n"))
            output.searchForString(field)
            XCTAssertEqual(output.selectedRange().length, 6)

            spawn.clearScrollback()
            spawn.appendStringNoTimestamp(NSAttributedString(string: "needle again\n"))
            output.searchForString(field)
            XCTAssertEqual(output.selectedRange(), NSRange(location: 0, length: 6))
        }
    }

    @MainActor
    func testTrimmingKeepsAScrolledBackReadingPosition() throws {
        try withSpawn { spawn, _ in
            let output = spawn.controller.outputView
            let scroll = try XCTUnwrap(output.enclosingScrollView as? RDScrollView)
            output.setMaxLines(20_000)
            spawn.appendStringNoTimestamp(NSAttributedString(string: lines(0..<18_000) { "line \($0)" }))
            _ = output.commit()

            let target = (output.string as NSString).range(of: "line 12000\n")
            output.scrollRangeToVisible(target)
            scroll.reflectScrolledClipView(scroll.contentView)
            scroll.recalculateAutoScroll()  // As a scroll wheel or scroller drag does.
            XCTAssertFalse(scroll.autoScroll())
            let before = middleLine(of: output)
            XCTAssertTrue(before.hasPrefix("line "))

            // Reaching the limit trims a quarter of it from the top.
            spawn.appendStringNoTimestamp(NSAttributedString(string: lines(18_000..<20_000) { "line \($0)" }))
            _ = output.commit()
            XCTAssertTrue(output.string.hasPrefix("line 5000\n"))
            XCTAssertEqual(middleLine(of: output), before)
        }
    }

    @MainActor
    // The clip view rounds scroll positions to pixels, so check the middle
    // of the view rather than its top edge.
    private func middleLine(of output: NSTextView) -> String {
        let manager = output.layoutManager!
        let container = output.textContainer!
        let visible = output.visibleRect
        let point = NSPoint(x: visible.minX - output.textContainerOrigin.x,
                            y: visible.midY - output.textContainerOrigin.y)
        let glyph = manager.glyphIndex(for: point, in: container)
        let index = manager.characterIndexForGlyph(at: glyph)
        let text = output.string as NSString
        return text.substring(with: text.lineRange(for: NSRange(location: index, length: 0)))
    }

    @MainActor
    private func withSeparateSearchWindows(
        _ body: (RDAtlantisSpawn, RDAtlantisSpawn) throws -> Void
    ) throws {
        let paths = (0..<2).map { _ in "Toolbar Search Tests \(UUID())" }
        let keys = paths.map { "lemuria.viewWindow.\($0)" }
        for (path, key) in zip(paths, keys) { UserDefaults.standard.set(path, forKey: key) }
        defer {
            for (path, key) in zip(paths, keys) {
                UserDefaults.standard.removeObject(forKey: key)
                UserDefaults.standard.removeObject(forKey: "RBSplitView H \(path)")
            }
        }
        try withSpawn(path: paths[0]) { first, _ in
            try withSpawn(path: paths[1]) { second, _ in
                let firstWindow = try XCTUnwrap(first.view().window as? RDNestedViewWindow)
                let secondWindow = try XCTUnwrap(second.view().window as? RDNestedViewWindow)
                XCTAssertFalse(firstWindow === secondWindow)
                try body(first, second)
            }
        }
    }

    @MainActor
    private func withSpawn(
        path specifiedPath: String? = nil,
        world: TestWorld = TestWorld(),
        _ body: (RDAtlantisSpawn, TestWorld) throws -> Void
    ) throws {
        let path = specifiedPath ?? "Spawn Tests \(UUID())"
        let spawn = RDAtlantisSpawn(path: path, forInstance: world, withPrefs: nil)
        RDSpawnViewManager().selectView(spawn)
        spawn.view().layoutSubtreeIfNeeded()
        defer {
            RDSpawnViewManager().removeView(spawn)
            if specifiedPath == nil { UserDefaults.standard.removeObject(forKey: "RBSplitView H \(path)") }
        }
        XCTAssertEqual(spawn.viewPath(), path)
        XCTAssertEqual(spawn.viewName(), path)
        XCTAssertEqual(spawn.viewUID(), "Atlantis.spawn:\(path)")
        try body(spawn, world)
    }
}

private final class TestWorld: RDAtlantisWorldInstance {
    private(set) var committedInput: String?
    var showTimestamps = false

    override func preference(forKey key: String!) -> Any! {
        key == "atlantis.formatting.timestamps" ? NSNumber(value: showTimestamps) : nil
    }

    override func handleLocalInput(_ input: NSAttributedString!, on spawn: RDAtlantisSpawn!) {
        committedInput = input?.string
    }

    override func stringEncoding() -> UInt { UInt.max }

    override func closeAndRemove() {}
}
