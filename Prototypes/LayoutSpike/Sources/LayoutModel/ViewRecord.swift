/// Describes a real view, as the host registers it.
///
/// The view's name is the last path component, which is how Atlantis names
/// spawns and the notepad. The UI layer finds a view's content by its ID.
public struct ViewRecord: Hashable, Sendable {
    public var id: ViewID
    public var path: ViewPath
    /// Higher weights sort first (H6).
    public var weight: Int
    /// Whether the view itself is live, such as a connected world. Whether a
    /// view counts as live for close confirmation also depends on its
    /// descendants (V1, W6).
    public var isLiveSelf: Bool

    public init(id: ViewID, path: ViewPath, weight: Int = 0, isLiveSelf: Bool = false) {
        self.id = id
        self.path = path
        self.weight = weight
        self.isLiveSelf = isLiveSelf
    }

    public var name: String { path.name }
}
