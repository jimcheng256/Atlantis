import Foundation

/// Logs the name of a preferences suite a test creates. Removing a suite's
/// contents leaves an empty file in ~/Library/Preferences, and the smoke runner
/// uses these names to remove it.
func logTemporaryDefaults(_ suite: String) {
    NSLog("Atlantis test preferences: %@", suite)
}

/// Passes `body` an empty preferences suite, and clears it afterwards.
func withTemporaryDefaults<Result>(_ body: (UserDefaults) throws -> Result) rethrows -> Result {
    let suite = UUID().uuidString
    logTemporaryDefaults(suite)
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    return try body(defaults)
}
