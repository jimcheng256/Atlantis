import Foundation
import Testing
@testable import LayoutModel

@MainActor
final class LayoutDefaultsTests {
    private let temporary = TemporaryDefaults()
    private lazy var defaults = LayoutDefaults(temporary.userDefaults)

    @Test("Preferences use Lemuria's defaults when nothing is stored")
    func defaultValues() {
        #expect(defaults.grouping == .automatic)
        #expect(defaults.displayStyle == .source)
        #expect(defaults.isDraggingEnabled)
        #expect(!defaults.usesSmallIcons)
        #expect(!defaults.showsTrafficIcon)
        #expect(!defaults.skipsViewCloseConfirmation)
    }

    @Test("The grouping policy uses Lemuria's key and raw values", arguments: [
        (GroupingPolicy.automatic, "default"),
        (.contained, "contained"),
        (.scattered, "scattered"),
    ])
    func groupingKey(policy: GroupingPolicy, rawValue: String) {
        defaults.grouping = policy
        #expect(temporary.userDefaults.string(forKey: "lemuria.window.behavior") == rawValue)

        temporary.userDefaults.set(rawValue, forKey: "lemuria.window.behavior")
        #expect(defaults.grouping == policy)
    }

    @Test("Unknown stored values fall back to the defaults")
    func unknownValues() {
        temporary.userDefaults.set("sideways", forKey: "lemuria.window.behavior")
        temporary.userDefaults.set("ribbon", forKey: "lemuria.display.style")
        #expect(defaults.grouping == .automatic)
        #expect(defaults.displayStyle == .source)
    }

    @Test("The display style uses Lemuria's key", arguments: DisplayStyle.allCases)
    func displayStyleKey(style: DisplayStyle) {
        defaults.displayStyle = style
        #expect(temporary.userDefaults.string(forKey: "lemuria.display.style") == style.rawValue)
    }

    @Test("Boolean preferences use Lemuria's keys, with dragging stored inverted")
    func booleanKeys() {
        defaults.isDraggingEnabled = false
        defaults.usesSmallIcons = true
        defaults.showsTrafficIcon = true
        defaults.skipsViewCloseConfirmation = true

        #expect(temporary.userDefaults.bool(forKey: "lemuria.dragging.disabled"))
        #expect(temporary.userDefaults.bool(forKey: "lemuria.display.smallicons"))
        #expect(temporary.userDefaults.bool(forKey: "lemuria.display.trafficIcon"))
        #expect(temporary.userDefaults.bool(forKey: "lemuria.askViewClose"))
    }

    @Test("A1: remembered mappings use lemuria.viewWindow.<path>, with the path's exact case")
    func rememberedMappings() {
        defaults.setRememberedWindow("lemuria_window:abc", for: path("Avalon:Chat"))

        #expect(temporary.userDefaults.string(forKey: "lemuria.viewWindow.Avalon:Chat") == "lemuria_window:abc")
        #expect(defaults.rememberedWindow(for: path("Avalon:Chat")) == "lemuria_window:abc")
        #expect(defaults.rememberedWindow(for: path("avalon:chat")) == nil)

        defaults.setRememberedWindow(nil, for: path("Avalon:Chat"))
        #expect(temporary.userDefaults.object(forKey: "lemuria.viewWindow.Avalon:Chat") == nil)
    }

    @Test("W1: custom window names use lemuria.windowName.<windowID>")
    func customWindowNames() {
        defaults.setCustomName("Chats", for: .main)
        #expect(temporary.userDefaults.string(forKey: "lemuria.windowName.lemuria_main") == "Chats")
        #expect(defaults.customName(for: .main) == "Chats")

        defaults.setCustomName(nil, for: .main)
        #expect(defaults.customName(for: .main) == nil)
    }

    @Test("The in-memory store behaves like UserDefaults for these keys")
    func inMemoryStore() {
        let memory = LayoutDefaults()
        memory.grouping = .scattered
        memory.setRememberedWindow("w", for: path("Avalon"))
        #expect(memory.grouping == .scattered)
        #expect(memory.rememberedWindow(for: path("Avalon")) == "w")
        #expect(memory.isDraggingEnabled)
    }
}

@MainActor
final class LayoutStateDefaultsTests {
    private let temporary = TemporaryDefaults()
    private lazy var defaults = LayoutDefaults(temporary.userDefaults)

    @Test("W2: window frames are stored by name and removed with nil")
    func windowFrames() {
        defaults.setWindowFrame("200 300 800 600 0 0 1440 900 ", named: "lemuria_main")
        #expect(temporary.userDefaults.string(forKey: "layout.windowFrame.lemuria_main") == "200 300 800 600 0 0 1440 900 ")
        #expect(defaults.windowFrame(named: "lemuria_main") == "200 300 800 600 0 0 1440 900 ")
        defaults.setWindowFrame(nil, named: "lemuria_main")
        #expect(defaults.windowFrame(named: "lemuria_main") == nil)
    }

    @Test("D1: sidebar widths, collapse state, and expanded paths are stored per window")
    func sidebarState() {
        #expect(defaults.sidebarWidth(for: .main) == nil)
        #expect(!defaults.isViewListCollapsed(for: .main))
        #expect(defaults.expandedPaths(for: .main).isEmpty)

        defaults.setSidebarWidth(252, for: .main)
        defaults.setViewListCollapsed(true, for: .main)
        defaults.setExpandedPaths(["Avalon", "Brigadoon:chat"], for: .main)

        #expect(defaults.sidebarWidth(for: .main) == 252)
        #expect(defaults.isViewListCollapsed(for: .main))
        #expect(defaults.expandedPaths(for: .main) == ["Avalon", "Brigadoon:chat"])
        #expect(temporary.userDefaults.array(forKey: "layout.expandedPaths.lemuria_main") as? [String] == ["Avalon", "Brigadoon:chat"])
    }
}

@MainActor
struct PersistedCollapseTests {
    @Test("D1: a window's collapsed view list is saved by the store and restored when the window reopens")
    func collapseSurvivesReopen() {
        let defaults = LayoutDefaults()
        let store = LayoutStore(defaults: defaults, appName: "Atlantis")
        store.addView(view("Avalon"), to: "one")
        store.setViewListCollapsed(true, in: "one")
        store.removeView("view:Avalon")

        store.addView(view("Avalon"), to: "one")

        #expect(store.window("one")?.isViewListCollapsed == true)
        #expect(defaults.isViewListCollapsed(for: "one"))
    }
}
