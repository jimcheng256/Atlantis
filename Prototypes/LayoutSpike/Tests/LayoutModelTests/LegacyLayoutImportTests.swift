import Foundation
import Testing
@testable import LayoutModel

/// Stage 7: importing Lemuria's layout keys from an export of Atlantis's
/// defaults. The seeded keys and values follow the shapes in a real export.
@MainActor
final class LegacyLayoutImportTests {
    private let temporary = TemporaryDefaults()
    private lazy var defaults = LayoutDefaults(temporary.userDefaults)

    @discardableResult
    private func importing(_ values: [String: Any]) -> LegacyLayoutImport.Summary {
        LegacyLayoutImport(values: values).apply(to: defaults)
    }

    // MARK: Frames (W2)

    @Test("W2: a legacy position and content size are kept under Lemuria's keys, replacing a saved frame")
    func frame() {
        defaults.setWindowFrame("1 2 3 4 0 0 1440 900 ", named: "lemuria_main")

        let summary = importing([
            "lemuria.windowPos.x.lemuria_main": 272.0,
            "lemuria.windowPos.y.lemuria_main": 164.0,
            "lemuria.windowSize.width.lemuria_main": 1251.0,
            "lemuria.windowSize.height.lemuria_main": 859.0,
        ])

        #expect(summary.windowFrames == 1)
        #expect(defaults.legacyWindowFrame(for: .main) == LegacyWindowFrame(x: 272, y: 164, width: 1251, height: 859))
        #expect(defaults.windowFrame(named: "lemuria_main") == nil)
        #expect(temporary.userDefaults.double(forKey: "lemuria.windowSize.width.lemuria_main") == 1251)
    }

    @Test("W2: as in Lemuria, a position or size applies only when both of its values are nonzero")
    func partialFrame() {
        importing([
            "lemuria.windowPos.x.sizeOnly": 0.0,
            "lemuria.windowPos.y.sizeOnly": 120.0,
            "lemuria.windowSize.width.sizeOnly": 700.0,
            "lemuria.windowSize.height.sizeOnly": 500.0,
            "lemuria.windowPos.x.positionOnly": 40.0,
            "lemuria.windowPos.y.positionOnly": 60.0,
        ])

        #expect(defaults.legacyWindowFrame(for: "sizeOnly") == LegacyWindowFrame(width: 700, height: 500))
        #expect(defaults.legacyWindowFrame(for: "positionOnly") == LegacyWindowFrame(x: 40, y: 60))
    }

    @Test("W2: a frame with no usable values is skipped")
    func emptyFrame() {
        let summary = importing([
            "lemuria.windowPos.x.empty": 0.0,
            "lemuria.windowSize.width.empty": 640.0,
        ])

        #expect(summary.windowFrames == 0)
        #expect(defaults.legacyWindowFrame(for: "empty") == nil)
        #expect(summary.skipped.keys.sorted() == ["lemuria.windowPos.x.empty", "lemuria.windowSize.width.empty"])
    }

    @Test("W2: legacy frame values may be strings, as floatForKey: accepts")
    func stringFrame() {
        defaults.setLegacyWindowFrame(nil, for: .main)
        temporary.userDefaults.set("300", forKey: "lemuria.windowPos.x.lemuria_main")
        temporary.userDefaults.set("200.5", forKey: "lemuria.windowPos.y.lemuria_main")

        #expect(defaults.legacyWindowFrame(for: .main) == LegacyWindowFrame(x: 300, y: 200.5))
    }

    // MARK: Sidebar width and collapse (D1)

    @Test("D1: the split view's saved state gives the width and collapse, as Lemuria applies it last", arguments: [
        ("2 138 1112", 138.0, false),
        ("2 200.251 598.749", 200.0, false),
        ("2 -149.937 599", 149.0, true),
        // Lemuria raises a saved width below its minimum of 120.
        ("2 60 700", 120.0, false),
        ("2 0 800", 120.0, true),
    ])
    func splitViewState(state: String, width: Double, collapsed: Bool) {
        let summary = importing([
            "RBSplitView V lemuria_main": state,
            "lemuria.outlineView.width.lemuria_main": "250.000000",
        ])

        #expect(defaults.sidebarWidth(for: .main) == width)
        #expect(defaults.isViewListCollapsed(for: .main) == collapsed)
        #expect(summary.sidebarWidths == 1)
        #expect(summary.collapsedViewLists == (collapsed ? 1 : 0))
    }

    @Test("D1: without split view state, the outline width key gives the width")
    func outlineWidth() {
        importing(["lemuria.outlineView.width.lemuria_main": "250.000000"])

        #expect(defaults.sidebarWidth(for: .main) == 250)
        #expect(!defaults.isViewListCollapsed(for: .main))
    }

    @Test("D1: an outline width below Lemuria's minimum is skipped, so the default width applies")
    func narrowOutlineWidth() {
        let summary = importing(["lemuria.outlineView.width.lemuria_main": "80.000000"])

        #expect(defaults.sidebarWidth(for: .main) == nil)
        #expect(summary.skipped["lemuria.outlineView.width.lemuria_main"] != nil)
    }

    @Test("D1: split view state that does not parse is skipped")
    func badSplitViewState() {
        let summary = importing([
            "RBSplitView V lemuria_main": "3 100 200",
            "RBSplitView H Avalon": "2 520 81",
        ])

        #expect(defaults.sidebarWidth(for: .main) == nil)
        #expect(summary.skipped.keys.sorted() == ["RBSplitView V lemuria_main"])
    }

    // MARK: Expansion (D1)

