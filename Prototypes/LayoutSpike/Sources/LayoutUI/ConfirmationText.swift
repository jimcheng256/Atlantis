import Foundation
import LayoutModel

/// The wording for a close confirmation (V1, W6), shared by every place
/// that asks.
public struct ConfirmationText: Hashable, Sendable {
    public let message: String
    public let informativeText: String?
    public let confirmTitle: String

    /// Lemuria's wording for `confirmation`.
    ///
    /// - Parameter viewInformation: The host's explanation of what closing a
    ///   real view does, as Lemuria's `closeInfoString` supplies. Placeholders
    ///   always use Lemuria's generic explanation.
    @MainActor
    public init(for confirmation: LayoutConfirmation, in store: LayoutStore, viewInformation: (ViewRecord) -> String?) {
        confirmTitle = String(localized: "Close")
        switch confirmation {
        case .closeView(let id):
            message = String(localized: "Do you really want to close this view?")
            if let node = store.node(withID: id), node.isPlaceholder {
                informativeText = String(localized: "Closing this view will close all views beneath it.")
            } else {
                informativeText = store.record(for: id).flatMap(viewInformation)
            }
        case .closeWindow:
            message = String(localized: "Do you really want to close this window?")
            informativeText = String(localized: "Closing a window will close all the views within it.")
        }
    }
}
