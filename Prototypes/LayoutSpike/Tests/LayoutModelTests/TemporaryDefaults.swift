import Foundation
@testable import LayoutModel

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

/// Generates predictable IDs for windows created by moves.
@MainActor
final class WindowIDSequence {
    private var next = 1

    func make() -> WindowID {
        defer { next += 1 }
        return WindowID(rawValue: "lemuria_window:test-\(next)")
    }
}