    @Test("D1: expanded rows are imported, and window IDs with dots resolve from the export's other keys")
    func expansion() {
        let scattered: WindowID = "window:Atlantis.spawn:Lost Souls:OOC"
        let dropped: WindowID = "lemuria_window:817750946.643086.1"
        let summary = importing([
            "lemuria.outlineView.width.window:Atlantis.spawn:Lost Souls": "200.000000",
            "lemuria.outlineView.width.window:Atlantis.spawn:Lost Souls:OOC": "200.000000",
            "lemuria.viewWindow.Nethack (alt.org):chat": dropped.rawValue,
            "lemuria.itemExpanded.window:Atlantis.spawn:Lost Souls:OOC.Lost Souls": true,
            "lemuria.itemExpanded.lemuria_window:817750946.643086.1.Nethack (alt.org)": true,
            "lemuria.itemExpanded.lemuria_main.Avalon": true,
            "lemuria.itemExpanded.lemuria_main.Brigadoon": false,
        ])

        #expect(defaults.expandedPaths(for: scattered) == ["Lost Souls"])
        #expect(defaults.expandedPaths(for: "window:Atlantis.spawn:Lost Souls").isEmpty)
        #expect(defaults.expandedPaths(for: dropped) == ["Nethack (alt.org)"])
        #expect(defaults.expandedPaths(for: .main) == ["Avalon"])
        #expect(summary.expandedRows == 3)
        #expect(summary.skipped.isEmpty)
    }

    @Test("D1: when two window IDs match an expansion key, the longer one wins")
    func expansionPrefersLongerWindowID() {
        importing([
            "lemuria.viewWindow.Avalon": "lemuria_window:1",
            "lemuria.viewWindow.Brigadoon": "lemuria_window:1.5",
            "lemuria.itemExpanded.lemuria_window:1.5.Brigadoon": true,
        ])

        #expect(defaults.expandedPaths(for: "lemuria_window:1.5") == ["Brigadoon"])
        #expect(defaults.expandedPaths(for: "lemuria_window:1").isEmpty)
    }

    @Test("D1: an expanded row in a window named by no other key is skipped")
    func expansionInUnknownWindow() {
        let summary = importing(["lemuria.itemExpanded.lemuria_window:1.5.Avalon": true])

        #expect(summary.expandedRows == 0)
        #expect(summary.skipped.keys.sorted() == ["lemuria.itemExpanded.lemuria_window:1.5.Avalon"])
    }

    // MARK: Preferences, mappings, and names

    @Test("A1, W1: preferences, remembered mappings, and window names are copied under the same keys")
    func preferencesMappingsAndNames() {
        let summary = importing([
            "lemuria.window.behavior": "contained",
            "lemuria.display.style": "outline",
            "lemuria.dragging.disabled": true,
            "lemuria.display.smallicons": false,
            "lemuria.display.trafficIcon": 1,
            "lemuria.askViewClose": true,
            "lemuria.viewWindow.Live Notification Other": "lemuria_main",
            "lemuria.viewWindow.Avalon:chat": "lemuria_window:1",
            "lemuria.windowName.lemuria_window:1": "Chat",
        ])

        #expect(defaults.grouping == .contained)
        #expect(defaults.displayStyle == .outline)
        #expect(!defaults.isDraggingEnabled)
        #expect(!defaults.usesSmallIcons)
        #expect(defaults.showsTrafficIcon)
        #expect(defaults.skipsViewCloseConfirmation)
        #expect(defaults.rememberedWindow(for: path("Live Notification Other")) == .main)
        #expect(defaults.rememberedWindow(for: path("Avalon:chat")) == "lemuria_window:1")
        #expect(defaults.customName(for: "lemuria_window:1") == "Chat")
        #expect(summary.preferences == 6)
        #expect(summary.rememberedWindows == 2)
        #expect(summary.windowNames == 1)
        #expect(summary.skipped.isEmpty)
    }

    @Test("Values of the wrong type or unknown values are skipped, and other domains' keys are ignored")
    func invalidValues() {
        let summary = importing([
            "lemuria.window.behavior": "sideways",
            "lemuria.display.style": 3,
            "lemuria.viewWindow.Avalon::chat": "lemuria_main",
            "lemuria.windowName.lemuria_main": 12,
            "lemuria.somethingNew": "x",
            "NSWindow Frame Preferences": "1 2 3 4",
        ])

        #expect(defaults.grouping == .automatic)
        #expect(defaults.displayStyle == .source)
        #expect(summary.skipped.keys.sorted() == [
            "lemuria.display.style",
            "lemuria.somethingNew",
            "lemuria.viewWindow.Avalon::chat",
            "lemuria.window.behavior",
            "lemuria.windowName.lemuria_main",
        ])
    }

    // MARK: Reading an export

    @Test("An exported plist is read as a dictionary")
    func readsExport() throws {
        let url = TemporaryDefaults.directory.appending(path: "\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: url) }
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["lemuria.display.style": "tabbed", "Other": 1],
            format: .binary,
            options: 0
        )
        try data.write(to: url)

        let legacy = try LegacyLayoutImport(contentsOf: url)
        legacy.apply(to: defaults)

        #expect(defaults.displayStyle == .tabbed)
    }

    @Test("A file that is not a dictionary plist is refused")
    func refusesOtherFiles() throws {
        let url = TemporaryDefaults.directory.appending(path: "\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: url) }
        let data = try PropertyListSerialization.data(fromPropertyList: ["a", "b"], format: .xml, options: 0)
        try data.write(to: url)

        #expect(throws: LegacyLayoutImport.ReadError.notADictionary) {
            try LegacyLayoutImport(contentsOf: url)
        }
    }
}
