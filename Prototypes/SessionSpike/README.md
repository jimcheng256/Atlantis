# SessionSpike

A standalone prototype of how a session could handle incoming text:
finishing lines, running rules on them, recording the result, and showing it
in spawns and logs. The plan, behavior rules, stage status and findings are
in [SessionPrototypePlan.md](SessionPrototypePlan.md). Every stage is done.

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

## Run a scenario

```sh
swift run SessionSpike Scenarios/pages.json
swift run SessionSpike Scenarios/pages.json --trace
```

It prints the text of each spawn and log, what was sent, and notifications.
`--trace` first prints what every rule did, with the text each step read and
produced. The exit code is 1 if the result differs from what the file expects,
and 2 if the file can't be run. Either is explained on standard error.

A scenario is a JSON object. Every key is optional, and an unknown one is an
error.

| Key | Contents |
| --- | --- |
| `about` | What it shows |
| `mainSpawn`, `spawns` | The main spawn's path, and others as `{"path", "patterns"}` |
| `localEcho`, `showsUnfinishedText` | Both start as `true` |
| `promptCheck` | `{"pattern"}` or `{"function": "adventure"}` |
| `logs` | By name: `{"spawn", "text": "received" or "presented", "write": {…}}`. Without `spawn`, it's a world log. The default is one world log, `World` |
| `variables` | Session variables by name, with a starting value or `null` |
| `rules` | `{"name", "enabled", "when", "if", "onlyIf", "atMostEvery", "then"}` |
| `inputs` | What happens, in order. `at` is in seconds |
| `expect` | `{"spawns", "logs", "sent", "notifications"}`, as lists of text. Anything left out is expected to be empty |

| Part | Forms |
| --- | --- |
| Pattern | `"template"` for the whole line, `{"template", "part": true}`, or `{"regex"}`. The last two take `"ignoreCase"` |
| `when` | A list of `line`, `prompt` and `partial`, or `"connected"`, `"disconnected"`, `{"timer"}` |
| `if` | `{"matches", "text"}`, `{"isSet"}`, `{"notSet"}` |
| `onlyIf` | `{"focused"}`, `{"notFocused"}`, `{"appIsActive"}`, `{"idleAtLeast"}`, `{"connected"}` |
| `then` | `{"set", "to"}`, `{"show"}`, `{"send"}`, `{"write", "to"}`, `{"notify"}`, `{"addDestination"}`, `{"removeDestination"}`, `{"options", "for"}`, `{"gag": true}` |
| Text in a step | `"template"`, `{"copy"}`, `{"replace", "in", "with"}`, `{"highlight", "in", "capture", "foreground", "background"}`, `{"call": "uppercase", "of"}` |
| Input | `{"read", "mark"}`, `{"type", "private"}`, `{"send", "private"}`, `{"status"}`, `{"timer"}`, `{"connect"}`, `{"disconnect"}`, `{"localEcho"}`, `{"conditions"}` |

`"line"` names the received line. Any other name is a variable, and
`session.` at the start makes it a session variable. A read is a list of
text, or `{"bytes": "C3 A9"}` to divide a character.

## Layout

| Target | Contents |
| --- | --- |
| `SessionTypes` | Types that the parts share, and nothing else |
| `LineIntake` | Bytes to finished lines, and the prompt check |
| `RuleEngine` | Rules, conditions, variables and plans |
| `SessionJournal` | Entries, filters, cursors and readers |
| `SessionCore` | The session, which connects the other parts |
| `PerSpawnEngine` | Experiment: an engine that runs once for each spawn |
| `JournalBlocks` | Experiment: lines from the journal grouped into blocks |
| `SessionScenarios` | The scenario format, its runner, and a made-up game's prompts |
| `SessionSpike` | Executable: prints a scenario's result |
