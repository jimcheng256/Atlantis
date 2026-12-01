import Testing
@testable import LayoutModel

@MainActor
struct TitleTests {
    let store = LayoutStore(appName: "Atlantis")

    @Test("W1: a top-level selection shows the view's name")
    func topLevelTitle() {
        let events = store.addView(view("Avalon"), to: .main)
        #expect(events.contains(.titleChanged(.main, "Atlantis - Avalon")))
        #expect(store.title(for: .main) == "Atlantis - Avalon")
    }

    @Test("W1: a nested selection shows the world and the view")
    func nestedTitle() {
        store.addView(view("Avalon:chat:ooc"), to: .main)
        #expect(store.title(for: .main) == "Atlantis - Avalon (ooc)")
    }

    @Test("W1: a custom name replaces the app name, and clearing it restores the app name")
    func customName() {
        store.addView(view("Avalon"), to: .main)

        #expect(store.renameWindow(.main, to: "Chats") == [.titleChanged(.main, "Chats - Avalon")])
        #expect(store.defaults.customName(for: .main) == "Chats")
        #expect(store.renameWindow(.main, to: "  ") == [.titleChanged(.main, "Atlantis - Avalon")])
        #expect(store.defaults.customName(for: .main) == nil)
    }

    @Test("W1: renaming a window that is not open is rejected")
    func renameUnknown() {
        #expect(store.renameWindow("missing", to: "Chats") == [.rejected(.unknownWindow("missing"))])
    }

    @Test("W1: a title is reported only when it changes")
    func titleOnlyOnChange() {
        store.addView(view("Avalon"), to: .main)
        #expect(!store.addView(view("Brigadoon"), to: .main).contains { if case .titleChanged = $0 { true } else { false } })
    }
}

@MainActor
struct NavigationTests {
    let store = LayoutStore(appName: "Atlantis")

    private func openViews() {
        store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Avalon:ooc"), to: .main)
        store.addView(view("Brigadoon"), to: .main)
    }

    @Test("V6: next and previous follow display order, skip placeholders, and wrap")
    func nextAndPrevious() {
        openViews()
        #expect(store.window(.main)?.selectedViewID == "view:Avalon:chat")

        store.selectNextView(in: .main)
        #expect(store.window(.main)?.selectedViewID == "view:Avalon:ooc")
        store.selectNextView(in: .main)
        #expect(store.window(.main)?.selectedViewID == "view:Brigadoon")
        store.selectNextView(in: .main)
        #expect(store.window(.main)?.selectedViewID == "view:Avalon:chat", "Wraps past the placeholder")
        store.selectPreviousView(in: .main)
        #expect(store.window(.main)?.selectedViewID == "view:Brigadoon")
    }

    @Test("V6: the display can supply its visible order, such as rows under a collapsed parent left out")
    func explicitDisplayOrder() {
        openViews()

        store.selectNextView(in: .main, displayOrder: ["view:Avalon:chat", "view:Brigadoon"])

        #expect(store.window(.main)?.selectedViewID == "view:Brigadoon")
    }

    @Test("V6: with the selection outside the supplied order, next starts at the first view")
    func selectionOutsideOrder() {
        openViews()
        store.selectView("view:Avalon:ooc")

        store.selectNextView(in: .main, displayOrder: ["view:Avalon:chat", "view:Brigadoon"])

        #expect(store.window(.main)?.selectedViewID == "view:Avalon:chat")
    }

    @Test("V6: the adjacent-view query answers as next and previous would, without selecting")
    func adjacentViewQuery() {
        openViews()

        #expect(store.adjacentView(in: .main, forward: true) == "view:Avalon:ooc")
        #expect(store.adjacentView(in: .main, forward: false) == "view:Brigadoon")
        #expect(store.adjacentView(in: .main, displayOrder: ["view:Avalon:chat", "view:Brigadoon"], forward: true) == "view:Brigadoon")
        #expect(store.adjacentView(in: "missing", forward: true) == nil)
        #expect(store.window(.main)?.selectedViewID == "view:Avalon:chat")
    }

    @Test("V6: an unknown window is rejected")
    func unknownWindow() {
        #expect(store.selectNextView(in: "missing") == [.rejected(.unknownWindow("missing"))])
    }
}

@MainActor
struct ViewListTests {
    let store = LayoutStore(appName: "Atlantis")

    @Test("D1: collapsing and expanding the view list is recorded and reported once")
    func collapse() {
        store.addView(view("Avalon"), to: .main)

        #expect(store.setViewListCollapsed(true, in: .main) == [.viewListCollapsedChanged(.main, true)])
        #expect(store.window(.main)?.isViewListCollapsed == true)
        #expect(store.setViewListCollapsed(true, in: .main).isEmpty)
        #expect(store.setViewListCollapsed(false, in: .main) == [.viewListCollapsedChanged(.main, false)])
    }

    @Test("D1: collapsing the view list of a window that is not open is rejected")
    func collapseUnknown() {
        #expect(store.setViewListCollapsed(true, in: "missing") == [.rejected(.unknownWindow("missing"))])
    }
}

@MainActor
struct DisplayStyleTests {
    @Test("D4: changing the style writes the preference and is reported once")
    func changeStyle() {
        let defaults = LayoutDefaults()
        let store = LayoutStore(defaults: defaults, appName: "Atlantis")

        #expect(store.setDisplayStyle(.tabbed) == [.displayStyleChanged(.tabbed)])
        #expect(defaults.displayStyle == .tabbed)
        #expect(store.setDisplayStyle(.tabbed).isEmpty)
    }

    @Test("D3: after a style change, closing a tab uses the tabbed fallback")
    func fallbackFollowsStyle() {
        let store = LayoutStore(appName: "Atlantis")
        for name in ["Avalon", "Brigadoon", "Camelot"] {
            store.addView(view(name), to: .main)
        }
        store.selectView("view:Camelot")

        store.setDisplayStyle(.tabbed)
        store.removeView("view:Camelot")

        #expect(store.window(.main)?.selectedViewID == "view:Brigadoon")
    }
}
