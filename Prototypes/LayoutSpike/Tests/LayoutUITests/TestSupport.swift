import AppKit
import Foundation
import LayoutModel
import LayoutUI

/// A window ID unique to one test, so autosaved state never collides.
func uniqueWindowID() -> WindowID {
    WindowID(rawValue: "test-\(UUID().uuidString)")
}

/// Removes the autosave state AppKit writes to the standard defaults for a
/// window ID. AppKit always uses the standard defaults for this state, so tests
/// clean it up instead of using a temporary suite.
@MainActor
func removeAutosaveState(for windowID: WindowID) {
    for key in AutosaveNames.defaultsKeys(for: windowID) {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

/// Lets AppKit finish deferred work, such as split view autosave and sheet
/// completion handlers.
@MainActor
func spinRunLoop(_ seconds: TimeInterval = 0.2) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
}

/// A `UserDefaults` suite that exists for one test, removed when the test's
/// suite instance is deinitialized.
///
/// The preferences daemon writes an emptied domain to disk a few seconds
/// later, even after the test process exits, so a suite in
/// `~/Library/Preferences` leaves an empty plist behind however the test
/// cleans up. Suite names that are absolute paths keep the file in the
/// per-user temporary directory instead, which the system cleans.
final class TemporaryDefaults {
    /// The folder for test suites. Its first use deletes suites left by
    /// runs that ended more than ten minutes ago.
    static let directory: URL = {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory.appending(path: "LayoutSpikeTests", directoryHint: .isDirectory)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let cutoff = Date.now.addingTimeInterval(-10 * 60)
        let files = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files {
            let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let modified, modified < cutoff {
                try? fileManager.removeItem(at: file)
            }
        }
        return directory
    }()

    let suiteName = TemporaryDefaults.directory.appending(path: UUID().uuidString).path(percentEncoded: false)
    let userDefaults: UserDefaults

    init() {
        guard let userDefaults = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Could not create the temporary defaults suite \(suiteName).")
        }
        self.userDefaults = userDefaults
    }

    deinit {
        userDefaults.removePersistentDomain(forName: suiteName)
    }
}

/// Parses a path in a test.
func path(_ string: String) -> ViewPath {
    guard let path = ViewPath(string) else {
        preconditionFailure("Invalid test path \(string)")
    }
    return path
}
