import Foundation

/// The prototype's defaults domain.
///
/// The executable has no bundle identifier, so its standard defaults domain is
/// also named after the process. The layout state the prototype saves, and
/// AppKit's toolbar configurations, land in the same domain.
///
/// `UserDefaults` is not `Sendable`, so the shared instance is main-actor
/// isolated with the rest of the UI.
@MainActor
enum SpikeDefaults {
    static let domainName = "LayoutSpike"

    static let shared = UserDefaults(suiteName: domainName) ?? .standard

    /// Removes everything the prototype has saved in its domain.
    static func reset() {
        shared.removePersistentDomain(forName: domainName)
    }
}
