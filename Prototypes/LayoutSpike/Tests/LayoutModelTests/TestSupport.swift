@testable import LayoutModel

/// Parses a path in a test. Test paths are literals, so a parse failure is a
/// mistake in the test.
func path(_ string: String) -> ViewPath {
    guard let path = ViewPath(string) else {
        preconditionFailure("Invalid test path \(string)")
    }
    return path
}

/// A real view whose ID is derived from its path.
func view(_ pathString: String, weight: Int = 0, live: Bool = false, id: String? = nil) -> ViewRecord {
    ViewRecord(id: ViewID(rawValue: id ?? "view:\(pathString)"), path: path(pathString), weight: weight, isLiveSelf: live)
}

extension WindowState {
    /// The tree in display order, one entry per node. Placeholders are marked
    /// with `*`, as in `*Avalon` above `Avalon:chat`.
    var outline: [String] {
        allNodes.map { ($0.isPlaceholder ? "*" : "") + $0.path.rawValue }
    }
}

extension LayoutStore {
    /// The outline of a window, or an empty list if it has no state.
    func outline(_ windowID: WindowID = .main) -> [String] {
        window(windowID)?.outline ?? []
    }
}

extension Array where Element == LayoutEvent {
    /// The events with generated placeholder IDs replaced by `placeholder`, so
    /// tests do not depend on the numbering.
    var normalized: [LayoutEvent] {
        map { event in
            func clean(_ id: ViewID) -> ViewID {
                id.rawValue.hasPrefix(LayoutStore.placeholderIDPrefix) ? "placeholder" : id
            }
            switch event {
            case .nodeInserted(let window, let id, let path, let kind):
                return .nodeInserted(window, clean(id), path, kind)
            case .placeholderReplaced(let window, let placeholder, let view, let path):
                return .placeholderReplaced(window, placeholder: clean(placeholder), view: view, path)
            case .nodeRemoved(let window, let id, let path):
                return .nodeRemoved(window, clean(id), path)
            default:
                return event
            }
        }
    }
}

extension LayoutEvent {
    /// Whether the store derives this event after each command: selection,
    /// titles, focus, activity, and key window requests.
    var isDerived: Bool {
        switch self {
        case .selectionChanged, .titleChanged, .viewFocused, .viewUnfocused, .keyWindowRequested,
            .activityCountChanged, .activityStarted, .activityCleared:
            return true
        default:
            return false
        }
    }
}

extension Array where Element == LayoutEvent {
    /// The events without derived ones. Tests of tree structure compare these.
    var structural: [LayoutEvent] {
        filter { !$0.isDerived }
    }

    /// Only the derived events.
    var derived: [LayoutEvent] {
        filter(\.isDerived)
    }

    /// Only the remembered-mapping changes (A6).
    var mappingChanges: [LayoutEvent] {
        filter { if case .rememberedWindowChanged = $0 { true } else { false } }
    }
}
