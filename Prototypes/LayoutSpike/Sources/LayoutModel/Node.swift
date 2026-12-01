import Foundation

/// One entry in a window's view tree: a real view or a placeholder for a
/// missing ancestor (H2).
public struct Node: Hashable, Sendable, Identifiable {
    public enum Kind: Hashable, Sendable {
        case view
        /// A folder for an ancestor that is not open in this window. It cannot
        /// be selected.
        case placeholder
    }

    public let id: ViewID
    public let path: ViewPath
    public let kind: Kind
    public internal(set) var weight: Int
    public internal(set) var isLiveSelf: Bool
    /// Children in display order (H6).
    public internal(set) var children: [Node]

    /// Records insertion order. Siblings have distinct names, so this only
    /// breaks ties that `compare(_:)` reports between distinct strings, and
    /// keeps sorting deterministic. Earlier insertions sort first.
    let sequence: Int

    init(record: ViewRecord, sequence: Int, children: [Node] = []) {
        id = record.id
        path = record.path
        kind = .view
        weight = record.weight
        isLiveSelf = record.isLiveSelf
        self.children = children
        self.sequence = sequence
    }

    init(placeholderID: ViewID, path: ViewPath, weight: Int, sequence: Int) {
        id = placeholderID
        self.path = path
        kind = .placeholder
        self.weight = weight
        isLiveSelf = false
        children = []
        self.sequence = sequence
    }

    public var name: String { path.name }

    public var isPlaceholder: Bool { kind == .placeholder }

    /// The record for a real view, or `nil` for a placeholder.
    public var record: ViewRecord? {
        guard kind == .view else { return nil }
        return ViewRecord(id: id, path: path, weight: weight, isLiveSelf: isLiveSelf)
    }

    /// This node and its descendants, parents before children.
    public var preorder: [Node] {
        [self] + children.flatMap(\.preorder)
    }

    /// This node's descendants and then the node, children before parents.
    var postorder: [Node] {
        children.flatMap(\.postorder) + [self]
    }

    /// Lemuria's sort order (H6): higher weight first, then name with
    /// `NSString.compare(_:)`, which is case-sensitive.
    static func precedes(_ lhs: Node, _ rhs: Node) -> Bool {
        if lhs.weight != rhs.weight {
            return lhs.weight > rhs.weight
        }
        switch lhs.name.compare(rhs.name) {
        case .orderedAscending: return true
        case .orderedDescending: return false
        case .orderedSame: return lhs.sequence < rhs.sequence
        }
    }
}
