import SessionTypes

public struct Rule: Equatable, Sendable {
    /// Identifies the rule in its list.
    public var name: String
    public var isEnabled: Bool

    public init(name: String, isEnabled: Bool = true) {
        self.name = name
        self.isEnabled = isEnabled
    }
}
