/// Identifies a container window. The raw value persists in defaults keys,
/// frame autosave names, and toolbar identifiers, so it must stay stable.
public struct WindowID: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible,
    ExpressibleByStringLiteral
{
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.init(rawValue: value)
    }

    public var description: String { rawValue }

    /// The window that Lemuria's contained policy and final fallback use (A2, A4).
    public static let main: WindowID = "lemuria_main"
}

/// Identifies a view. It is stable and separate from the view's path (H8).
public struct ViewID: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible,
    ExpressibleByStringLiteral
{
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.init(rawValue: value)
    }

    public var description: String { rawValue }
}
