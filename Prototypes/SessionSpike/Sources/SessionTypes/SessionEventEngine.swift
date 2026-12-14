import Foundation

/// What rules can ask about. Passed in, so that an engine reads nothing else.
public struct Conditions: Equatable, Sendable {
    public var time: Date
    public var focusedSpawn: SpawnPath?
    public var isAppActive: Bool
    public var idleTime: TimeInterval
    public var isConnected: Bool

    public init(
        time: Date, focusedSpawn: SpawnPath? = nil, isAppActive: Bool = true,
        idleTime: TimeInterval = 0, isConnected: Bool = true
    ) {
        self.time = time
        self.focusedSpawn = focusedSpawn
        self.isAppActive = isAppActive
        self.idleTime = idleTime
        self.isConnected = isConnected
    }
}

/// Something that happened without a line.
public enum SessionEvent: Hashable, Sendable {
    case timer(String)
    case connected
    case disconnected
}

/// Something for the session to do outside the line. An engine only returns
/// these.
public enum Command: Equatable, Sendable {
    case send(StyledText)
    case write(StyledText, to: SpawnPath)
    case notify(StyledText)
}

/// What an engine decided about a line.
public struct LinePlan: Equatable, Sendable {
    /// Nil means the received text.
    public var presented: StyledText?
    public var deliveries: [Delivery]
    public var commands: [Command]

    public init(presented: StyledText? = nil, deliveries: [Delivery] = [], commands: [Command] = []) {
        self.presented = presented
        self.deliveries = deliveries
        self.commands = commands
    }
}

/// What an engine decided about an event that has no line.
public struct EventPlan: Equatable, Sendable {
    public var commands: [Command]

    public init(commands: [Command] = []) {
        self.commands = commands
    }
}

public protocol SessionEventEngine: Sendable {
    associatedtype State: Sendable

    func process(
        _ line: ReceivedLine, destinations: [SpawnPath], context: Conditions, state: inout State
    ) -> LinePlan

    func handle(_ event: SessionEvent, context: Conditions, state: inout State) -> EventPlan
}
