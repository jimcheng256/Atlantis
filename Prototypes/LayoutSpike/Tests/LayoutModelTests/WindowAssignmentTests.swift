import Testing
@testable import LayoutModel

/// Tests of the pure assignment function, using hand-built snapshots.
struct WindowAssignmentTests {
    private typealias OpenView = AssignmentSnapshot.OpenView
    private typealias OpenWindow = AssignmentSnapshot.OpenWindow

    private func resolve(
        _ pathString: String,
        policy: GroupingPolicy = .automatic,
        views: [OpenView] = [],
        windows: [OpenWindow] = [],
        remembered: [String: WindowID] = [:],
        usesOwnMapping: Bool = true
    ) -> WindowAssignment {
        WindowAssignment.resolve(
            path: path(pathString),
            viewID: ViewID(rawValue: "view:\(pathString)"),
            policy: policy,
            snapshot: AssignmentSnapshot(openViews: views, openWindows: windows),
            usesOwnMapping: usesOwnMapping
        ) { remembered[$0.rawValue] }
    }

    @Test("A1: a remembered mapping beats every policy", arguments: GroupingPolicy.allCases)
    func rememberedMappingWins(policy: GroupingPolicy) {
        let result = resolve(
            "Avalon:chat",
            policy: policy,
            views: [OpenView(path: path("Avalon"), windowID: "one")],
            windows: [OpenWindow(id: "one", nodeCount: 1)],
            remembered: ["Avalon:chat": "remembered"]
        )
        #expect(result == WindowAssignment(windowID: "remembered", reason: .rememberedMapping))
    }

    @Test("A6: the view's own mapping can be ignored")
    func ignoreOwnMapping() {
        let result = resolve("Avalon", policy: .contained, remembered: ["Avalon": "remembered"], usesOwnMapping: false)
        #expect(result.windowID == .main)
    }

    @Test("A2: contained always uses lemuria_main")
    func contained() {
        let result = resolve(
            "Avalon:chat",
            policy: .contained,
            views: [OpenView(path: path("Avalon"), windowID: "one")],
            windows: [OpenWindow(id: "one", nodeCount: 5)]
        )
        #expect(result == WindowAssignment(windowID: .main, reason: .contained))
    }

    @Test("A3: scattered uses window:<viewUID> and starts with the view list collapsed")
    func scattered() {
        let result = resolve("Avalon:chat", policy: .scattered, views: [OpenView(path: path("Avalon"), windowID: "one")])
        #expect(result == WindowAssignment(windowID: "window:view:Avalon:chat", reason: .scattered))
        #expect(result.startsWithViewListCollapsed)
        #expect(!resolve("Avalon", policy: .contained).startsWithViewListCollapsed)
    }

    struct AncestorCase: CustomTestStringConvertible, Sendable {
        let label: String
        let views: [AssignmentSnapshot.OpenView]
        let remembered: [String: WindowID]
        let expected: WindowAssignment
        var testDescription: String { label }
    }

    @Test("A4: the nearest resolvable ancestor wins", arguments: [
        AncestorCase(
            label: "open grandparent, remembered parent: the parent is nearer",
            views: [AssignmentSnapshot.OpenView(path: path("A"), windowID: "one")],
            remembered: ["A:B": "two"],
            expected: WindowAssignment(windowID: "two", reason: .rememberedAncestor(path("A:B")))
        ),
        AncestorCase(
            label: "open parent, remembered grandparent: the parent is nearer",
            views: [AssignmentSnapshot.OpenView(path: path("A:B"), windowID: "one")],
            remembered: ["A": "two"],
            expected: WindowAssignment(windowID: "one", reason: .openAncestor(path("A:B")))
        ),
        AncestorCase(
            label: "an open ancestor beats its own remembered mapping",
            views: [AssignmentSnapshot.OpenView(path: path("A:B"), windowID: "one")],
            remembered: ["A:B": "two"],
            expected: WindowAssignment(windowID: "one", reason: .openAncestor(path("A:B")))
        ),
        AncestorCase(
            label: "only the grandparent resolves",
            views: [AssignmentSnapshot.OpenView(path: path("A"), windowID: "one")],
            remembered: [:],
            expected: WindowAssignment(windowID: "one", reason: .openAncestor(path("A")))
        ),
    ])
    func nearestAncestor(_ testCase: AncestorCase) {
        let result = resolve(
            "A:B:C",
            views: testCase.views,
            windows: [OpenWindow(id: "one", nodeCount: 1), OpenWindow(id: "big", nodeCount: 9)],
            remembered: testCase.remembered
        )
        #expect(result == testCase.expected)
    }

    @Test("A4, H7: an open ancestor matches ignoring case, and a remembered ancestor matches exactly")
    func ancestorCase() {
        let open = resolve("avalon:chat", views: [OpenView(path: path("Avalon"), windowID: "one")])
        #expect(open == WindowAssignment(windowID: "one", reason: .openAncestor(path("avalon"))))

        let remembered = resolve("avalon:chat", remembered: ["Avalon": "two"])
        #expect(remembered == WindowAssignment(windowID: .main, reason: .fallback))
    }

    @Test("A4: with no ancestor, the most-populated window wins")
    func mostViews() {
        let result = resolve("Avalon", windows: [OpenWindow(id: "small", nodeCount: 2), OpenWindow(id: "big", nodeCount: 3)])
        #expect(result == WindowAssignment(windowID: "big", reason: .mostViews))
    }

    @Test("A8: ties for the most-populated window go to the earliest created")
    func tieBreak() {
        let result = resolve(
            "Avalon",
            windows: [OpenWindow(id: "first", nodeCount: 3), OpenWindow(id: "second", nodeCount: 3), OpenWindow(id: "third", nodeCount: 1)]
        )
        #expect(result == WindowAssignment(windowID: "first", reason: .mostViews))
    }

    @Test("A4: with no open window, lemuria_main is the fallback")
    func fallback() {
        #expect(resolve("Avalon:chat") == WindowAssignment(windowID: .main, reason: .fallback))
    }

    @Test("A5, A7: a remembered window that is not open is still returned")
    func rememberedWindowNotOpen() {
        let result = resolve("Avalon", windows: [OpenWindow(id: "one", nodeCount: 1)], remembered: ["Avalon": "lemuria_window:old"])
        #expect(result.windowID == "lemuria_window:old")
    }
}
