import AppKit
import LayoutModel
import UniformTypeIdentifiers

/// Where a moved view goes, from a drop or a Move to Window command (G3,
/// G4, G9).
public enum MoveRequest: Equatable, Sendable {
    /// An open container window.
    case window(WindowID)
    /// A new window with the source window's size. Its top-left corner is at
    /// `topLeft` in screen coordinates, or offset from the source window when
    /// `topLeft` is `nil`.
    case newWindow(topLeft: CGPoint?)
}

/// A window a view can move to, as the Move to Window submenu lists it (G9).
public struct MoveTarget: Equatable, Sendable {
    public let windowID: WindowID
    public let title: String

    public init(windowID: WindowID, title: String) {
        self.windowID = windowID
        self.title = title
    }
}

/// The drag rules for detaching and reattaching views (G1 through G8).
///
/// Sidebar rows and tabs start drags with ``pasteboardItem(for:)``, and
/// container windows accept them with ``operation(for:over:)`` and
/// ``acceptDrop(from:on:)``. Nothing moves until the drag session ends
/// (G7). Then ``sessionEnded(dragging:at:event:)`` moves the view to the
/// window that accepted the drop, or to a new window when the drop landed
/// anywhere else, or leaves it alone when the drag was canceled.
@MainActor
public final class DragController {
    /// The pasteboard type that carries a dragged view's ID within the app.
    public static let viewType = UTType(exportedAs: "net.riverdark.layoutspike.view")
    public static let pasteboardType = NSPasteboard.PasteboardType(viewType.identifier)

    /// What a finished drag does.
    public enum Outcome: Equatable, Sendable {
        case move(ViewID, MoveRequest)
        case none
    }

    private let store: LayoutStore
    private let perform: @MainActor (ViewID, MoveRequest) -> Void
    /// The window that accepted the current drag's drop, until the session
    /// ends.
    private var dropTarget: WindowID?

    /// - Parameter perform: Moves a view. The window coordinator supplies
    ///   it, so drops and menu commands share one path (G9).
    public init(store: LayoutStore, perform: @escaping @MainActor (ViewID, MoveRequest) -> Void) {
        self.store = store
        self.perform = perform
    }

    /// G2: `lemuria.dragging.disabled` turns dragging off. Read at each
    /// drag, so a change applies at once.
    public var isDraggingEnabled: Bool {
        store.defaults.isDraggingEnabled
    }

    // MARK: Sources

    /// The pasteboard item for dragging a real view or a placeholder with its
    /// subtree (G1), or `nil` when dragging is off (G2) or the node is gone.
    public func pasteboardItem(for id: ViewID) -> NSPasteboardItem? {
        guard isDraggingEnabled, store.node(withID: id) != nil else { return nil }
        let item = NSPasteboardItem()
        item.setString(id.rawValue, forType: Self.pasteboardType)
        return item
    }

    /// Starts tracking a new drag session.
    public func sessionBegan() {
        dropTarget = nil
    }

    /// Called when a drag session that a row or tab started ends. The move
    /// waits until AppKit has finished with the session, because it can
    /// close the window whose view started the drag (G6).
    public func sessionEnded(dragging id: ViewID, at screenPoint: CGPoint, event: NSEvent?) {
        guard case .move(let id, let request) = outcome(dragging: id, endedAt: screenPoint, canceled: Self.isCancel(event)) else {
            return
        }
        Task { @MainActor [perform] in perform(id, request) }
    }

    /// What a drag that ended at `screenPoint` does, clearing the drop it
    /// recorded.
    ///
    /// - A drop that a container window accepted moves the view there (G3).
    ///   For the source window, the move changes nothing (G5).
    /// - A drop anywhere else opens a new window there (G4).
    /// - A canceled drag changes nothing (G8).
    public func outcome(dragging id: ViewID, endedAt screenPoint: CGPoint, canceled: Bool) -> Outcome {
        defer { dropTarget = nil }
        if let dropTarget {
            return .move(id, .window(dropTarget))
        }
        if canceled || store.node(withID: id) == nil {
            return .none
        }
        return .move(id, .newWindow(topLeft: screenPoint))
    }

    /// Whether the event that ended a drag was Escape. AppKit reports a drag
    /// canceled with Escape and one dropped outside every destination with
    /// the same empty operation, so the ending event tells them apart.
    static func isCancel(_ event: NSEvent?) -> Bool {
        guard let event, event.type == .keyDown else { return false }
        return event.keyCode == 53
    }

    // MARK: Destinations

    /// The view a pasteboard carries, if it is still open in a window.
    public func viewID(in pasteboard: NSPasteboard) -> ViewID? {
        guard let raw = pasteboard.string(forType: Self.pasteboardType) else { return nil }
        let id = ViewID(rawValue: raw)
        return store.node(withID: id) == nil ? nil : id
    }

    /// A container window accepts a dragged view, including over the source
    /// window, where the drop changes nothing (G3, G5).
    public func operation(for pasteboard: NSPasteboard, over windowID: WindowID) -> NSDragOperation {
        guard isDraggingEnabled, store.window(windowID) != nil, viewID(in: pasteboard) != nil else { return [] }
        return .move
    }

    /// Records a drop on a container window. The view moves when the
    /// session ends (G7).
    public func acceptDrop(from pasteboard: NSPasteboard, on windowID: WindowID) -> Bool {
        guard operation(for: pasteboard, over: windowID) == .move else { return false }
        dropTarget = windowID
        return true
    }
}
