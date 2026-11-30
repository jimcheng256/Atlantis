import Foundation
import Testing
@testable import LayoutModel

/// Tests of assignment and moves through the store, against a temporary
/// defaults suite.
@MainActor
final class StoreAssignmentTests {
    private let temporary = TemporaryDefaults()
    private let windowIDs = WindowIDSequence()
    private lazy var defaults = LayoutDefaults(temporary.userDefaults)
    private lazy var store = makeStore()

    private func makeStore() -> LayoutStore {
        LayoutStore(defaults: defaults, makeWindowID: { [windowIDs] in windowIDs.make() })
    }

    private func remembered(_ pathString: String) -> WindowID? {
        temporary.userDefaults.string(forKey: "lemuria.viewWindow.\(pathString)").map(WindowID.init(rawValue:))
    }

    // MARK: Opening views

    @Test("A4, A5: the first view creates lemuria_main through the fallback")
    func firstView() {
        let events = store.addView(view("Avalon"))

        #expect(events.structural == [
            .viewPlaced("view:Avalon", .main, .fallback),
            .windowCreated(.main),
            .nodeInserted(.main, "view:Avalon", path("Avalon"), .view),
        ])
    }

    @Test("A4: children follow their open parent's window")
    func childFollowsParent() {
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Brigadoon"), to: "two")
        store.addView(view("Brigadoon:chat"), to: "two")

        let events = store.addView(view("Avalon:chat"))

        #expect(events.first == .viewPlaced("view:Avalon:chat", "one", .openAncestor(path("Avalon"))))
        #expect(store.outline("one") == ["Avalon", "Avalon:chat"])
    }

    @Test("A4: a placeholder ancestor does not attract its siblings")
    func placeholderDoesNotAttract() {
        store.addView(view("Brigadoon"), to: "big")
        store.addView(view("Brigadoon:chat"), to: "big")
        store.addView(view("Avalon:chat"), to: "small")

        store.addView(view("Avalon:ooc"))

        // Both windows hold two nodes, so this would be "small" if the
        // placeholder attracted its sibling. The earlier window wins instead.
        #expect(store.windowID(containing: "view:Avalon:ooc") == "big")
        // Placeholders weigh 1 by default (H2), so *Avalon sorts first.
        #expect(store.outline("big") == ["*Avalon", "Avalon:ooc", "Brigadoon", "Brigadoon:chat"])
    }

    @Test("A4: empty windows do not count as open")
    func emptyWindowsIgnored() {
        store.addView(view("Avalon"), to: "first")
        store.addView(view("Brigadoon"), to: "second")
        store.removeView("view:Avalon")

        #expect(store.assignment(for: view("Camelot")) == WindowAssignment(windowID: "second", reason: .mostViews))
    }

    @Test("A1, A5, A7: a remembered window that is not open is created with that ID")
    func rememberedWindowIsCreated() {
        defaults.setRememberedWindow("lemuria_window:saved", for: path("Avalon"))

        let events = store.addView(view("Avalon"))

        #expect(events.structural == [
            .viewPlaced("view:Avalon", "lemuria_window:saved", .rememberedMapping),
            .windowCreated("lemuria_window:saved"),
            .nodeInserted("lemuria_window:saved", "view:Avalon", path("Avalon"), .view),
        ])
    }

    @Test("A2: contained puts every view in lemuria_main")
    func containedPolicy() {
        defaults.grouping = .contained
        store.addView(view("Avalon"), to: "one")

        store.addView(view("Avalon:chat"))

        #expect(store.windowID(containing: "view:Avalon:chat") == .main)
        #expect(store.outline(.main) == ["*Avalon", "Avalon:chat"])
    }

    @Test("A3: scattered gives each view its own window, created with its view list collapsed")
    func scatteredPolicy() {
        defaults.grouping = .scattered

        store.addView(view("Avalon"))
        store.addView(view("Avalon:chat"))

        #expect(store.windowIDs == ["window:view:Avalon", "window:view:Avalon:chat"])
        #expect(store.window("window:view:Avalon")?.isViewListCollapsed == true)
        #expect(store.window("window:view:Avalon:chat")?.isViewListCollapsed == true)
    }

    @Test("A3, D1: a scattered window's saved view-list state wins when the window opens again")
    func scatteredWindowKeepsSavedState() {
        defaults.grouping = .scattered
        store.addView(view("Avalon"))
        store.setViewListCollapsed(false, in: "window:view:Avalon")
        store.removeView("view:Avalon")

        store.addView(view("Avalon"))

        #expect(store.window("window:view:Avalon")?.isViewListCollapsed == false)
    }

    @Test("A3: only a window created for a scattered view starts collapsed")
    func otherWindowsStartExpanded() {
        store.addView(view("Avalon"))
        #expect(store.window(.main)?.isViewListCollapsed == false)
    }

    @Test("A1: the remembered mapping is read from the current preferences on each open")
    func policyChangesApplyToNextOpen() {
        store.addView(view("Avalon"), to: "one")
        defaults.grouping = .contained
        store.addView(view("Brigadoon"))
        defaults.grouping = .automatic
        store.addView(view("Avalon:chat"))

        #expect(store.windowID(containing: "view:Brigadoon") == .main)
        #expect(store.windowID(containing: "view:Avalon:chat") == "one")
    }

    @Test("Assignment queries do not create windows or write defaults", arguments: GroupingPolicy.allCases)
    func assignmentHasNoSideEffects(policy: GroupingPolicy) {
        defaults.grouping = policy
        defaults.setRememberedWindow("lemuria_window:saved", for: path("Brigadoon"))
        store.addView(view("Avalon"), to: "one")
        let before = temporary.userDefaults.dictionaryRepresentation().filter { $0.key.hasPrefix("lemuria.") }.count

        _ = store.assignment(for: view("Avalon:chat"))
        _ = store.assignment(for: view("Brigadoon"))
        _ = store.assignmentSnapshot(excludingSubtreeOf: "view:Avalon")

        #expect(store.windowIDs == ["one"])
        #expect(temporary.userDefaults.dictionaryRepresentation().filter { $0.key.hasPrefix("lemuria.") }.count == before)
    }

    @Test("A1, A7: a new store with the same defaults reopens views in their remembered windows")
    func relaunch() {
        store.addView(view("Avalon"))
        store.moveSubtree("view:Avalon", to: .newWindow)

        let relaunched = makeStore()
        relaunched.addView(view("Avalon"))

        #expect(relaunched.windowIDs == ["lemuria_window:test-1"])
    }

    // MARK: Moves

    @Test("A7: moving to a new window creates a lemuria_window ID and keeps the views open")
    func moveToNewWindow() {
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Brigadoon"), to: .main)

        let events = store.moveSubtree("view:Avalon", to: .newWindow)

        #expect(events.structural.prefix(3) == [
            .subtreeMoved("view:Avalon", from: .main, to: "lemuria_window:test-1"),
            .nodeRemoved(.main, "view:Avalon", path("Avalon")),
            .windowCreated("lemuria_window:test-1"),
        ])
        #expect(!events.contains { if case .viewClosed = $0 { return true } else { return false } })
        #expect(store.outline(.main) == ["Brigadoon"])
        #expect(store.outline("lemuria_window:test-1") == ["Avalon", "Avalon:chat"])
        #expect(store.windowID(containing: "view:Avalon:chat") == "lemuria_window:test-1")
        #expect(store.viewCount == 3)
    }

    @Test("A6: a moved root is remembered when the policy would put it elsewhere, and its children follow it")
    func moveRemembersRoot() {
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Brigadoon"), to: .main)
        defaults.setRememberedWindow("stale", for: path("Avalon:chat"))

        let events = store.moveSubtree("view:Avalon", to: .newWindow)

        #expect(remembered("Avalon") == "lemuria_window:test-1")
        #expect(remembered("Avalon:chat") == nil)
        #expect(events.mappingChanges == [
            .rememberedWindowChanged(path("Avalon"), "lemuria_window:test-1"),
            .rememberedWindowChanged(path("Avalon:chat"), nil),
        ])
    }

    @Test("A6: a moved view's mapping is cleared when the policy would choose the target anyway")
    func moveClearsMatchingMapping() {
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Avalon:chat"), to: "two")
        defaults.setRememberedWindow("two", for: path("Avalon:chat"))

        let events = store.moveSubtree("view:Avalon:chat", to: .window("one"))

        #expect(remembered("Avalon:chat") == nil)
        #expect(events.mappingChanges == [.rememberedWindowChanged(path("Avalon:chat"), nil)])
        #expect(store.outline("one") == ["Avalon", "Avalon:chat"])
    }

    @Test("A6: a moved child is remembered when its parent stays behind")
    func moveRemembersChild() {
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Avalon:chat"), to: .main)

        store.moveSubtree("view:Avalon:chat", to: .newWindow)

        #expect(remembered("Avalon:chat") == "lemuria_window:test-1")
        #expect(store.outline("lemuria_window:test-1") == ["*Avalon", "Avalon:chat"])
    }

    @Test("A6: under contained, moving to lemuria_main clears the mapping and moving away stores it")
    func moveUnderContained() {
        defaults.grouping = .contained
        store.addView(view("Avalon"), to: .main)

        store.moveSubtree("view:Avalon", to: .window("other"))
        #expect(remembered("Avalon") == "other")

        store.moveSubtree("view:Avalon", to: .window(.main))
        #expect(remembered("Avalon") == nil)
    }

    @Test("A6: under scattered, a moved view is remembered and no window is created for the calculation")
    func moveUnderScattered() {
        defaults.grouping = .scattered
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Brigadoon"), to: "two")

        store.moveSubtree("view:Avalon", to: .window("two"))

        #expect(remembered("Avalon") == "two")
        // Window one closes because the move emptied it (W5). No
        // window:view:Avalon window was created.
        #expect(store.windowIDs == ["two"])
    }

    @Test("A6: the most-views fallback ignores the moved view's own subtree")
    func moveIgnoresOwnSubtreeInCounts() {
        store.addView(view("Brigadoon"), to: "one")
        store.addView(view("Brigadoon:chat"), to: "one")
        store.addView(view("Avalon"), to: "two")
        store.addView(view("Avalon:a"), to: "two")
        store.addView(view("Avalon:b"), to: "two")

        // After the move, window three holds Avalon's three nodes and window
        // one holds two. Without Avalon's subtree, one is the most populated,
        // so the move to three must be remembered.
        store.moveSubtree("view:Avalon", to: .window("three"))

        #expect(remembered("Avalon") == "three")
    }

    @Test("G1, H3: moving a placeholder moves its views and merges with the target's placeholder")
    func movePlaceholder() throws {
        store.addView(view("Avalon:chat"), to: "one")
        store.addView(view("Avalon:ooc"), to: "two")
        let placeholder = try #require(store.window("one")?.node(at: path("Avalon")))

        store.moveSubtree(placeholder.id, to: .window("two"))

        #expect(store.outline("one").isEmpty)
        #expect(store.outline("two") == ["*Avalon", "Avalon:chat", "Avalon:ooc"])
        #expect(store.windowID(containing: "view:Avalon:chat") == "two")
    }

    @Test("H3: moving a parent replaces its placeholder in the target")
    func moveParentReplacesPlaceholder() {
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Avalon:chat"), to: "two")

        let events = store.moveSubtree("view:Avalon", to: .window("two"))

        #expect(events.contains { if case .placeholderReplaced("two", _, "view:Avalon", _) = $0 { return true } else { return false } })
        #expect(store.outline("two") == ["Avalon", "Avalon:chat"])
    }

    @Test("Moving the source placeholder's only child collapses the placeholder")
    func moveCollapsesSourcePlaceholder() {
        store.addView(view("Avalon:chat"), to: "one")

        let events = store.moveSubtree("view:Avalon:chat", to: .window("two")).normalized

        #expect(events.contains(.nodeRemoved("one", "placeholder", path("Avalon"))))
        #expect(store.outline("one").isEmpty)
    }

    @Test("G5: moving to the source window changes nothing")
    func moveToSameWindow() {
        store.addView(view("Avalon"), to: "one")
        let before = store.window("one")

        #expect(store.moveSubtree("view:Avalon", to: .window("one")).isEmpty)
        #expect(store.window("one") == before)
        #expect(remembered("Avalon") == nil)
    }

    @Test("Moving an unknown view is rejected")
    func moveUnknown() {
        #expect(store.moveSubtree("missing", to: .newWindow) == [.rejected(.unknownView("missing"))])
        #expect(store.windowIDs.isEmpty)
    }
}
