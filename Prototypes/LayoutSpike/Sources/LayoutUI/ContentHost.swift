import AppKit
import LayoutModel

/// Content that can take keyboard focus when its view gains focus (V3).
@MainActor
public protocol FocusableContent: AnyObject {
    /// Makes the content's main control the first responder.
    func focus()
}

/// The names under which AppKit autosaves a container window's state in the
/// standard defaults (W2, D1).
public enum AutosaveNames {
    public static func frame(_ windowID: WindowID) -> String {
        windowID.rawValue
    }

    public static func sidebar(_ windowID: WindowID) -> String {
        "\(windowID.rawValue).sidebar"
    }

    public static func viewList(_ windowID: WindowID) -> String {
        "\(windowID.rawValue).viewList"
    }

    /// The defaults keys AppKit writes for those names.
    public static func defaultsKeys(for windowID: WindowID) -> [String] {
        [
            "NSWindow Frame \(frame(windowID))",
            "NSToolbar Configuration \(windowID.rawValue)",
            "NSSplitView Subview Frames \(sidebar(windowID))",
            "NSOutlineView Items \(viewList(windowID))",
        ]
    }
}

/// Shows the selected view's content. It reparents the content controller's
/// existing view and never recreates it (V5).
@MainActor
public final class ContentHost: NSViewController {
    public private(set) var shownViewID: ViewID?
    public private(set) var shownController: NSViewController?

    private let emptyLabel = NSTextField(labelWithString: String(localized: "No View Selected"))

    override public func loadView() {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 600))
        emptyLabel.font = .preferredFont(forTextStyle: .title3)
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)
        NSLayoutConstraint.activate([
            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
        self.view = view
    }

    /// Shows `controller` for `viewID`, or the empty state for `nil`. The
    /// controller is taken from any other host that shows it.
    public func show(_ controller: NSViewController?, for viewID: ViewID?) {
        guard controller !== shownController else {
            shownViewID = viewID
            return
        }
        if let previous = shownController, previous.parent === self {
            previous.view.removeFromSuperview()
            previous.removeFromParent()
        }
        shownController = controller
        shownViewID = controller == nil ? nil : viewID
        emptyLabel.isHidden = controller != nil
        guard let controller else { return }

        controller.removeFromParent()
        addChild(controller)
        let content = controller.view
        content.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    /// Lets go of a controller that another host has taken.
    func releaseIfTaken() {
        if let shownController, shownController.parent !== self {
            self.shownController = nil
            shownViewID = nil
            emptyLabel.isHidden = false
        }
    }
}
