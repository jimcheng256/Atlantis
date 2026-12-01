import Testing
@testable import LayoutModel

@MainActor
struct CloseTests {
    struct ViewCloseCase: CustomTestStringConvertible, Sendable {
        let live: Bool
        let skipConfirmation: Bool
        let asks: Bool
        var testDescription: String { "live \(live), lemuria.askViewClose \(skipConfirmation)" }
    }

    @Test("V1: a close request asks only for a live view when confirmation is not skipped", arguments: [
        ViewCloseCase(live: false, skipConfirmation: false, asks: false),
        ViewCloseCase(live: false, skipConfirmation: true, asks: false),
        ViewCloseCase(live: true, skipConfirmation: false, asks: true),
        ViewCloseCase(live: true, skipConfirmation: true, asks: false),
    ])
    func viewCloseConfirmation(_ testCase: ViewCloseCase) {
        let defaults = LayoutDefaults()
        defaults.skipsViewCloseConfirmation = testCase.skipConfirmation
        let store = LayoutStore(defaults: defaults, appName: "Atlantis")
        store.addView(view("Avalon", live: testCase.live), to: .main)
        store.addView(view("Brigadoon"), to: .main)

        let events = store.requestCloseView("view:Avalon")

        if testCase.asks {
            #expect(events == [.confirmationNeeded(.closeView("view:Avalon"))])
            #expect(store.record(for: "view:Avalon") != nil)
        } else {
            #expect(events.structural.first == .viewClosed("view:Avalon", path("Avalon")))
            #expect(store.record(for: "view:Avalon") == nil)
        }
    }

    @Test("V1: a view is live when a descendant is live, and a placeholder is live through its children")
    func liveThroughDescendants() throws {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Avalon:chat", live: true), to: .main)
        store.addView(view("Brigadoon:chat", live: true), to: .main)
        let placeholder = try #require(store.window(.main)?.node(at: path("Brigadoon")))

        #expect(store.requestCloseView("view:Avalon") == [.confirmationNeeded(.closeView("view:Avalon"))])
        #expect(store.requestCloseView(placeholder.id) == [.confirmationNeeded(.closeView(placeholder.id))])
    }

    @Test("V1: confirming closes the view")
    func confirmViewClose() {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(view("Avalon", live: true), to: .main)
        store.addView(view("Brigadoon"), to: .main)
        store.requestCloseView("view:Avalon")

        store.removeView("view:Avalon")

        #expect(store.outline() == ["Brigadoon"])
    }

    @Test("W6: closing a window with a live top-level view asks first")
    func windowCloseWithLiveView() {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(view("Avalon", live: true), to: .main)
        store.addView(view("Brigadoon"), to: .main)

        #expect(store.requestCloseWindow(.main) == [.confirmationNeeded(.closeWindow(.main))])
        #expect(store.window(.main) != nil)
    }

    @Test("W6: a live view below a placeholder makes the window ask")
    func windowCloseWithLiveNestedView() {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(view("Avalon:chat", live: true), to: .main)

        #expect(store.requestCloseWindow(.main) == [.confirmationNeeded(.closeWindow(.main))])
    }

    @Test("W6: a window without live views closes at once, closing every view")
    func windowCloseWithoutLiveViews() {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Brigadoon"), to: .main)

        let events = store.requestCloseWindow(.main)

        #expect(events.structural.filter { if case .viewClosed = $0 { true } else { false } }.count == 3)
        #expect(events.last == .windowClosed(.main))
        #expect(events.filter { $0 == .windowClosed(.main) }.count == 1)
        #expect(store.window(.main) == nil)
        #expect(store.windowIDs.isEmpty)
        #expect(store.viewCount == 0)
    }

    @Test("W6: confirming closes the window and every view in it")
    func confirmWindowClose() {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(view("Avalon", live: true), to: .main)

        let events = store.closeWindow(.main)

        #expect(events.structural == [
            .viewClosed("view:Avalon", path("Avalon")),
            .nodeRemoved(.main, "view:Avalon", path("Avalon")),
            .windowClosed(.main),
        ])
    }

    @Test("W5: a window closes when its last view closes")
    func lastViewClosesWindow() {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Brigadoon"), to: "two")
        store.setKeyWindow("one")

        let events = store.removeView("view:Avalon")

        #expect(events.contains(.windowClosed("one")))
        #expect(store.windowIDs == ["two"])
        #expect(store.keyWindowID == nil)
    }

    @Test("W5, G6: a move that empties the source window closes it")
    func moveClosesSource() {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Brigadoon"), to: "two")

        let events = store.moveSubtree("view:Avalon", to: .window("two"))

        #expect(events.contains(.windowClosed("one")))
        #expect(store.windowIDs == ["two"])
    }

    @Test("G3: a move selects the moved view in the target")
    func moveSelectsInTarget() {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Brigadoon"), to: "two")

        let events = store.moveSubtree("view:Avalon", to: .window("two"))

        #expect(events.contains(.selectionChanged("two", "view:Avalon")))
        #expect(store.window("two")?.selectedViewID == "view:Avalon")
    }

    @Test("G3: a move asks for the target window to become key unless it already is")
    func moveRequestsKeyTarget() {
        let store = LayoutStore(appName: "Atlantis")
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Camelot"), to: "one")
        store.addView(view("Brigadoon"), to: "two")

        #expect(store.moveSubtree("view:Avalon", to: .window("two")).contains(.keyWindowRequested("two")))

        store.setKeyWindow("two")
        let events = store.moveSubtree("view:Camelot", to: .window("two"))
        #expect(!events.contains { if case .keyWindowRequested = $0 { true } else { false } })
        #expect(events.contains(.viewFocused("view:Camelot")))
    }

    @Test("G3, G4: a move to a new window asks for it to become key")
    func moveToNewWindowRequestsKey() throws {
        let store = LayoutStore(appName: "Atlantis") { _ in 0 } makeWindowID: { "lemuria_window:new" }
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Brigadoon"), to: "one")
        store.setKeyWindow("one")

        let events = store.moveSubtree("view:Avalon", to: .newWindow)

        let created = try #require(events.firstIndex(of: .windowCreated("lemuria_window:new")))
        let requested = try #require(events.firstIndex(of: .keyWindowRequested("lemuria_window:new")))
        #expect(created < requested)
    }

    @Test("Closing an unknown window or view is rejected")
    func unknownTargets() {
        let store = LayoutStore(appName: "Atlantis")
        #expect(store.requestCloseWindow("missing") == [.rejected(.unknownWindow("missing"))])
        #expect(store.closeWindow("missing") == [.rejected(.unknownWindow("missing"))])
        #expect(store.requestCloseView("missing") == [.rejected(.unknownView("missing"))])
    }
}
