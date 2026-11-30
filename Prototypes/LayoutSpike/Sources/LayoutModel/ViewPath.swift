import Foundation

/// A colon-separated view path such as `Avalon:chat` (H1).
///
/// The first component is the world. Equality is case-sensitive, as Lemuria's
/// lookups within a window are. ``lookupKey`` supports the case-insensitive
/// lookup Lemuria uses across all windows (H7).
public struct ViewPath: Hashable, Sendable, CustomStringConvertible {
    public static let separator: Character = ":"

    /// The path's components, from the world down. Never empty, and no
    /// component is empty.
    public let components: [String]

    /// Parses a path. Returns `nil` for an empty string or an empty component,
    /// such as `Avalon::chat` or `Avalon:`.
    public init?(_ string: String) {
        self.init(components: string.split(separator: Self.separator, omittingEmptySubsequences: false).map(String.init))
    }

    /// Returns `nil` when `components` is empty or contains an empty or
    /// colon-containing component.
    public init?(components: [String]) {
        guard !components.isEmpty,
            components.allSatisfy({ !$0.isEmpty && !$0.contains(Self.separator) })
        else {
            return nil
        }
        self.components = components
    }

    private init(validatedComponents: ArraySlice<String>) {
        components = Array(validatedComponents)
    }

    public var rawValue: String { components.joined(separator: String(Self.separator)) }

    public var description: String { rawValue }

    /// The last component. Atlantis uses it as the view's name, and Lemuria
    /// uses it as a placeholder's name (H2).
    public var name: String { components[components.count - 1] }

    public var isTopLevel: Bool { components.count == 1 }

    /// The parent path, or `nil` for a top-level path.
    public var parent: ViewPath? {
        isTopLevel ? nil : ViewPath(validatedComponents: components.dropLast())
    }

    /// Every ancestor, nearest first, as the automatic assignment policy walks
    /// them (A4).
    public var ancestors: [ViewPath] {
        (1..<components.count).reversed().map { ViewPath(validatedComponents: components.prefix($0)) }
    }

    /// The top-level path, then each descendant path down to and including
    /// this one.
    public var lineage: [ViewPath] {
        (1...components.count).map { ViewPath(validatedComponents: components.prefix($0)) }
    }

    /// The key for case-insensitive lookup across windows (H7). Lemuria
    /// compares `lowercaseString` values, which do not depend on the locale.
    public var lookupKey: String { rawValue.lowercased() }

    /// Whether `other` is strictly below this path.
    public func isAncestor(of other: ViewPath) -> Bool {
        other.components.count > components.count && other.components.starts(with: components)
    }
}
