# LayoutSpike

A standalone prototype of a replacement for Lemuria's Nested View System.
The plan, behavior rules, and stage status are in
[Documentation/LayoutPrototypePlan.md](../../Documentation/LayoutPrototypePlan.md).

This is a proof of concept. It tests whether Lemuria's core behaviors can
feasibly be reproduced with Swift, AppKit, and SwiftUI. It is not
production code, and for now its tests do not cover light mode, dark
mode, or increased contrast.

This package is intentionally not part of `Atlantis.xcodeproj` and does not
link Lemuria or Atlantis.

## Requirements

- macOS 13 or later.
- Full Xcode. Swift Testing does not load under the Command Line Tools
  (`no such module 'Testing'`), so run the commands below with Xcode's
  toolchain. Xcode 26.6 with Swift 6.3.3 was used for stage 0.

If `xcode-select -p` points at `/Library/Developer/CommandLineTools`, either
switch it with `sudo xcode-select -s /Applications/Xcode.app` or prefix each
command with `DEVELOPER_DIR`, which affects only that command:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

## Build, run, and test

From this directory:

```sh
swift build
swift run LayoutSpike
swift test
```

You can also open `Package.swift` in Xcode and use the `LayoutSpike` scheme.

## Layout

| Target | Contents |
| --- | --- |
| `LayoutModel` | The layout model. Foundation only, with no AppKit or SwiftUI imports. |
| `LayoutUI` | The AppKit window layer: container windows and layout commands. |
| `LayoutSpike` | The executable: app delegate, session, main menu, mock toolbar, mock content, and the control panel. |
| `AtlantisStandIn` | Objective-C stand-ins for Atlantis: protocols shaped like Lemuria's, a spawn whose view is an `NSView` subclass with state, and a client that calls the manager as Atlantis does. It does not import Swift. |
| `LayoutBridge` | The Objective-C bridge: `RDNestedViewManager` over the store and window layer. The only `@objc` code in the package. |
| `LayoutModelTests` | Model tests. |
| `LayoutUITests` | Tests that create real windows and view controllers. They import `LayoutSpike` with `@testable` to reach the mocks. |

All tests use Swift Testing. UI tests run on the main actor and need a
logged-in GUI session.

## Saved state

The executable has no bundle identifier, so its standard defaults domain is
`LayoutSpike`. Layout state, toolbar configurations, and prototype
preferences are all saved there. To inspect or clear them:

```sh
defaults read LayoutSpike
defaults delete LayoutSpike
```

The control panel's **Reset Defaults** button clears the same domain.

Tests never write to the `LayoutSpike` domain. Each test that needs
`UserDefaults` gets its own suite named with an absolute path in
`$TMPDIR/LayoutSpikeTests`, because the preferences daemon writes an
emptied suite to disk seconds after removal, which would otherwise leave
files in `~/Library/Preferences`. Each run deletes suites there that are
more than ten minutes old.

The prototype saves its layout state itself, synchronously, through
`LayoutDefaults`, instead of using AppKit's autosave. See
`Sources/LayoutUI/LayoutPersistence.swift` and the plan's Persisting
layout state section. UI tests give it in-memory defaults, so only the
host's toolbar configuration reaches the test process's standard
defaults, and tests remove it by window ID.

## Control panel

The control panel stands in for Atlantis. Use it to open worlds and
views, send output, run random traffic, change the layout preferences,
and watch the store in the inspector and event log. Container windows
open and close as the store creates and closes windows.

**Open Sample Views** in the Views section opens two worlds with some
spawns. To open them at launch:

```sh
swift run LayoutSpike -openSampleViews YES
```

**Simulate Relaunch**, in the Views section's Relaunch group, closes every
window as quitting would, keeps each view's content, and reopens the same
views in the order they were first opened. Windows, frames, sidebars, and
expanded rows then come only from the saved defaults.

**Import Lemuria Layout** reads an export of Atlantis's defaults, replaces
the `lemuria.*` and `layout.*` keys in the `LayoutSpike` domain with
Lemuria's layout state, and relaunches. It only reads the export, and it
keeps the control panel's and toolbars' own state. Skipped keys are listed
in the event log. To export Atlantis's defaults and import them at launch:

```sh
defaults export net.riverdark.Atlantis /path/to/atlantis.plist
swift run LayoutSpike -openSampleViews YES -importLemuriaLayout /path/to/atlantis.plist
```

`-nativeTabbing YES` runs stage 9's experiment, which shows each view in
its own window, with each layout window as a native tab group. The Window
menu then has the system's tab commands. `-startTraffic <lines per second>`
starts random traffic at launch.

```sh
swift run LayoutSpike -openSampleViews YES -nativeTabbing YES -startTraffic 5
```

Back up the `LayoutSpike` domain first if you want to keep its layout:
`defaults export LayoutSpike /path/to/backup.plist`, then
`defaults delete LayoutSpike` and `defaults import LayoutSpike
/path/to/backup.plist` afterward.
