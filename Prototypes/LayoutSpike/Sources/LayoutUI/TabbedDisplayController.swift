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

    // MARK: Dragging (G1, G2)

    /// The pasteboard item for dragging a tab out, or `nil` when dragging is
    /// off (G2).
    func pasteboardItem(for id: ViewID) -> NSPasteboardItem? {
        context.drag?.pasteboardItem(for: id)
    }

    func dragBegan() {
        context.drag?.sessionBegan()
    }

    func dragEnded(_ id: ViewID, at screenPoint: CGPoint, event: NSEvent?) {
        context.drag?.sessionEnded(dragging: id, at: screenPoint, event: event)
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
            // Mouse clicks and drags go to the drag area. Keyboard and
            // VoiceOver presses still reach the button.
            .overlay(TabDragArea(id: tab.id, name: tab.name, model: model))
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

/// Covers a tab's label to start dragging the tab out (D3, G1), and selects
/// the tab on a click.
///
/// SwiftUI's `onDrag` does not report where or how a drag ended, which G4
/// and G8 need, so the tab starts an `NSDraggingSession` from AppKit.
private struct TabDragArea: NSViewRepresentable {
    let id: ViewID
    let name: String
    let model: TabStripModel

    func makeNSView(context: Context) -> TabDragView {
        TabDragView()
    }

    func updateNSView(_ view: TabDragView, context: Context) {
        view.viewID = id
        view.name = name
        view.model = model
    }
}

@MainActor
final class TabDragView: NSView, NSDraggingSource {
    /// How far the pointer moves before a press becomes a drag.
    static let dragThreshold: CGFloat = 4

    var viewID: ViewID?
    var name = ""
    weak var model: TabStripModel?
    /// The press that may become a drag, until the pointer moves far enough
    /// or the button comes up.
    private var pressEvent: NSEvent?
    /// The tab being dragged, until its session ends.
    private var draggedID: ViewID?

    override init(frame: NSRect) {
        super.init(frame: frame)
        // The tab's button is the accessible element.
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("TabDragView is created in code.")
    }

    /// A tab in a background window can be dragged without first clicking
    /// the window.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        pressEvent = event
    }

    override func mouseDragged(with event: NSEvent) {
        guard let press = pressEvent, let viewID, let model else { return }
        let start = press.locationInWindow
        let now = event.locationInWindow
        guard hypot(now.x - start.x, now.y - start.y) >= Self.dragThreshold else { return }
        pressEvent = nil
        guard let pasteboardItem = model.pasteboardItem(for: viewID) else { return }

        let item = NSDraggingItem(pasteboardWriter: pasteboardItem)
        let image = Self.dragImage(named: name)
        let origin = convert(press.locationInWindow, from: nil)
        item.setDraggingFrame(NSRect(origin: NSPoint(x: origin.x - 12, y: origin.y - image.size.height / 2), size: image.size), contents: image)
        draggedID = viewID
        model.dragBegan()
        let session = beginDraggingSession(with: [item], event: press, source: self)
        // A drop outside every container window opens a new window there
        // (G4), so the image should not slide back.
        session.animatesToStartingPositionsOnCancelOrFail = false
    }

    override func mouseUp(with event: NSEvent) {
        defer { pressEvent = nil }
        guard pressEvent != nil, let viewID else { return }
        model?.choose(viewID)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        guard let id = draggedID else { return }
        draggedID = nil
        model?.dragEnded(id, at: NSEvent.mouseLocation, event: NSApp.currentEvent)
    }

    /// A tab-shaped image with the view's name, drawn with semantic colors.
    private static func dragImage(named name: String) -> NSImage {
        let text = NSAttributedString(string: name, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
            .foregroundColor: NSColor.labelColor,
        ])
        let size = NSSize(width: ceil(text.size().width) + 24, height: 24)
        return NSImage(size: size, flipped: false) { rect in
            NSColor.controlBackgroundColor.setFill()
            NSColor.separatorColor.setStroke()
            let shape = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
            shape.fill()
            shape.stroke()
            text.draw(at: NSPoint(x: 12, y: (rect.height - text.size().height) / 2))
            return true
        }
    }
}
