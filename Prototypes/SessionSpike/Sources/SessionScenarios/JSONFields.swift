import Foundation

/// A mistake in a scenario file, and where it is.
public struct ScenarioError: Error, CustomStringConvertible {
    public let description: String

    init(_ path: String, _ message: String) {
        description = path.isEmpty ? message : "\(path): \(message)"
    }
}

/// A JSON value that knows where it came from.
struct JSONValue {
    let value: Any
    let path: String

    var isNull: Bool { value is NSNull }
    var isText: Bool { value is String }
    var isList: Bool { value is [Any] }

    func fail(_ message: String) -> ScenarioError { ScenarioError(path, message) }

    func text() throws -> String {
        guard let text = value as? String else { throw fail("expected text") }
        return text
    }

    func number() throws -> Double {
        guard let number = value as? NSNumber, !isBoolean(number) else { throw fail("expected a number") }
        return number.doubleValue
    }

    func flag() throws -> Bool {
        guard let number = value as? NSNumber, isBoolean(number) else { throw fail("expected true or false") }
        return number.boolValue
    }

    private func isBoolean(_ number: NSNumber) -> Bool { CFGetTypeID(number) == CFBooleanGetTypeID() }

    func list() throws -> [JSONValue] {
        guard let list = value as? [Any] else { throw fail("expected a list") }
        return list.enumerated().map { JSONValue(value: $1, path: "\(path)[\($0)]") }
    }

    /// Reads an object. Any key that `body` doesn't ask for is an error, so a
    /// misspelled one can't be ignored.
    func object<Result>(_ body: (JSONFields) throws -> Result) throws -> Result {
        guard let object = value as? [String: Any] else { throw fail("expected an object") }
        let fields = JSONFields(object: object, path: path)
        let result = try body(fields)
        if let unknown = object.keys.sorted().first(where: { !fields.used.contains($0) }) {
            throw ScenarioError(fields.path(of: unknown), "unknown key")
        }
        return result
    }

    /// Reads an object with names that the author chose.
    func dictionary<Result>(_ body: (JSONValue) throws -> Result) throws -> [String: Result] {
        guard let object = value as? [String: Any] else { throw fail("expected an object") }
        let fields = JSONFields(object: object, path: path)
        return try Dictionary(uniqueKeysWithValues: object.keys.map { ($0, try body(fields.required($0))) })
    }

    func choice<Choice>(_ choices: KeyValuePairs<String, Choice>) throws -> Choice {
        let text = try text()
        guard let match = choices.first(where: { $0.key == text }) else {
            throw fail("\"\(text)\" isn't one of \(choices.map(\.key).joined(separator: ", "))")
        }
        return match.value
    }
}

final class JSONFields {
    private let object: [String: Any]
    private let path: String
    private(set) var used: Set<String> = []

    init(object: [String: Any], path: String) {
        self.object = object
        self.path = path
    }

    func path(of key: String) -> String { path.isEmpty ? key : "\(path).\(key)" }

    subscript(key: String) -> JSONValue? {
        used.insert(key)
        return object[key].map { JSONValue(value: $0, path: path(of: key)) }
    }

    func required(_ key: String) throws -> JSONValue {
        guard let value = self[key] else { throw ScenarioError(path(of: key), "missing") }
        return value
    }

    /// The one key that says what kind of object this is.
    func kind(_ kinds: String...) throws -> (String, JSONValue) {
        guard let kind = kinds.first(where: { object[$0] != nil }) else {
            throw ScenarioError(path, "expected one of \(kinds.joined(separator: ", "))")
        }
        return (kind, try required(kind))
    }
}
