/// How new views are grouped into windows, stored in
/// `lemuria.window.behavior`. The raw values are Lemuria's.
public enum GroupingPolicy: String, CaseIterable, Hashable, Sendable {
    /// Automatically group views with their ancestors (A4).
    case automatic = "default"
    /// Open every view in `lemuria_main` (A2).
    case contained
    /// Open every view in its own window (A3).
    case scattered
}

/// How a container window presents its views, stored in
/// `lemuria.display.style`. The raw values are Lemuria's.
public enum DisplayStyle: String, CaseIterable, Hashable, Sendable {
    case source
    case tabbed
    case outline
}
