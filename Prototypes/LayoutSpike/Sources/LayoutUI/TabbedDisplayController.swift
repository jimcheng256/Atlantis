import AppKit
import LayoutModel
import SwiftUI

/// The tabbed style (D3): a tab strip above the content.
///
/// The strip is custom, because `NSTabView` and `NSTabViewController` have
/// no close buttons, counts, or tab drag-out. It is SwiftUI built from
/// standard buttons and symbols.
@MainActor
public final class TabbedDisplayController: NSViewController, DisplayController {
    public let style = DisplayStyle.tabbed
    public let contentHost = ContentHost()
    let strip: TabStripModel
    private let context: DisplayContext
    private var stripView: NSView?

    public init(context: DisplayContext = DisplayContext()) {
        self.context = context
        strip = TabStripModel(context: context)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("TabbedDisplayController is created in code.")
    }

    override public func loadView() {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        let stripView = NSHostingView(rootView: TabStripView(model: strip))
        addChild(contentHost)

        let stack = NSStackView(views: [stripView, contentHost.view])
        stack.orientation = .vertical
        stack.spacing = 0
        stack.alignment = .leading
        stack.detachesHiddenViews = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stripView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            contentHost.view.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
        self.stripView = stripView
        self.view = view
    }

    /// The tab strip has no layout state of its own. Its collapse state is
    /// the store's.
    public func restoreLayoutState() {}

    public func saveLayoutState() {}

    public func finishLayoutState() {}

    /// Tab order is the tree's real views in display order (D3, V6).
    public var displayOrder: [ViewID] { strip.tabs.map(\.id) }

    public var isViewListCollapsed: Bool {
        _ = view
        return stripView?.isHidden ?? false
    }

    public func reload(from window: WindowState) {
        strip.update(views: window.viewsInDisplayOrder, selected: window.selectedViewID)
    }

    public func select(_ id: ViewID?) {
        strip.select(id)
    }

    public func refreshActivity() {
        strip.refreshCounts()
    }

    /// Collapsing hides the tab bar without resizing the window, as in
    /// Lemuria (D3).
    public func setViewListCollapsed(_ collapsed: Bool, resizesWindow: Bool) {
        _ = view
        stripView?.isHidden = collapsed
    }
}

/// The tab strip's state, observed by ``TabStripView``.
@MainActor
final class TabStripModel: ObservableObject {
    struct Tab: Identifiable, Hashable {
        let id: ViewID
        let name: String
        var count: Int
        var isSelected: Bool
    }

    @Published private(set) var tabs: [Tab] = []
    private let context: DisplayContext

    init(context: DisplayContext) {
        self.context = context
    }

    func update(views: [Node], selected: ViewID?) {
        tabs = views.map { Tab(id: $0.id, name: $0.name, count: context.activityCount($0.id, false), isSelected: $0.id == selected) }
    }

    func select(_ id: ViewID?) {
        for index in tabs.indices {
            tabs[index].isSelected = tabs[index].id == id
        }
    }

    /// D3, Y4: each tab shows the view's own count.
    func refreshCounts() {
        for index in tabs.indices {
            tabs[index].count = context.activityCount(tabs[index].id, false)
        }
    }

    func choose(_ id: ViewID) {
        context.select(id)
    }

    func close(_ id: ViewID) {
        context.requestClose(id)
    }
}

/// The tab strip (D3). Tabs follow tree order and cannot be reordered.
struct TabStripView: View {
    @ObservedObject var model: TabStripModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(model.tabs) { tab in
                    TabButton(tab: tab, model: model)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
        }
        .frame(height: 30)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Views")
    }
}

private struct TabButton: View {
    let tab: TabStripModel.Tab
    let model: TabStripModel

    var body: some View {
        HStack(spacing: 4) {
            Button {
                model.choose(tab.id)
            } label: {
                HStack(spacing: 4) {
                    Text(tab.name)
                        .lineLimit(1)
                    if tab.count > 0 {
                        Text(tab.count, format: .number)
                            .monospacedDigit()
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .background(.quaternary, in: Capsule())
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tab.name)
            .accessibilityValue(tab.count > 0 ? "\(tab.count) unseen lines" : "")
            .accessibilityAddTraits(tab.isSelected ? .isSelected : [])

            Button {
                model.close(tab.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
            }
            .buttonStyle(.borderless)
            .help("Close \(tab.name)")
            .accessibilityLabel("Close \(tab.name)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            tab.isSelected ? Color(nsColor: .unemphasizedSelectedContentBackgroundColor) : .clear,
            in: RoundedRectangle(cornerRadius: 6)
        )
    }
}
