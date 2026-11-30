import AppKit
import LayoutModel

/// The source style's view list (D1): a view-based source-list outline of a
/// window's tree.
@MainActor
final class SidebarViewController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate {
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

    /// Called when the user selects a real view.
    var onSelect: ((ViewID) -> Void)?
    /// Called with a key press the outline does not handle.
    var onUnhandledKey: ((NSEvent) -> Void)?
    /// Whether every row is small (`lemuria.display.smallicons`).
    var usesSmallIcons: () -> Bool = { false }

    let outlineView = SidebarOutlineView()
    private let windowID: WindowID
    private var roots: [Item] = []
    private var itemsByID: [ViewID: Item] = [:]
    private var itemsByPath: [String: Item] = [:]
    private var isApplyingSelection = false

    private static let cellIdentifier = NSUserInterfaceItemIdentifier("ViewCell")

    init(windowID: WindowID) {
        self.windowID = windowID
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
        outlineView.rowSizeStyle = .default
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.setAccessibilityLabel(String(localized: "Views"))
        outlineView.onUnhandledKey = { [weak self] event in self?.onUnhandledKey?(event) }

        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 600))
        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        view = scrollView

        outlineView.autosaveName = AutosaveNames.viewList(windowID)
        outlineView.autosaveExpandedItems = true
    }

    // MARK: Updates

    /// Rebuilds the outline from `window`, keeping item identities, and
    /// reapplies saved expansion to rows that arrived (D1).
    func reload(from window: WindowState) {
        _ = view  // Loads the view. loadViewIfNeeded() needs macOS 14.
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
        // Turning autosave off and on again applies the saved expansion to
        // rows that were not present when the outline first loaded.
        outlineView.autosaveExpandedItems = false
        outlineView.autosaveExpandedItems = true
    }

    /// Selects a view's row without reporting it as a user selection, first
    /// expanding its ancestors (D1).
    func select(_ id: ViewID?) {
        _ = view  // Loads the view. loadViewIfNeeded() needs macOS 14.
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

    func outlineView(_ outlineView: NSOutlineView, persistentObjectForItem item: Any?) -> Any? {
        (item as? Item)?.node.path.rawValue
    }

    func outlineView(_ outlineView: NSOutlineView, itemForPersistentObject object: Any) -> Any? {
        (object as? String).flatMap { itemsByPath[$0] }
    }

    // MARK: Delegate

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let item = item as? Item else { return nil }
        let cell = outlineView.makeView(withIdentifier: Self.cellIdentifier, owner: self) as? NSTableCellView ?? makeCell()
        let node = item.node
        let isLarge = node.path.isTopLevel && !usesSmallIcons()
        let symbol = node.isPlaceholder ? "folder" : node.path.isTopLevel ? "globe" : "terminal"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        cell.imageView?.image = image?.withSymbolConfiguration(.init(scale: isLarge ? .large : .medium))
        cell.textField?.stringValue = node.name
        cell.textField?.textColor = node.isPlaceholder ? .secondaryLabelColor : .labelColor
        cell.textField?.font = .preferredFont(forTextStyle: isLarge ? .headline : .body)
        cell.setAccessibilityLabel(node.isPlaceholder ? String(localized: "\(node.name), folder") : node.name)
        return cell
    }

    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        guard let item = item as? Item, item.node.path.isTopLevel, !usesSmallIcons() else {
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
        onSelect?(item.id)
    }

    private func makeCell() -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = Self.cellIdentifier
        let imageView = NSImageView()
        let textField = NSTextField(labelWithString: "")
        textField.lineBreakMode = .byTruncatingTail
        for subview in [imageView, textField] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(subview)
        }
        cell.imageView = imageView
        cell.textField = textField
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 20),
            textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 6),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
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
