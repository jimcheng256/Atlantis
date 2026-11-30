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

    @Test("V6: an unknown window is rejected")
    func unknownWindow() {
        #expect(store.selectNextView(in: "missing") == [.rejected(.unknownWindow("missing"))])
    }
}
