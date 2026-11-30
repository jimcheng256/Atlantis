import Foundation
@testable import LayoutModel

/// A `UserDefaults` suite that exists for one test and is removed when the
/// test's suite instance is deinitialized.
///
/// `removePersistentDomain(forName:)` clears the values but leaves an empty
/// plist in `~/Library/Preferences`, so the file is deleted too.
final class TemporaryDefaults {
    let suiteName = "LayoutSpikeTests.\(UUID().uuidString)"
    let userDefaults: UserDefaults

    init() {
        guard let userDefaults = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Could not create the temporary defaults suite \(suiteName).")
        }
        self.userDefaults = userDefaults
    }

    deinit {
        userDefaults.removePersistentDomain(forName: suiteName)
        let file = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Preferences/\(suiteName).plist")
        try? FileManager.default.removeItem(at: file)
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
