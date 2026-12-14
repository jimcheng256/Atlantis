# Atlantis

Atlantis is a MUD/MUSH client for macOS, originally built by Rachel Blackman and
released as open source at [OpenAtlantis/Atlantis](https://github.com/OpenAtlantis/Atlantis).

This fork is an independent work-in-progress containing a number of updates
built on top of the original Objective-C codebase to run on current macOS
versions, add some desired new features and bug fixes, and investigate a
migration to Swift and SwiftUI. Much of this work was done with assistance
from LLM coding models.

This version is not production-ready. It is shared in source-only form for
testing and development, and is intended for developers. If you are looking
for a stable release of Atlantis for gameplay, download the latest release
from the [Atlantis downloads page](https://riverdark.net/atlantis/downloads/).

Automatic updates are disabled in this fork. Builds do not check the original
Atlantis update feed, and there is no packaged release to update to. To get
changes, pull and build from source.

## Major changes in this fork

- **Platform:** The app targets macOS 13.5 (Ventura) or later and has been
  modernized to build as a Universal Binary supporting both Intel and Apple
  Silicon. The hosted tests require macOS 14, and the minimum required version
  is planned to migrate to macOS 14 (Sonoma).

- **Notifications:** Notification Center replaces the deprecated Growl
  integration. Existing Growl event actions are converted when loaded.

- **JavaScript scripting:** A new JavaScriptCore-based scripting engine runs
  `.js` files from `~/Library/Atlantis/Scripts`. It supports the Web API
  `setTimeout` and `setInterval` timers and the old Atlantis script bridging
  API. Enable it in **Preferences → General → Experimental**.

- **Terminal and protocol support:**
  - Improved ANSI handling and Truecolor support.
  - Added MTTS terminal-type negotiation.
  - UTF-8 is now the default server encoding.

- **Interface:**
  - Resizing a window no longer pauses when the output has long scrollback.
  - Spawn views and preference panes now use Swift and SwiftUI.
  - Atlantis now asks for confirmation before removing events, conditions,
    actions, highlights, and variables to reduce accidental data loss.
  - Dock badges use native handling instead of third-party libraries.

- **Profiles:** A `--profile-directory` launch flag allows worlds, logs, and
  preferences to be loaded from a specified directory rather than the default.

- **Modernization:** Atlantis now builds with zero compiler warnings of its
  own. The original version had over 600 when built with current Xcode.
  Lemuria still reports its own warnings, and is planned for replacement.

- **Cleanup:** Unused source, nibs, and assets have been removed.

See `Changelog.txt` for the original release history and `git log` for a more
detailed change history of this fork.

## Checking out

Atlantis uses the Lemuria windowing toolkit and expects to find it in a
sibling directory. Clone both repositories into the same parent directory:

```sh
git clone https://github.com/jimcheng256/Atlantis.git
git clone https://github.com/jimcheng256/Lemuria.git
```

The Xcode project refers to Lemuria at `../Lemuria/Lemuria.xcodeproj`, so
both repositories must sit side by side.

## Building

You need macOS with a full Xcode installation. The Command Line Tools alone
are not enough. Open `Atlantis.xcodeproj` and build the shared **Atlantis**
scheme. This project is currently built with Xcode 26.6, but newer versions
should work.

The project doesn't currently set a development team. Builds are signed ad hoc
for local use. To distribute a build, choose your own team. Code signing can be
disabled for command-line builds with the following command. If
`xcode-select -p` shows the Command Line Tools, run
`export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` first.

```sh
xcodebuild -project Atlantis.xcodeproj -scheme Atlantis -configuration Debug \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

## Testing

To run the hosted XCTest suite in `Tests/AtlantisTests`, replace `build` with
`test` in the command above. The `Tests/` directory also has a smoke-test
runner and standalone regression tests for the changes made while resolving
compiler warnings. See [Testing Atlantis](Documentation/Testing.md) for
details.

## Contributing

Commits in this fork follow the
[Conventional Commits](https://www.conventionalcommits.org/) style
(`type(scope): summary`), per the original project.

This is currently a hobby project worked on as time permits. Pull requests
and bug reports are welcome, but reviews and replies may be slow. You will
likely have better luck asking on the Atlantis Discord server.

## Agents

Instructions for AI coding agents are in [AGENTS.md](AGENTS.md).

## Development documentation

`Documentation/` has notes on specific features and work in progress:

- [JavaScript scripting](Documentation/JavaScriptScripting.md)
- [Notifications](Documentation/AtlantisNotifications.md)
- [Profile directories](Documentation/AtlantisProfiles.md)
- [Preferences](Documentation/AtlantisPreferences.md)
- [Spawn views](Documentation/RDAtlantisSpawn.md)
- [AML markup reference](Documentation/Developers/AML.md)
- [Lemuria migration plan](Documentation/LemuriaMigrationPlan.md) and the
  [layout prototype](Prototypes/LayoutSpike/LayoutPrototypePlan.md)
- [Proposed event model](Documentation/ProposedEventModel.md) and the
  [session prototype plan](Prototypes/SessionSpike/SessionPrototypePlan.md)
- [Warning resolution workplan](Documentation/WarningResolutionWorkplan.md)
  (complete) and its [archive](Documentation/WarningResolutionArchive.md)
- [Testing Atlantis](Documentation/Testing.md)
- [Open issues](https://github.com/jimcheng256/Atlantis/issues) and
  [fixed bugs](Documentation/FixedBugs.md)
- [Engineering learnings](Documentation/EngineeringLearnings.md)
