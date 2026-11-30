import AppKit
import Foundation
import LayoutModel

/// A window ID unique to one test, so autosaved state never collides.
func uniqueWindowID() -> WindowID {
    WindowID(rawValue: "test-\(UUID().uuidString)")
}

/// Removes the autosave state AppKit writes to the standard defaults for a
/// window ID. AppKit always uses the standard defaults for this state, so tests
/// clean it up instead of using a temporary suite.
func removeAutosaveState(for windowID: WindowID) {
    let defaults = UserDefaults.standard
    defaults.removeObject(forKey: "NSWindow Frame \(windowID.rawValue)")
    defaults.removeObject(forKey: "NSToolbar Configuration \(windowID.rawValue)")
}
