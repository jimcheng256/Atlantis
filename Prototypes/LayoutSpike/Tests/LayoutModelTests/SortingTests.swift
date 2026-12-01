import Foundation
import Testing
@testable import LayoutModel

@MainActor
struct SortingTests {
    struct Case: CustomTestStringConvertible, Sendable {
        let label: String
        /// Child names and weights, in the order they are added.
        let children: [(String, Int)]
        let expected: [String]

        var testDescription: String { label }
    }

    @Test("H6: siblings sort by weight, highest first, then by name", arguments: [
        Case(label: "equal weights sort by name", children: [("ooc", 0), ("chat", 0), ("Notepad", 0)], expected: ["Notepad", "chat", "ooc"]),
        Case(label: "weight beats name", children: [("chat", 0), ("ooc", 5)], expected: ["ooc", "chat"]),
        Case(label: "negative weights sort last", children: [("a", -1), ("b", 0)], expected: ["b", "a"]),
        Case(
            label: "mixed case sorts uppercase before lowercase",
            children: [("banana", 0), ("apple", 0), ("Banana", 0), ("Apple", 0)],
            expected: ["Apple", "Banana", "apple", "banana"]
        ),
        Case(label: "digits sort by character, not number", children: [("chat10", 0), ("chat2", 0)], expected: ["chat10", "chat2"]),
    ])
    func siblingOrder(_ testCase: Case) {
        let store = LayoutStore()
        store.addView(view("World"), to: .main)
        for (name, weight) in testCase.children {
            store.addView(view("World:\(name)", weight: weight), to: .main)
        }

        let names = store.window(.main)?.node(at: path("World"))?.children.map(\.name)
        #expect(names == testCase.expected)
    }

    @Test("H6: the mixed-case expectation matches NSString compare(_:)")
    func mixedCaseMatchesFoundation() {
        let names = ["banana", "apple", "Banana", "Apple"]
        let foundationOrder = names.sorted { $0.compare($1) == .orderedAscending }
        #expect(foundationOrder == ["Apple", "Banana", "apple", "banana"])
    }

    @Test("H6: top-level views sort too")
    func topLevelOrder() {
        let store = LayoutStore()
        store.addView(view("Brigadoon"), to: .main)
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Camelot", weight: 3), to: .main)

        #expect(store.outline() == ["Camelot", "Avalon", "Brigadoon"])
    }

    @Test("H6, H7: case variants of a path are separate nodes in one window, uppercase first")
    func caseVariantsInOneWindow() {
        let store = LayoutStore()
        store.addView(view("World:chat", id: "first"), to: "one")
        store.addView(view("world:chat", id: "second"), to: "one")

        #expect(store.outline("one") == ["*World", "World:chat", "*world", "world:chat"])
    }

    @Test("H6: a placeholder sorts by its provider weight")
    func placeholderSorting() {
        let store = LayoutStore { $0 == path("Zanzibar") ? 9 : 0 }
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Zanzibar:chat"), to: .main)

        #expect(store.outline() == ["*Zanzibar", "Zanzibar:chat", "Avalon"])
    }

    @Test("H6: changing a weight sorts the siblings again and reports the reorder")
    func weightChange() {
        let store = LayoutStore()
        store.addView(view("World"), to: .main)
        store.addView(view("World:chat"), to: .main)
        store.addView(view("World:ooc"), to: .main)

        let events = store.setWeight(10, for: "view:World:ooc")

        #expect(events == [.viewUpdated(.main, "view:World:ooc"), .childrenReordered(.main, parent: path("World"))])
        #expect(store.outline() == ["World", "World:ooc", "World:chat"])
    }

    @Test("H6: a weight change that keeps the order reports no reorder")
    func weightChangeWithoutReorder() {
        let store = LayoutStore()
        store.addView(view("World"), to: .main)
        store.addView(view("World:chat", weight: 5), to: .main)
        store.addView(view("World:ooc"), to: .main)

        #expect(store.setWeight(6, for: "view:World:chat") == [.viewUpdated(.main, "view:World:chat")])
    }

    @Test("H6: refreshing placeholder weights sorts every window again")
    func refreshPlaceholderWeights() {
        let zanzibar = Weight()
        let store = LayoutStore { $0 == path("Zanzibar") ? zanzibar.value : 0 }
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Zanzibar:chat"), to: .main)
        #expect(store.outline() == ["Avalon", "*Zanzibar", "Zanzibar:chat"])

        zanzibar.value = 4
        let events = store.refreshPlaceholderWeights()

        #expect(events == [.childrenReordered(.main, parent: nil)])
        #expect(store.outline() == ["*Zanzibar", "Zanzibar:chat", "Avalon"])
    }
}

/// A weight a test changes after creating the store. The store's weight
/// closure is main-actor isolated and therefore `Sendable`, so it cannot
/// capture a mutable local variable.
@MainActor
private final class Weight {
    var value = 0
}
