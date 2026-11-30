import LayoutModel

/// Short descriptions of store events for the event log.
enum EventDescription {
    static func text(for event: LayoutEvent) -> String {
        switch event {
        case .viewPlaced(let id, let window, let reason):
            "Placed \(id) in \(window): \(text(for: reason))"
        case .windowCreated(let window):
            "Created window \(window)"
        case .nodeInserted(let window, _, let path, let kind):
            "Inserted \(kind == .placeholder ? "placeholder " : "")\(path) in \(window)"
        case .placeholderReplaced(let window, _, _, let path):
            "Replaced placeholder \(path) in \(window)"
        case .nodeRemoved(let window, _, let path):
            "Removed \(path) from \(window)"
        case .viewClosed(_, let path):
            "Closed \(path)"
        case .subtreeMoved(let id, let source, let target):
            "Moved \(id) from \(source) to \(target)"
        case .rememberedWindowChanged(let path, let window):
            window.map { "Remembered \(path) in \($0)" } ?? "Forgot the window for \(path)"
        case .viewUpdated(let window, let id):
            "Updated \(id) in \(window)"
        case .childrenReordered(let window, let parent):
            "Reordered \(parent?.rawValue ?? "top level") in \(window)"
        case .windowClosed(let window):
            "Closed window \(window)"
        case .selectionChanged(let window, let id):
            "Selected \(id?.rawValue ?? "nothing") in \(window)"
        case .titleChanged(let window, let title):
            "Titled \(window) “\(title)”"
        case .displayStyleChanged(let style):
            "Changed the display style to \(style.label)"
        case .viewListCollapsedChanged(let window, let collapsed):
            "\(collapsed ? "Hid" : "Showed") the view list in \(window)"
        case .keyWindowRequested(let window):
            "Asked for \(window) to become key"
        case .viewUnfocused(let id):
            "Unfocused \(id)"
        case .viewFocused(let id):
            "Focused \(id)"
        case .activityCountChanged(let id, let count):
            "Activity in \(id): \(count)"
        case .activityStarted(let id):
            "Activity started in \(id)"
        case .activityCleared(let id):
            "Activity cleared in \(id)"
        case .confirmationNeeded(.closeView(let id)):
            "Asked to confirm closing \(id)"
        case .confirmationNeeded(.closeWindow(let window)):
            "Asked to confirm closing window \(window)"
        case .rejected(let error):
            "Refused: \(text(for: error))"
        }
    }

    static func text(for error: LayoutError) -> String {
        switch error {
        case .duplicatePath(let path, _): "A view at \(path) is already open."
        case .duplicateID(let id): "A view with the ID \(id) already exists."
        case .unknownView(let id): "No view has the ID \(id)."
        case .unknownWindow(let window): "No window has the ID \(window)."
        case .notSelectable(let id): "\(id) is a placeholder and cannot be selected."
        }
    }

    private static func text(for reason: WindowAssignment.Reason) -> String {
        switch reason {
        case .rememberedMapping: "remembered window"
        case .contained: "contained policy"
        case .scattered: "scattered policy"
        case .openAncestor(let path): "open ancestor \(path)"
        case .rememberedAncestor(let path): "remembered ancestor \(path)"
        case .mostViews: "window with the most views"
        case .fallback: "fallback"
        }
    }
}
