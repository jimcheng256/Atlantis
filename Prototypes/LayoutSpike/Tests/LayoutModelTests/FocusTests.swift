import Testing
@testable import LayoutModel

@MainActor
struct FocusTests {
    let store = LayoutStore(appName: "Atlantis")

    @Test("The first real view in a window is selected, and later views do not change the selection")
    func initialSelection() {
        let first = store.addView(view("Avalon:chat"), to: .main)
        store.addView(view("Avalon"), to: .main)

        #expect(first.derived.first == .selectionChanged(.main, "view:Avalon:chat"))
        #expect(store.window(.main)?.selectedViewID == "view:Avalon:chat")
        #expect(store.focusedViewID == nil, "No container window is key yet")
    }

    @Test("V4: a container window becoming key focuses its selected view")
    func keyWindowFocuses() {
        store.addView(view("Avalon"), to: .main)

        let events = store.setKeyWindow(.main)

        #expect(events == [.viewFocused("view:Avalon")])
        #expect(store.focusedViewID == "view:Avalon")
    }

    @Test("V4: another window becoming key leaves no view focused")
    func otherWindowUnfocuses() {
        store.addView(view("Avalon"), to: .main)
        store.setKeyWindow(.main)

        #expect(store.setKeyWindow(nil) == [.viewUnfocused("view:Avalon")])
        #expect(store.focusedViewID == nil)
    }

    @Test("V4: switching key windows unfocuses the old view before focusing the new one")
    func switchKeyWindows() {
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Brigadoon"), to: "two")
        store.setKeyWindow("one")

        #expect(store.setKeyWindow("two") == [.viewUnfocused("view:Avalon"), .viewFocused("view:Brigadoon")])
    }

    @Test("V4: the app resigning active leaves no view focused, and reactivating restores focus")
    func appActivation() {
        store.addView(view("Avalon"), to: .main)
        store.setKeyWindow(.main)

        #expect(store.setAppActive(false) == [.viewUnfocused("view:Avalon")])
        #expect(store.setAppActive(true) == [.viewFocused("view:Avalon")])
    }

    @Test("A key window ID that is not open counts as no container window")
    func unknownKeyWindow() {
        store.addView(view("Avalon"), to: .main)
        store.setKeyWindow("missing")
        #expect(store.keyWindowID == nil)
        #expect(store.focusedViewID == nil)
    }

    @Test("V2, V3: selecting a view in the key window focuses it")
    func selectInKeyWindow() {
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Avalon:chat"), to: .main)
        store.setKeyWindow(.main)

        let events = store.selectView("view:Avalon:chat")

        #expect(events == [
            .selectionChanged(.main, "view:Avalon:chat"),
            .titleChanged(.main, "Atlantis - Avalon (chat)"),
            .viewUnfocused("view:Avalon"),
            .viewFocused("view:Avalon:chat"),
        ])
    }

    @Test("V2: selecting a view in another window asks for that window to become key")
    func selectInOtherWindow() {
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Brigadoon"), to: "two")
        store.addView(view("Brigadoon:chat"), to: "two")
        store.setKeyWindow("one")

        let events = store.selectView("view:Brigadoon:chat")

        #expect(events.contains(.keyWindowRequested("two")))
        #expect(store.focusedViewID == "view:Avalon", "Focus moves when the window reports that it is key")
        store.setKeyWindow("two")
        #expect(store.focusedViewID == "view:Brigadoon:chat")
    }

    @Test("Intended difference: selection in a background window does not take focus")
    func backgroundSelectionKeepsFocus() {
        store.addView(view("Avalon"), to: "one")
        store.addView(view("Brigadoon"), to: "two")
        store.addView(view("Brigadoon:chat"), to: "two")
        store.setKeyWindow("one")

        store.selectNextView(in: "two")

        #expect(store.window("two")?.selectedViewID == "view:Brigadoon:chat")
        #expect(store.focusedViewID == "view:Avalon")
    }

    @Test("Placeholders cannot be selected")
    func placeholderNotSelectable() throws {
        store.addView(view("Avalon:chat"), to: .main)
        let placeholder = try #require(store.window(.main)?.node(at: path("Avalon")))

        #expect(store.selectView(placeholder.id) == [.rejected(.notSelectable(placeholder.id))])
    }

    @Test("Closing the focused view focuses the replacement selection without unfocusing the closed view")
    func closeFocusedView() {
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Brigadoon"), to: .main)
        store.setKeyWindow(.main)

        let events = store.removeView("view:Avalon")

        #expect(events.derived == [
            .selectionChanged(.main, "view:Brigadoon"),
            .titleChanged(.main, "Atlantis - Brigadoon"),
            .viewFocused("view:Brigadoon"),
        ])
    }

    struct FallbackCase: CustomTestStringConvertible, Sendable {
        let style: DisplayStyle
        let closed: String
        let expected: ViewID
        var testDescription: String { "\(style.rawValue), closing \(closed)" }
    }

    @Test("D1, D3: the selection after closing the selected view depends on the display style", arguments: [
        FallbackCase(style: .source, closed: "Camelot", expected: "view:Avalon"),
        FallbackCase(style: .outline, closed: "Camelot", expected: "view:Avalon"),
        FallbackCase(style: .tabbed, closed: "Camelot", expected: "view:Brigadoon"),
        FallbackCase(style: .tabbed, closed: "Avalon", expected: "view:Brigadoon"),
    ])
    func selectionFallback(_ testCase: FallbackCase) {
        let defaults = LayoutDefaults()
        defaults.displayStyle = testCase.style
        let store = LayoutStore(defaults: defaults, appName: "Atlantis")
        for name in ["Avalon", "Brigadoon", "Camelot", "Dunsinane"] {
            store.addView(view(name), to: .main)
        }
        store.selectView(ViewID(rawValue: "view:\(testCase.closed)"))

        store.removeView(ViewID(rawValue: "view:\(testCase.closed)"))

        #expect(store.window(.main)?.selectedViewID == testCase.expected)
    }

    @Test("D3: closing a parent tab selects the nearest tab outside its subtree")
    func tabFallbackSkipsSubtree() {
        let defaults = LayoutDefaults()
        defaults.displayStyle = .tabbed
        let store = LayoutStore(defaults: defaults, appName: "Atlantis")
        store.addView(view("Avalon"), to: .main)
        store.addView(view("Brigadoon"), to: .main)
        store.addView(view("Brigadoon:chat"), to: .main)
        store.addView(view("Camelot"), to: .main)
        store.selectView("view:Brigadoon:chat")

        store.removeView("view:Brigadoon")

        #expect(store.window(.main)?.selectedViewID == "view:Avalon")
    }
}
