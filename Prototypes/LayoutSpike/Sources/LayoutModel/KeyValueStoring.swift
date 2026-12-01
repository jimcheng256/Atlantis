import Foundation

/// The subset of `UserDefaults` that ``LayoutDefaults`` uses, so the store can
/// run against real defaults or an in-memory store.
@MainActor
public protocol KeyValueStoring: AnyObject {
    func object(forKey key: String) -> Any?
    func string(forKey key: String) -> String?
    func bool(forKey key: String) -> Bool
    func set(_ value: Any?, forKey key: String)
    func removeObject(forKey key: String)
}

extension UserDefaults: KeyValueStoring {}

/// Keeps values in memory, for stores that should not persist anything.
@MainActor
public final class InMemoryKeyValueStore: KeyValueStoring {
    private var values: [String: Any] = [:]

    public init() {}

    public func object(forKey key: String) -> Any? {
        values[key]
    }

    public func string(forKey key: String) -> String? {
        values[key] as? String
    }

    public func bool(forKey key: String) -> Bool {
        values[key] as? Bool ?? false
    }

    public func set(_ value: Any?, forKey key: String) {
        values[key] = value
    }

    public func removeObject(forKey key: String) {
        values[key] = nil
    }
}
