import Foundation
import SessionTypes

/// A named value. Its lifetime is part of its name: `cleaned` lasts for the
/// event, and `session.hp` for the session.
public struct Variable: Hashable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible {
    public enum Lifetime: Sendable {
        case event, session
    }

    public let lifetime: Lifetime
    public let name: String

    public init(_ description: String) {
        let prefix = "session."
        lifetime = description.hasPrefix(prefix) ? .session : .event
        name = lifetime == .session ? String(description.dropFirst(prefix.count)) : description
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    public var description: String { lifetime == .session ? "session." + name : name }
}

/// Text that a condition or a step reads.
public enum TextSource: Hashable, Sendable, CustomStringConvertible {
    /// The line as received, whatever rules have shown instead.
    case line
    case variable(Variable)

    public var description: String {
        switch self {
        case .line: "line"
        case .variable(let variable): variable.description
        }
    }
}

/// Fixed text with `{name}` placeholders. A name is a capture if the rule has
/// one, and otherwise a variable.
public struct TextTemplate: Hashable, Sendable, ExpressibleByStringLiteral {
    public let source: String
    let parts: [TemplatePart]

    public init(_ source: String) {
        self.source = source
        parts = TemplatePart.parse(source)
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    var names: [String] {
        parts.compactMap { if case .placeholder(let name) = $0 { name } else { nil } }
    }
}

public enum TextKind: String, CaseIterable, Sendable {
    case line, prompt
    /// Text closed by input or a disconnection.
    case partial

    init(_ ending: Ending) {
        self = switch ending {
        case .newline: .line
        case .prompt: .prompt
        case .inputSent, .disconnected: .partial
        }
    }
}

public enum Trigger: Equatable, Sendable {
    case text(Set<TextKind>)
    case event(SessionEvent)
}

public enum Condition: Equatable, Sendable {
    case matches(TextSource, Pattern)
    case isSet(Variable)
    case isNotSet(Variable)
}

public enum Guard: Equatable, Sendable {
    case focused(SpawnPath)
    case notFocused(SpawnPath)
    case appIsActive(Bool)
    case idleAtLeast(TimeInterval)
    case connected(Bool)

    func holds(in conditions: Conditions) -> Bool {
        switch self {
        case .focused(let spawn): conditions.focusedSpawn == spawn
        case .notFocused(let spawn): conditions.focusedSpawn != spawn
        case .appIsActive(let isActive): conditions.isAppActive == isActive
        case .idleAtLeast(let time): conditions.idleTime >= time
        case .connected(let isConnected): conditions.isConnected == isConnected
        }
    }
}

/// How a step produces text. Never changes what it reads.
public enum TextExpression: Equatable, Sendable {
    case copy(TextSource)
    case template(TextTemplate)
    /// The text with every match replaced. A placeholder can name one of the
    /// match's own captures.
    case replacing(TextSource, Pattern, with: TextTemplate)
    /// The text with every match colored, or only one capture of each.
    case highlighting(TextSource, Pattern, capture: String?, Highlight)
    case function(String, TextSource)
}

/// The options to change. Those left nil stay as they were.
public struct OptionsChange: Equatable, Sendable {
    public var show: Bool?
    public var log: Bool?
    public var activity: Bool?

    public init(show: Bool? = nil, log: Bool? = nil, activity: Bool? = nil) {
        self.show = show
        self.log = log
        self.activity = activity
    }
}

public enum DestinationScope: Equatable, Sendable {
    /// Every destination the line has at this step.
    case all
    case spawn(SpawnPath)
}

public enum Step: Equatable, Sendable {
    case set(Variable, TextExpression)
    /// Writes all of what the line shows.
    case show(TextExpression)
    case addDestination(SpawnPath)
    case removeDestination(SpawnPath)
    case setOptions(DestinationScope, OptionsChange)
    case send(TextExpression)
    case write(TextExpression, to: SpawnPath)
    case notify(TextExpression)

    /// Hides the line everywhere.
    public static let gag = Step.setOptions(.all, OptionsChange(show: false))
}

public struct Rule: Equatable, Sendable {
    /// Identifies the rule in its list.
    public var name: String
    public var isEnabled: Bool
    public var when: Trigger
    public var conditions: [Condition]
    public var onlyIf: [Guard]
    /// The least time between two runs.
    public var limit: TimeInterval?
    public var steps: [Step]

    public init(
        name: String, isEnabled: Bool = true, when: Trigger = .text([.line]), conditions: [Condition] = [],
        onlyIf: [Guard] = [], limit: TimeInterval? = nil, steps: [Step] = []
    ) {
        self.name = name
        self.isEnabled = isEnabled
        self.when = when
        self.conditions = conditions
        self.onlyIf = onlyIf
        self.limit = limit
        self.steps = steps
    }
}
