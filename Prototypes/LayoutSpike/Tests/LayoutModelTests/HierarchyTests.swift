import Testing
@testable import LayoutModel

@MainActor
struct HierarchyTests {
    let store = LayoutStore()

    @Test("H2: a top-level view creates the window and needs no placeholder")
    func topLevelView() {
        let events = store.addView(view("Avalon"), to: .main)

        #expect(events.structural == [
            .windowCreated(.main),
            .nodeInserted(.main, "view:Avalon", path("Avalon"), .view),
        ])
        #expect(store.outline() == ["Avalon"])
        #expect(store.windowIDs == [.main])
    }

    @Test("H2: a child arriving first gets a placeholder parent")
    func childBeforeParent() throws {
        let events = store.addView(view("Avalon:chat"), to: .main)

        #expect(events.normalized.structural == [
            .windowCreated(.main),
            .nodeInserted(.main, "placeholder", path("Avalon"), .placeholder),
            .nodeInserted(.main, "view:Avalon:chat", path("Avalon:chat"), .view),
        ])
        #expect(store.outline() == ["*Avalon", "Avalon:chat"])

        let placeholder = try #require(store.window(.main)?.node(at: path("Avalon")))
        #expect(placeholder.isPlaceholder)
        #expect(placeholder.name == "Avalon")
        #expect(placeholder.weight == LayoutStore.defaultPlaceholderWeight)
        #expect(placeholder.record == nil)
        #expect(store.view(matching: path("Avalon")) == nil, "Placeholders are not real views")
    }

    @Test("H2: placeholder weights come from the weight provider")
    func placeholderWeightFromProvider() throws {
        let store = LayoutStore { $0 == path("Avalon") ? 7 : 0 }
        store.addView(view("Avalon:chat"), to: .main)
        #expect(try #require(store.window(.main)?.node(at: path("Avalon"))).weight == 7)
    }

    @Test("H3: the parent arriving later replaces the placeholder and adopts its children")
    func parentReplacesPlaceholder() throws {
        store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Avalon:Notepad"), to: .main)

        let events = store.addView(view("Avalon"), to: .main)

        #expect(events.normalized == [
            .placeholderReplaced(.main, placeholder: "placeholder", view: "view:Avalon", path("Avalon")),
        ])
        #expect(store.outline() == ["Avalon", "Avalon:Notepad", "Avalon:chat"])
        let parent = try #require(store.window(.main)?.node(at: path("Avalon")))
        #expect(parent.kind == .view)
        #expect(parent.id == "view:Avalon")
    }

    @Test("H3: a middle view replaces only its own placeholder")
    func middleReplacesPlaceholder() {
        store.addView(view("A:B:C:D"), to: .main)
        #expect(store.outline() == ["*A", "*A:B", "*A:B:C", "A:B:C:D"])

        store.addView(view("A:B"), to: .main)

        #expect(store.outline() == ["*A", "A:B", "*A:B:C", "A:B:C:D"])
    }

    @Test("H5: three levels of placeholders collapse when the leaf is removed")
    func placeholdersCollapse() {
        store.addView(view("A:B:C:D"), to: .main)

        let events = store.removeView("view:A:B:C:D")

        #expect(events.normalized == [
            .viewClosed("view:A:B:C:D", path("A:B:C:D")),
            .nodeRemoved(.main, "view:A:B:C:D", path("A:B:C:D")),
            .nodeRemoved(.main, "placeholder", path("A:B:C")),
            .nodeRemoved(.main, "placeholder", path("A:B")),
            .nodeRemoved(.main, "placeholder", path("A")),
            .windowClosed(.main),
        ])
        #expect(store.outline().isEmpty)
        #expect(store.viewCount == 0)
    }

    @Test("H5: removing a view closes its subtree, children first")
    func removeSubtree() {
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Avalon:chat:ooc"), to: .main)
        store.addView(view("Brigadoon"), to: .main)

        let events = store.removeView("view:Avalon")

        #expect(events.structural == [
            .viewClosed("view:Avalon:chat:ooc", path("Avalon:chat:ooc")),
            .viewClosed("view:Avalon:chat", path("Avalon:chat")),
            .viewClosed("view:Avalon", path("Avalon")),
            .nodeRemoved(.main, "view:Avalon", path("Avalon")),
        ])
        #expect(store.outline() == ["Brigadoon"])
        #expect(store.record(for: "view:Avalon:chat") == nil)
    }

    @Test("H5: removing a child keeps a real parent")
    func removeChildKeepsRealParent() {
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Avalon:chat"), to: .main)

        store.removeView("view:Avalon:chat")

        #expect(store.outline() == ["Avalon"])
    }

    @Test("H5: removing one of two children keeps the placeholder parent")
    func removeOneOfTwoChildren() {
        store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Avalon:Notepad"), to: .main)

        store.removeView("view:Avalon:chat")

        #expect(store.outline() == ["*Avalon", "Avalon:Notepad"])
    }

    @Test("H5: removing a placeholder closes the views below it")
    func removePlaceholder() throws {
        store.addView(view("Avalon:chat"), to: .main)
        let placeholder = try #require(store.window(.main)?.node(at: path("Avalon")))

        let events = store.removeView(placeholder.id)

        #expect(events == [
            .viewClosed("view:Avalon:chat", path("Avalon:chat")),
            .nodeRemoved(.main, placeholder.id, path("Avalon")),
            .windowClosed(.main),
        ])
        #expect(store.outline().isEmpty)
        #expect(store.viewCount == 0)
    }

    @Test("H4: a second real view with the same path is rejected")
    func duplicatePath() {
        store.addView(view("Avalon:chat"), to: .main)
        let before = store.window(.main)

        let events = store.addView(view("Avalon:chat", id: "other"), to: .main)

        #expect(events == [.rejected(.duplicatePath(path("Avalon:chat"), existing: "view:Avalon:chat"))])
        #expect(store.window(.main) == before)
    }

    @Test("H4: the duplicate check covers every window")
    func duplicatePathInOtherWindow() {
        store.addView(view("Avalon:chat"), to: .main)

        let events = store.addView(view("Avalon:chat", id: "other"), to: "second")

        #expect(events == [.rejected(.duplicatePath(path("Avalon:chat"), existing: "view:Avalon:chat"))])
        #expect(store.window("second") == nil)
    }

    @Test("H4: adding the same view twice is rejected as a duplicate path")
    func sameViewTwice() {
        store.addView(view("Avalon"), to: .main)
        #expect(store.addView(view("Avalon"), to: .main) == [.rejected(.duplicatePath(path("Avalon"), existing: "view:Avalon"))])
    }

    @Test("A different path that reuses an ID is rejected as a duplicate ID")
    func duplicateID() {
        store.addView(view("Avalon"), to: .main)
        #expect(store.addView(view("Brigadoon", id: "view:Avalon"), to: .main) == [.rejected(.duplicateID("view:Avalon"))])
    }

    @Test("A view cannot reuse a placeholder's ID")
    func placeholderIDCollision() throws {
        store.addView(view("Avalon:chat"), to: .main)
        let placeholder = try #require(store.window(.main)?.node(at: path("Avalon")))

        let events = store.addView(ViewRecord(id: placeholder.id, path: path("Brigadoon")), to: .main)

        #expect(events == [.rejected(.duplicateID(placeholder.id))])
    }

    @Test("Removing an unknown view is rejected")
    func removeUnknown() {
        #expect(store.removeView("missing") == [.rejected(.unknownView("missing"))])
    }

    @Test("H8: a view keeps its ID when it adopts children or changes weight")
    func stableIDs() {
        store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Avalon"), to: .main)
        store.setWeight(5, for: "view:Avalon")

        #expect(store.window(.main)?.node(at: path("Avalon"))?.id == "view:Avalon")
        #expect(store.windowID(containing: "view:Avalon") == .main)
    }

    @Test("Live state changes are recorded on the real view")
    func liveState() {
        store.addView(view("Avalon"), to: .main)

        let events = store.setLive(true, for: "view:Avalon")

        #expect(events == [.viewUpdated(.main, "view:Avalon")])
        #expect(store.record(for: "view:Avalon")?.isLiveSelf == true)
    }

    @Test("Observers are called in registration order")
    func observerOrder() {
        var calls: [String] = []
        store.addObserver { _ in calls.append("first") }
        store.addObserver { _ in calls.append("second") }
        store.addObserver { _ in calls.append("third") }

        store.addView(view("Avalon"), to: .main)

        #expect(calls == ["first", "second", "third"])
    }

    @Test("Observers receive each command's events after the change")
    func observers() {
        var received: [[LayoutEvent]] = []
        var outlineSeen: [String] = []
        let token = store.addObserver { [store] events in
            received.append(events)
            outlineSeen = store.outline()
        }

        let events = store.addView(view("Avalon"), to: .main)
        store.removeObserver(token)
        store.addView(view("Brigadoon"), to: .main)

        #expect(received == [events])
        #expect(outlineSeen == ["Avalon"])
    }
}
