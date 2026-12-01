import AppKit

/// A view-list row: an optional activity light, an optional icon, the name,
/// and an optional count badge.
@MainActor
final class SidebarCell: NSTableCellView {
    static let identifier = NSUserInterfaceItemIdentifier("SidebarCell")

    let light = ActivityLightButton()
    let badge = CountBadge()
    private let icon = NSImageView()
    private let name = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        identifier = Self.identifier
        imageView = icon
        textField = name
        name.lineBreakMode = .byTruncatingTail
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let stack = NSStackView(views: [light, icon, name, badge])
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SidebarCell is created in code.")
    }

    func configure(name: String, isPlaceholder: Bool, icon image: NSImage?, large: Bool) {
        self.name.stringValue = name
        // H2: placeholders appear disabled.
        self.name.textColor = isPlaceholder ? .secondaryLabelColor : .labelColor
        self.name.font = .preferredFont(forTextStyle: large ? .headline : .body)
        icon.image = image
        icon.isHidden = image == nil
        setAccessibilityLabel(isPlaceholder ? String(localized: "\(name), folder") : name)
    }

    /// Shows a count, or nothing for zero (Y4).
    func showBadge(count: Int) {
        badge.count = count
        setAccessibilityValue(count > 0 ? String(localized: "\(count) unseen lines") : nil)
    }

    func hideLight() {
        light.isHidden = true
    }

    func showLight(_ state: ActivityLightButton.Light, name: String, close: @escaping () -> Void) {
        light.isHidden = false
        light.configure(state, name: name, close: close)
        setAccessibilityValue(state.accessibilityValue)
    }
}

/// The outline style's activity light (D2, Y4). Hovering shows a close
/// button, and clicking requests a close, as in Lemuria's activity column.
/// It is a borderless `NSButton` with SF Symbols and system colors.
@MainActor
final class ActivityLightButton: NSButton {
    enum Light: Equatable {
        case none
        /// The view itself has activity: red.
        case own
        /// A collapsed row's descendants have activity: yellow.
        case descendants

        var accessibilityValue: String? {
            switch self {
            case .none: nil
            case .own: String(localized: "Unseen activity")
            case .descendants: String(localized: "Unseen activity in views below")
            }
        }
    }

    private(set) var light: Light = .none
    private(set) var isHovering = false
    private var close: (() -> Void)?
    private var tracking: NSTrackingArea?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 16, height: 16))
        isBordered = false
        imagePosition = .imageOnly
        setButtonType(.momentaryChange)
        target = self
        action = #selector(clicked)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 16),
            heightAnchor.constraint(equalToConstant: 16),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ActivityLightButton is created in code.")
    }

    func configure(_ light: Light, name: String, close: @escaping () -> Void) {
        self.light = light
        self.close = close
        toolTip = String(localized: "Close \(name)")
        setAccessibilityLabel(String(localized: "Close \(name)"))
        updateImage()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking {
            removeTrackingArea(tracking)
        }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        updateImage()
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        updateImage()
    }

    @objc private func clicked() {
        close?()
    }

    private func updateImage() {
        let symbol: String?
        let color: NSColor?
        if isHovering {
            (symbol, color) = ("xmark.circle.fill", .secondaryLabelColor)
        } else {
            switch light {
            case .none: (symbol, color) = (nil, nil)
            case .own: (symbol, color) = ("circle.fill", .systemRed)
            case .descendants: (symbol, color) = ("circle.fill", .systemYellow)
            }
        }
        image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .regular))
        contentTintColor = color
    }
}

/// A count in a capsule, as source lists show unread counts (Y4). It draws
/// with semantic colors, so it follows the appearance.
@MainActor
final class CountBadge: NSView {
    var count = 0 {
        didSet {
            isHidden = count == 0
            label.stringValue = count.formatted()
            invalidateIntrinsicContentSize()
        }
    }

    private let label = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        isHidden = true
        label.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setAccessibilityElement(false)
        setContentHuggingPriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("CountBadge is created in code.")
    }

    override var intrinsicContentSize: NSSize {
        let text = label.intrinsicContentSize
        return NSSize(width: max(text.width + 12, 20), height: text.height + 2)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
    }
}
