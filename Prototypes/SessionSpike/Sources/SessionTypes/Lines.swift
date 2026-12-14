import Foundation

/// An entry's place in the session. Increases by one and is never reused.
public struct LineID: Hashable, Comparable, Sendable {
    public let rawValue: UInt64

    public init(rawValue: UInt64) {
        self.rawValue = rawValue
    }

    public static func < (left: LineID, right: LineID) -> Bool {
        left.rawValue < right.rawValue
    }
}

public struct SpawnPath: Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        rawValue = value
    }
}

public enum Ending: String, Hashable, Sendable {
    case newline, prompt, inputSent, disconnected
}

/// What the server sent. Nothing changes it.
public struct ReceivedLine: Equatable, Sendable {
    public let id: LineID
    /// When its first byte arrived, not when it finished.
    public let arrival: Date
    public let text: StyledText
    public let ending: Ending

    public init(id: LineID, arrival: Date, text: StyledText, ending: Ending) {
        self.id = id
        self.arrival = arrival
        self.text = text
        self.ending = ending
    }
}

public struct DeliveryOptions: Hashable, Sendable {
    public var show: Bool
    public var log: Bool
    public var activity: Bool

    public init(show: Bool = true, log: Bool = true, activity: Bool = true) {
        self.show = show
        self.log = log
        self.activity = activity
    }
}

public struct Delivery: Equatable, Sendable {
    public var spawn: SpawnPath
    /// Nil means the line's presented text.
    public var text: StyledText?
    public var options: DeliveryOptions

    public init(spawn: SpawnPath, text: StyledText? = nil, options: DeliveryOptions = .init()) {
        self.spawn = spawn
        self.text = text
        self.options = options
    }
}
