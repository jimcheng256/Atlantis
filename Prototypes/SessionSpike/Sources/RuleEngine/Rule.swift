import SessionTypes

/// Text that a condition or a step reads.
public enum TextSource: Hashable, Sendable {
    /// The line as received, whatever rules have shown instead.
    case line
}

public enum Condition: Equatable, Sendable {
    case matches(TextSource, Pattern)
}

/// How a step produces text.
public enum TextExpression: Equatable, Sendable {
    /// The same text with every match colored, or only one capture of each.
    case highlighting(TextSource, Pattern, capture: String?, Highlight)
}

public enum Step: Equatable, Sendable {
    /// Writes all of what the line shows.
    case show(TextExpression)
}

public struct Rule: Equatable, Sendable {
    /// Identifies the rule in its list.
    public var name: String
    public var isEnabled: Bool
    public var conditions: [Condition]
    public var steps: [Step]

    public init(name: String, isEnabled: Bool = true, conditions: [Condition] = [], steps: [Step] = []) {
        self.name = name
        self.isEnabled = isEnabled
        self.conditions = conditions
        self.steps = steps
    }
}
