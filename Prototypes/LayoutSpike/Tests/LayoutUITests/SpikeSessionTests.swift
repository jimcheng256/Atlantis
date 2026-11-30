import AppKit
import LayoutModel
import LayoutUI
import Testing
@testable import LayoutSpike

@MainActor
final class SpikeSessionTests {
    private let temporary = TemporaryDefaults()
    private lazy var session = SpikeSession(userDefaults: temporary.userDefaults)

    init() {
        _ = NSApplication.shared
    }

    @Test("Each open view gets mock content, created once and dropped when the view closes")
    func contentFollowsViews() throws {
        session.store.addView(ViewRecord(id: "spike:Avalon", path: path("Avalon")))
        let controller = try #require(session.content.controller(for: "spike:Avalon"))

        session.store.addView(ViewRecord(id: "spike:Avalon:chat", path: path("Avalon:chat")))
        #expect(session.content.controller(for: "spike:Avalon") === controller)
        #expect(session.content.count == 2)

        session.store.removeView("spike:Avalon")
        #expect(session.content.count == 0)
    }

    @Test("Y1: sending output appends to the view's content and records activity")
    func sendOutput() throws {
        session.store.addView(ViewRecord(id: "spike:Avalon", path: path("Avalon")))

        session.sendOutput("Hello", to: "spike:Avalon")

        #expect(try #require(session.content.controller(for: "spike:Avalon")).outputTextView.string == "Hello\n")
        #expect(session.store.activityCount(for: "spike:Avalon", includingDescendants: false) == 1)
    }

    @Test("V4: a container window becoming key focuses its selection, and another window clears focus")
    func keyWindowForwarding() throws {
        session.store.addView(ViewRecord(id: "spike:Avalon", path: path("Avalon")))
        let windowID = WindowID.main
        defer { removeAutosaveState(for: windowID) }
        let container = ContainerWindowController(windowID: windowID, toolbarProvider: nil)

        session.windowBecameKey(try #require(container.window))
        #expect(session.store.focusedViewID == "spike:Avalon")

        session.windowBecameKey(NSWindow())
        #expect(session.store.focusedViewID == nil)
    }

    @Test("H2: placeholders weigh 0, as Atlantis answers for unconfigured paths")
    func placeholderWeight() {
        session.store.addView(ViewRecord(id: "spike:Zanzibar:chat", path: path("Zanzibar:chat")))
        session.store.addView(ViewRecord(id: "spike:Avalon", path: path("Avalon")))

        let order = session.store.window(.main)?.roots.map(\.path.rawValue)
        #expect(order == ["Avalon", "Zanzibar"])
    }

    @Test("Closing a world's main view explains that it disconnects the world")
    func closeInformation() {
        #expect(session.closeInformation(for: ViewRecord(id: "a", path: path("Avalon"))) != nil)
        #expect(session.closeInformation(for: ViewRecord(id: "b", path: path("Avalon:chat"))) == nil)
    }

    @Test("Sample views open once, under the current grouping")
    func sampleViews() {
        session.openSampleViews()
        session.openSampleViews()

        #expect(session.store.viewCount == SpikeSession.samplePaths.count)
        #expect(session.store.windowIDs == [.main])
    }

    // The traffic task's timing is not tested: in the full parallel suite,
    // a main-actor task can wait tens of seconds to resume. See the stage 7
    // notes.

    @Test("Traffic sends each line to an open view and records activity")
    func trafficLine() throws {
        session.store.addView(ViewRecord(id: "spike:Avalon", path: path("Avalon")))

        session.sendTrafficLine()
        session.sendTrafficLine()

        #expect(session.trafficLinesSent == 2)
        #expect(try #require(session.content.controller(for: "spike:Avalon")).outputTextView.string == "Traffic line 1\nTraffic line 2\n")
        #expect(session.store.activityCount(for: "spike:Avalon", includingDescendants: false) == 2)
    }

    @Test("Traffic sends nothing while no view is open")
    func trafficWithoutViews() {
        session.sendTrafficLine()
        #expect(session.trafficLinesSent == 0)
    }

    @Test("Starting traffic runs a task, and stopping cancels it")
    func trafficStartAndStop() throws {
        session.startTraffic(linesPerSecond: 20)
        let task = try #require(session.traffic)
        #expect(session.isTrafficRunning)

        session.startTraffic(linesPerSecond: 5)
        #expect(task.isCancelled)
        let restarted = try #require(session.traffic)

        session.stopTraffic()
        #expect(restarted.isCancelled)
        #expect(!session.isTrafficRunning)
    }
}
