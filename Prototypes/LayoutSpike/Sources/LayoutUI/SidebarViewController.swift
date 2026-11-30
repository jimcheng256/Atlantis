import AppKit
import LayoutModel

/// The source and outline styles' view list (D1, D2): a view-based
/// source-list outline of a window's tree.
@MainActor
final class SidebarViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate, NSMenuDelegate {
    enum Mode {
        /// D1: large top-level rows with icons, and a count badge (Y4).
        case source
        /// D2: small rows with an activity light, and icons only when
        /// `lemuria.display.trafficIcon` is set.
        case outline
    }

    /// A stable reference for each node, because `NSOutlineView` tracks items
    /// by identity. Reusing items across reloads keeps their expansion.
    final class Item {
        let id: ViewID
        var node: Node
        var children: [Item] = []

        init(node: Node) {
            id = node.id
            self.node = node
        }
    }

    let mode: Mode
    let outlineView = SidebarOutlineView()
    private let windowID: WindowID
    private let context: DisplayContext
    private var roots: [Item] = []
    private var itemsByID: [ViewID: Item] = [:]
    private var itemsByPath: [String: Item] = [:]
    private var isApplyingSelection = false
    /// Expanded rows' paths, saved as they change (D1). Paths of rows that
    /// are not open stay, so a row that arrives later expands.
    private var expandedPaths: Set<String>
    private var isRestoringExpansion = false
    /// Set by the display while it saves layout (``LayoutStatePersisting``).
    var isSavingExpansion = false
    /// The row being dragged, until its drag session ends (G1).
    private var draggedID: ViewID?
    /// The row the context menu was last built for (G9).
    private var clickedID: ViewID?
    /// The context menu's Move to Window submenu (G9).
    private lazy var moveMenu = MoveMenu(action: #selector(moveClickedRowToWindow(_:)), target: self) { [context] in
        context.moveTargets()
    }

    init(windowID: WindowID, mode: Mode, context: DisplayContext) {
        self.windowID = windowID
        self.mode = mode
        self.context = context
        expandedPaths = context.defaults.expandedPaths(for: windowID)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SidebarViewController is created in code.")
    }

