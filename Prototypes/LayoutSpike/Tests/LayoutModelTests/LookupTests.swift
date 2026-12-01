import Testing
@testable import LayoutModel

@MainActor
struct LookupTests {
    let store = LayoutStore()

    @Test("H7: lookup across windows ignores case")
    func caseInsensitiveAcrossWindows() {
        store.addView(view("Avalon:Chat"), to: "second")

        #expect(store.view(matching: path("avalon:chat")) == "view:Avalon:Chat")
        #expect(store.view(matching: path("AVALON:CHAT")) == "view:Avalon:Chat")
        #expect(store.view(matching: path("Avalon:ooc")) == nil)
    }

    @Test("H7: lookup within a window is case-sensitive")
    func caseSensitiveWithinWindow() {
        store.addView(view("Avalon:Chat"), to: .main)
        let window = store.window(.main)

        #expect(window?.node(at: path("Avalon:Chat"))?.id == "view:Avalon:Chat")
        #expect(window?.node(at: path("avalon:chat")) == nil)
        #expect(window?.node(at: path("Avalon:chat")) == nil)
    }

    @Test("H7: paths that differ only by case are separate views, and the first added wins lookup")
    func caseOnlyDifferences() {
        store.addView(view("Avalon:Chat"), to: "one")
        store.addView(view("Avalon:chat"), to: "two")

        #expect(store.viewCount == 2)
        #expect(store.view(matching: path("AVALON:CHAT")) == "view:Avalon:Chat")
        #expect(store.window("two")?.node(at: path("Avalon:chat"))?.id == "view:Avalon:chat")
    }

    @Test("H2: the same path can be a placeholder in one window and a real view in another")
    func placeholderAndViewInDifferentWindows() {
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Avalon:chat"), to: "two")

        #expect(store.outline("one") == ["Avalon"])
        #expect(store.outline("two") == ["*Avalon", "Avalon:chat"])
        #expect(store.view(matching: path("Avalon")) == "view:Avalon")
        #expect(store.windowIDs == ["one", "two"])
    }

    @Test("Lookups find the window of real views and placeholders")
    func windowContaining() throws {
        store.addView(view("Avalon:chat"), to: "two")
        let placeholder = try #require(store.window("two")?.node(at: path("Avalon")))

        #expect(store.windowID(containing: "view:Avalon:chat") == "two")
        #expect(store.windowID(containing: placeholder.id) == "two")
        #expect(store.node(withID: placeholder.id)?.isPlaceholder == true)
        #expect(store.windowID(containing: "missing") == nil)
    }

    @Test("Display order lists real views without placeholders")
    func displayOrder() {
        store.addView(view("Brigadoon"), to: .main)
        store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Avalon:Notepad"), to: .main)

        let order = store.window(.main)?.viewsInDisplayOrder.map(\.path.rawValue)
        #expect(order == ["Avalon:Notepad", "Avalon:chat", "Brigadoon"])
        #expect(store.window(.main)?.nodeCount == 4)
    }
}
