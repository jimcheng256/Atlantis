import SessionTypes

/// An event in the style of the current engine: it runs once for each spawn a
/// line goes to, and edits that spawn's copy in place.
public struct PerSpawnEvent: Sendable {
    public enum Action: Sendable {
        /// Replaces the first match.
        case replace(with: String)
        case color(Highlight)
        case hide
        case send(StyledText)
    }

    /// Nil means every spawn.
    public let spawn: SpawnPath?
    public let pattern: Pattern
    public let action: Action

    public init(spawn: SpawnPath?, matching pattern: Pattern, _ action: Action) {
        self.spawn = spawn
        self.pattern = pattern
        self.action = action
    }
}

public struct PerSpawnState: Equatable, Sendable {
    /// How many times an event's action has run.
    public internal(set) var runs = 0

    public init() {}
}

/// Shows that the session, journal, spawns and logs work with an engine that
/// decides differently. It isn't a model of everything the current one does.
public struct PerSpawnEngine: SessionEventEngine {
    private let events: [PerSpawnEvent]

    public init(events: [PerSpawnEvent]) {
        self.events = events
    }

    public func process(
        _ line: ReceivedLine, destinations: [SpawnPath], context: Conditions, state: inout PerSpawnState
    ) -> (plan: LinePlan, trace: Void) {
        var plan = LinePlan()
        for spawn in destinations {
            var text = line.text
            var options = DeliveryOptions()
            for event in events where event.spawn == nil || event.spawn == spawn {
                guard let match = event.pattern.firstMatch(in: text.string) else { continue }
                state.runs += 1
                switch event.action {
                case .replace(let replacement):
                    text = text[text.string.startIndex..<match.range.lowerBound] + StyledText(replacement)
                        + text[match.range.upperBound..<text.string.endIndex]
                case .color(let highlight): text = text.coloring(match.range, highlight)
                case .hide: options.show = false
                case .send(let command): plan.commands.append(.send(command))
                }
            }
            plan.deliveries.append(Delivery(spawn: spawn, text: text == line.text ? nil : text, options: options))
        }
        return (plan, ())
    }

    public func handle(
        _ event: SessionEvent, context: Conditions, state: inout PerSpawnState
    ) -> (plan: EventPlan, trace: Void) {
        (EventPlan(), ())
    }
}
