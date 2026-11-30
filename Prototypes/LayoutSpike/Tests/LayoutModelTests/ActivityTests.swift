import Testing
@testable import LayoutModel

@MainActor
struct ActivityTests {
    let store = LayoutStore(appName: "Atlantis")

    /// Opens `Avalon` and `Avalon:chat` in lemuria_main, with `Avalon`
    /// selected and focused in the key window.
    private func openFocusedWorld() {
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Avalon:chat"), to: .main)
        store.setKeyWindow(.main)
    }

    @Test("Y1, Y2: output on an unfocused view counts, and the first count starts activity")
    func unfocusedActivity() {
        openFocusedWorld()

        let first = store.recordActivity(for: "view:Avalon:chat")
        let second = store.recordActivity(for: "view:Avalon:chat")

        #expect(first == [.activityCountChanged("view:Avalon:chat", 1), .activityStarted("view:Avalon:chat")])
        #expect(second == [.activityCountChanged("view:Avalon:chat", 2)])
        #expect(store.activityCount(for: "view:Avalon:chat", includingDescendants: false) == 2)
        #expect(store.activeViewIDs == ["view:Avalon:chat"])
    }

    @Test("Y1: output on the focused view does not count while the app is active")
    func focusedActivityWhileActive() {
        openFocusedWorld()
        #expect(store.focusedViewID == "view:Avalon")

        #expect(store.recordActivity(for: "view:Avalon").isEmpty)
        #expect(store.activityCount(for: "view:Avalon", includingDescendants: false) == 0)
    }

    @Test("Y1: output on the selected view counts while the app is inactive, and clears on reactivation")
    func focusedActivityWhileInactive() {
        openFocusedWorld()
        store.setAppActive(false)
        #expect(store.focusedViewID == nil)

        store.recordActivity(for: "view:Avalon")
        #expect(store.activityCount(for: "view:Avalon", includingDescendants: false) == 1)

        let events = store.setAppActive(true)
        #expect(events == [.viewFocused("view:Avalon"), .activityCleared("view:Avalon")])
        #expect(store.activeViewIDs.isEmpty)
    }

    @Test("Y2: focusing a view clears its activity")
    func focusClearsActivity() {
        openFocusedWorld()
        store.recordActivity(for: "view:Avalon:chat")

        let events = store.selectView("view:Avalon:chat")

        #expect(events.contains(.activityCleared("view:Avalon:chat")))
        #expect(store.activeViewCount == 0)
    }

    @Test("Y2: the active view count is the Dock badge")
    func dockBadge() {
        openFocusedWorld()
        store.addView(view("Brigadoon"), to: .main)
        store.recordActivity(for: "view:Avalon:chat")
        store.recordActivity(for: "view:Avalon:chat")
        store.recordActivity(for: "view:Brigadoon")

        #expect(store.activeViewCount == 2)
    }

    @Test("Y3: activity rolls up through descendants and placeholders")
    func rollUp() throws {
        store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Avalon:chat:ooc"), to: .main)
        store.addView(view("Avalon:Notepad"), to: .main)
        store.recordActivity(for: "view:Avalon:chat")
        store.recordActivity(for: "view:Avalon:chat:ooc")
        store.recordActivity(for: "view:Avalon:chat:ooc")
        let placeholder = try #require(store.window(.main)?.node(at: path("Avalon")))

        #expect(store.activityCount(for: placeholder.id, includingDescendants: true) == 3)
        #expect(store.activityCount(for: placeholder.id, includingDescendants: false) == 0)
        #expect(store.hasActivity(placeholder.id, includingDescendants: true))
        #expect(!store.hasActivity(placeholder.id, includingDescendants: false))
        #expect(store.activityCount(for: "view:Avalon:chat", includingDescendants: true) == 3)
        #expect(store.activityCount(for: "view:Avalon:chat", includingDescendants: false) == 1)
        #expect(!store.hasActivity("view:Avalon:Notepad", includingDescendants: true))
    }

    @Test("Y5: closing a view clears its activity before it closes")
    func closeClearsActivity() {
        openFocusedWorld()
        store.recordActivity(for: "view:Avalon:chat")

        let events = store.removeView("view:Avalon:chat")

        #expect(events.prefix(2) == [.activityCleared("view:Avalon:chat"), .viewClosed("view:Avalon:chat", path("Avalon:chat"))])
        #expect(store.activeViewCount == 0)
    }

    @Test("V7: select next active view picks the view whose activity began earliest")
    func selectNextActiveView() {
        openFocusedWorld()
        store.addView(view("Brigadoon"), to: .main)
        store.recordActivity(for: "view:Brigadoon")
        store.recordActivity(for: "view:Avalon:chat")
        store.recordActivity(for: "view:Avalon:chat")

        store.selectNextActiveView()
        #expect(store.focusedViewID == "view:Brigadoon")

        store.selectNextActiveView()
        #expect(store.focusedViewID == "view:Avalon:chat")
        #expect(store.selectNextActiveView().isEmpty)
    }

    @Test("Activity on a placeholder or unknown view is rejected")
    func activityOnPlaceholder() throws {
        store.addView(view("Avalon:chat"), to: .main)
        let placeholder = try #require(store.window(.main)?.node(at: path("Avalon")))

        #expect(store.recordActivity(for: placeholder.id) == [.rejected(.unknownView(placeholder.id))])
        #expect(store.recordActivity(for: "missing") == [.rejected(.unknownView("missing"))])
    }
}
