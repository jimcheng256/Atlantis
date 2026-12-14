# SessionSpike

A standalone prototype of how a session could handle incoming text:
finishing lines, running rules on them, recording the result, and showing it
in spawns and logs. The plan, behavior rules, stage status and findings are
in [SessionPrototypePlan.md](SessionPrototypePlan.md).

This is a proof of concept, not production code. It isn't part of
`Atlantis.xcodeproj` and doesn't link Atlantis or Lemuria.

## Requirements

- macOS 13 or later.
- Full Xcode. Swift Testing doesn't load under the Command Line Tools. Xcode's
  Swift 6.3.3 was used for stage 0.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

## Build and test

From this directory:

```sh
swift build --explicit-target-dependency-import-check error
swift test
```

The option makes importing a target that isn't a declared dependency an
error. Without it, SwiftPM can accept such an import.

## Layout

| Target | Contents |
| --- | --- |
| `SessionTypes` | Types that the parts share, and nothing else |
| `LineIntake` | Bytes to finished lines, and the prompt check |
| `RuleEngine` | Rules, conditions, variables and plans |
| `SessionJournal` | Entries, filters, cursors and readers |
| `SessionCore` | The session, which connects the other parts |
| `SessionSpike` | Executable: the scenario runner |