    override func loadView() {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("View"))
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column
        outlineView.headerView = nil
        outlineView.style = .sourceList
        outlineView.rowSizeStyle = mode == .outline ? .small : .default
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.setAccessibilityLabel(String(localized: "Views"))
        outlineView.onUnhandledKey = { [context] event in context.forwardKey(event) }
        // G1: rows drag within the app only. A drop outside every container
        // window opens a new window (G4).
        outlineView.setDraggingSourceOperationMask(.move, forLocal: true)
        outlineView.setDraggingSourceOperationMask([], forLocal: false)
        let menu = NSMenu(title: String(localized: "View"))
        menu.delegate = self
        outlineView.menu = menu

        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 600))
        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        view = scrollView
    }

    // MARK: Updates

    /// Rebuilds the outline from `window`, keeping item identities, and
    /// expands rows whose paths were saved as expanded, including rows that
    /// just arrived (D1).
    func reload(from window: WindowState) {
        _ = view
        var reused: [ViewID: Item] = [:]
        func build(_ node: Node) -> Item {
            let item = itemsByID[node.id] ?? Item(node: node)
            item.node = node
            item.children = node.children.map(build)
            reused[node.id] = item
            return item
        }
        roots = window.roots.map(build)
        itemsByID = reused
        itemsByPath = Dictionary(uniqueKeysWithValues: reused.values.map { ($0.node.path.rawValue, $0) })
        outlineView.reloadData()
        isRestoringExpansion = true
        defer { isRestoringExpansion = false }
        // Parents come before children, so each child's row exists.
        for item in roots.flatMap(Self.preorder) where expandedPaths.contains(item.node.path.rawValue) {
            outlineView.expandItem(item)
        }
    }

    private static func preorder(_ item: Item) -> [Item] {
        [item] + item.children.flatMap(preorder)
    }

    /// Redraws every row's badge or light without changing the selection
    /// or expansion (Y4).
    func refreshRows() {
        guard outlineView.numberOfRows > 0 else { return }
        outlineView.reloadData(
            forRowIndexes: IndexSet(integersIn: 0..<outlineView.numberOfRows),
            columnIndexes: IndexSet(integer: 0)
        )
    }

    /// Selects a view's row without reporting it as a user selection, first
    /// expanding its ancestors (D1).
    func select(_ id: ViewID?) {
        _ = view
        isApplyingSelection = true
        defer { isApplyingSelection = false }
        guard let id, let item = itemsByID[id] else {
            outlineView.deselectAll(nil)
            return
        }
        for ancestor in item.node.path.ancestors.reversed() {
            if let ancestorItem = itemsByPath[ancestor.rawValue] {
                outlineView.expandItem(ancestorItem)
            }
        }
        let row = outlineView.row(forItem: item)
        if row >= 0 {
            outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            outlineView.scrollRowToVisible(row)
        }
    }

    /// The real views in visible row order, skipping placeholders and the
    /// children of collapsed rows (V6).
    var visibleViewIDs: [ViewID] {
        (0..<outlineView.numberOfRows).compactMap { row in
            guard let item = outlineView.item(atRow: row) as? Item, !item.node.isPlaceholder else { return nil }
            return item.id
        }
    }

    func isExpanded(_ id: ViewID) -> Bool {
        itemsByID[id].map(outlineView.isItemExpanded) ?? false
    }

    func expand(_ id: ViewID) {
        if let item = itemsByID[id] {
            outlineView.expandItem(item)
        }
    }

    func collapse(_ id: ViewID) {
        if let item = itemsByID[id] {
            outlineView.collapseItem(item)
        }
    }

    /// The cell showing a node, if its row is visible.
    func cell(for id: ViewID) -> SidebarCell? {
        guard let item = itemsByID[id] else { return nil }
        let row = outlineView.row(forItem: item)
        guard row >= 0 else { return nil }
        return outlineView.view(atColumn: 0, row: row, makeIfNecessary: true) as? SidebarCell
    }

    // MARK: Data source

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? Item)?.children.count ?? roots.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let item = item as? Item else { return roots[index] }
        return item.children[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? Item).map { !$0.children.isEmpty } ?? false
    }

    // MARK: Dragging (G1, G2)

    /// Any row can be dragged, including a placeholder, unless dragging is
    /// off (G2).
    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> (any NSPasteboardWriting)? {
        guard let item = item as? Item else { return nil }
        return context.drag?.pasteboardItem(for: item.id)
    }

    func outlineView(
        _ outlineView: NSOutlineView,
        draggingSession session: NSDraggingSession,
        willBeginAt screenPoint: NSPoint,
        forItems draggedItems: [Any]
    ) {
        draggedID = (draggedItems.first as? Item)?.id
        // A drop outside every container window is not a failure: it opens
        // a new window there (G4), so the image should not slide back.
        session.animatesToStartingPositionsOnCancelOrFail = false
        context.drag?.sessionBegan()
    }

    func outlineView(
        _ outlineView: NSOutlineView,
        draggingSession session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        guard let id = draggedID else { return }
        draggedID = nil
        context.drag?.sessionEnded(dragging: id, at: NSEvent.mouseLocation, event: NSApp.currentEvent)
    }

    // MARK: Context menu (G9)

    /// Builds the clicked row's menu: Move to New Window and Move to Window.
    /// A click outside every row shows no menu.
    func menuNeedsUpdate(_ menu: NSMenu) {
        fillContextMenu(menu, forRow: outlineView.clickedRow)
    }

    /// Fills `menu` for the row at `row`, or leaves it empty for no row.
    func fillContextMenu(_ menu: NSMenu, forRow row: Int) {
        menu.removeAllItems()
        clickedID = nil
        guard let item = outlineView.item(atRow: row) as? Item else { return }
        let newWindow = menu.addItem(
            withTitle: String(localized: "Move to New Window"),
            action: #selector(moveClickedRowToNewWindow(_:)),
            keyEquivalent: ""
        )
        newWindow.target = self
        let windows = menu.addItem(withTitle: String(localized: "Move to Window"), action: nil, keyEquivalent: "")
        windows.submenu = moveMenu.makeMenu()
        clickedID = item.id
    }

    @objc private func moveClickedRowToNewWindow(_ sender: Any?) {
        guard let id = clickedID else { return }
        context.move(id, .newWindow(topLeft: nil))
    }

    @objc private func moveClickedRowToWindow(_ sender: Any?) {
        guard let id = clickedID, let target = MoveMenu.windowID(of: sender) else { return }
        context.move(id, .window(target))
    }

    // MARK: Delegate

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let item = item as? Item else { return nil }
        let cell = outlineView.makeView(withIdentifier: SidebarCell.identifier, owner: self) as? SidebarCell ?? SidebarCell()
        let node = item.node
        let isExpanded = outlineView.isItemExpanded(item)
        let own = context.activityCount(node.id, false)
        let total = context.activityCount(node.id, true)

        switch mode {
        case .source:
            let isLarge = node.path.isTopLevel && !context.usesSmallIcons()
            cell.configure(name: node.name, isPlaceholder: node.isPlaceholder, icon: Self.icon(for: node, large: isLarge), large: isLarge)
            // Y4: the view's own count when expanded, the total when
            // collapsed.
            cell.showBadge(count: isExpanded ? own : total)
            cell.hideLight()
        case .outline:
            let icon = context.showsTrafficIcon() ? Self.icon(for: node, large: false) : nil
            cell.configure(name: node.name, isPlaceholder: node.isPlaceholder, icon: icon, large: false)
            cell.showBadge(count: 0)
            // Y4: red for the view's own activity, yellow for a collapsed
            // row whose descendants have activity.
            let light: ActivityLightButton.Light = own > 0 ? .own : (!isExpanded && total > 0) ? .descendants : .none
            cell.showLight(light, name: node.name) { [context] in context.requestClose(node.id) }
        }
        return cell
    }

    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        guard mode == .source, let item = item as? Item, item.node.path.isTopLevel, !context.usesSmallIcons() else {
            return outlineView.rowHeight
        }
        return 32
    }

    /// Placeholders cannot be selected (H2).
    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        (item as? Item).map { !$0.node.isPlaceholder } ?? false
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isApplyingSelection,
            let item = outlineView.item(atRow: outlineView.selectedRow) as? Item,
            !item.node.isPlaceholder
        else { return }
        context.select(item.id)
    }

    /// Saves the row's expansion synchronously (D1), and redraws it, because
    /// its badge or light depends on whether it is expanded (Y4).
    func outlineViewItemDidExpand(_ notification: Notification) {
        saveExpansion(notification, expanded: true)
        refresh(notification)
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        saveExpansion(notification, expanded: false)
        refresh(notification)
    }

    private func saveExpansion(_ notification: Notification, expanded: Bool) {
        guard isSavingExpansion, !isRestoringExpansion, let item = notification.userInfo?["NSObject"] as? Item else { return }
        let path = item.node.path.rawValue
        if expanded {
            expandedPaths.insert(path)
        } else {
            expandedPaths.remove(path)
        }
        context.defaults.setExpandedPaths(expandedPaths, for: windowID)
    }

    private func refresh(_ notification: Notification) {
        guard let item = notification.userInfo?["NSObject"] as? Item else { return }
        let row = outlineView.row(forItem: item)
        if row >= 0 {
            outlineView.reloadData(forRowIndexes: IndexSet(integer: row), columnIndexes: IndexSet(integer: 0))
        }
    }

    private static func icon(for node: Node, large: Bool) -> NSImage? {
        let symbol = node.isPlaceholder ? "folder" : node.path.isTopLevel ? "globe" : "terminal"
        return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(scale: large ? .large : .medium))
    }
}

/// Sends printable key presses to the selected view, as Lemuria's sidebar
/// does (D1). Navigation keys stay with the outline.
@MainActor
final class SidebarOutlineView: NSOutlineView {
    var onUnhandledKey: ((NSEvent) -> Void)?

    override func keyDown(with event: NSEvent) {
        if Self.isTextInput(event), let onUnhandledKey {
            onUnhandledKey(event)
        } else {
            super.keyDown(with: event)
        }
    }

    /// Letters, digits, whitespace, and punctuation without Command or
    /// Control, matching Lemuria's `isalnum`, `isspace`, and `ispunct` test.
    static func isTextInput(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.isDisjoint(with: [.command, .control]),
            let scalar = event.characters?.unicodeScalars.first
        else { return false }
        let textCharacters = CharacterSet.alphanumerics.union(.whitespacesAndNewlines).union(.punctuationCharacters).union(.symbols)
        return textCharacters.contains(scalar) && !(0xF700...0xF8FF).contains(scalar.value)
    }
}
