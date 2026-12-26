# Testing Atlantis

This document covers how Atlantis is tested and what to check before
committing a change. It replaces the instructions that were spread
across AGENTS.md, the completed
[warning resolution workplan](WarningResolutionWorkplan.md#automated-application-smoke-tests),
and feature documents.

Atlantis has three kinds of tests:

| Kind | Location | Use it for |
| --- | --- | --- |
| [Hosted XCTest suite](#hosted-xctest-suite) | `Tests/AtlantisTests` | Behavior in the running app: windows, panes, editors, spawns, world connections, persistence |
| [Smoke runner](#smoke-runner) | `Tests/Smoke/run.py` | The full hosted suite under a disposable app identity and profile, with a recorded capture |
| [Standalone regression tests](#standalone-regression-tests) | `Tests/WarningResolution` | Fast checks of production code fragments from the warning work, run without the app |

## Environment

- Use full Xcode. The Command Line Tools cannot run hosted tests. If
  `xcode-select -p` shows the Command Line Tools, export the developer
  directory in every shell that builds, tests or runs the smoke runner:

  ```sh
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
  ```

- When Xcode MCP is available, prefer it for routine builds and
  diagnostics. Use `XcodeListWindows` to find the Atlantis project, and
  check that the active scheme and destination match the check. Use
  `xcodebuild` when MCP is unavailable, or when the check needs explicit
  build settings or fresh Derived Data. Run hosted tests through the
  [smoke runner](#smoke-runner), not from Xcode or Xcode MCP.
- Use the shared `Atlantis` scheme with the Debug configuration. The app
  targets macOS 13.5, and the hosted tests target macOS 14.0.
- Run tests in the current macOS user session. Isolate them with hosted
  XCTest, temporary profiles and disposable fixtures. Do not switch
  accounts, create a test user or ask someone to sign in to another
  desktop.
- Keep build logs, captures and result bundles outside the checkout,
  under `/tmp` or `/private/tmp`, unless one is needed for reference.

## Hosted XCTest suite

The hosted tests run inside a real Atlantis app, so they can drive the
actual windows, preference panes, editors and spawns. Put new hosted
coverage in `Tests/AtlantisTests`, and add each new file to the
`AtlantisTests` target.

### Running

Run the tests through the [smoke runner](#summarized-runs):

```sh
python3 Tests/Smoke/check.py                                          # full suite
python3 Tests/Smoke/check.py --test EventSystemTests                  # one class
python3 Tests/Smoke/check.py --test WorldCollectionTests --test AMLParserTests
```

Atlantis refuses to host tests unless its data is isolated. Running the
tests from Xcode, or with a plain `xcodebuild test`, ends with "Early
unexpected exit, operation never finished bootstrapping", and the log
says "Refusing to run tests with the regular Atlantis worlds and
preferences." The hosted app loads worlds and preferences as it starts,
and closing a world saves it, so those runs used to add blank worlds and
window settings to the regular profile
([#101](https://github.com/jimcheng256/Atlantis/issues/101)).

`main` makes the check with `RDAtlantisCheckTestIsolation`, before any
world or preference is read. A test host needs `--profile-directory`, or
both a staged bundle identifier and its own home folder. Normal launches
are not affected.

To debug a test in Xcode, add `--profile-directory` and a path under
`/tmp` to the scheme's test arguments without committing the change.
Worlds and Atlantis preferences then use that profile, but window frames
and toolbar layouts still go to the regular preferences, because Xcode
runs the app under its regular bundle identifier.

### Fixtures and isolation

- **Persistence:** use temporary defaults suites and archive paths.
  Never read or write the regular Atlantis profile. Create a suite with
  `withTemporaryDefaults` from
  [`TemporaryDefaults.swift`](../Tests/AtlantisTests/TemporaryDefaults.swift).
  It logs the suite's name, so the smoke runner can remove the empty file
  macOS leaves in `~/Library/Preferences`.
- **Network:** [`LoopbackFixture`](../Tests/AtlantisTests/LoopbackFixture.swift)
  listens on 127.0.0.1, records bytes by connection, and can close a
  connection while continuing to accept reconnects. It can send delayed
  writes and respond to CONNECT with scripted headers, errors, or headers
  followed by world data in the same write. Run the live
  [connection characterization tests](../Tests/AtlantisTests/ConnectionCharacterizationTests.swift)
  through the smoke runner so the world and proxy preferences use a
  disposable profile. Never connect to a real world or proxy.
- **Filters:** for exhaustive cases, call a filter directly with one
  `NSMutableData` for each read, as `ANSIColorTests` does for the telnet
  filter. Real TCP reads are not guaranteed to split where the server's
  writes do.
- **Lifetimes:** check that objects are released by holding weak
  references and draining the relevant autorelease pool, then running
  the run loop briefly so AppKit finishes teardown.

### Characterization tests

Some tests record current behavior on purpose, including known bugs.
For example, `PartialLineMatchingTests` records
[#62](https://github.com/jimcheng256/Atlantis/issues/62), and several
`WorldDefaultsTests` record the stale preference writes in
[#72](https://github.com/jimcheng256/Atlantis/issues/72). A test like
this names the GitHub issue it records. A fix
updates the matching assertions in the same commit, so the change in
behavior shows in the diff.

## Smoke runner

`Tests/Smoke/run.py` runs the full hosted suite against a staged copy
of the Debug build:

1. It copies the products from `build-for-testing` to a new directory
   outside the checkout, leaving the originals untouched.
2. It gives the copy a random bundle identifier and launches it with
   `--profile-directory` pointing at a new, empty profile. It also gives
   the app its own home folder in the results directory, which holds
   WebKit's caches and anything written to the default storage folder.
3. It runs `test-without-building` with parallel testing off, skipping
   live notification delivery, which is listed in `EXCLUDED_TESTS` in
   the script, and the tests in `NORMAL_LAUNCH_TESTS`, which need
   [`--normal-launch`](#choosing-tests). It also skips the slow opt-in
   checks in `OPT_IN_TESTS` unless they are [requested](#choosing-tests),
   and the [speech tests](#speech-tests) unless they are named.
4. It deletes only the preference domains the run created, along with
   their empty files, even if the run is interrupted. macOS keeps these in
   `~/Library/Preferences` whatever the app's home folder is. It then
   checks that the app reported starting with the disposable profile.
5. It writes `capture.json`, with the revision, Xcode version,
   architectures, SDK, profile and test summary, plus `test.log` and
   `Smoke.xcresult`.

The runner exits with a nonzero status if any test fails or the app did
not start with the disposable profile.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
smoke_dir="$(mktemp -d /tmp/atlantis-smoke.XXXXXX)"
xcodebuild -project Atlantis.xcodeproj -scheme Atlantis -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$smoke_dir/DerivedData" \
  CODE_SIGNING_ALLOWED=NO build-for-testing > "$smoke_dir/build.log" 2>&1
python3 Tests/Smoke/run.py "$smoke_dir"/DerivedData/Build/Products/*.xctestrun \
  "$smoke_dir/results" --build-log "$smoke_dir/build.log" --revision "$(git rev-parse HEAD)"
```

### Summarized runs

`Tests/Smoke/check.py` builds, runs the smoke runner and prints only a
summary, so a run's output stays short as the suite grows:

```sh
python3 Tests/Smoke/check.py                                  # full suite
python3 Tests/Smoke/check.py --test EventSystemTests          # one class
python3 Tests/Smoke/check.py --reuse /tmp/atlantis-smoke.XXXX --test AMLParserTests
```

It exports the full Xcode `DEVELOPER_DIR`, builds into a new work
directory under `/tmp`, and gives each run its own `results-N`
directory. `--reuse` runs again against that directory's build without
rebuilding; add `--rebuild` to build into it first. `--test`,
`--include-opt-in` and `--normal-launch` are passed to `run.py`.
`--build-only` stops after the build summary.

`Tests/Smoke/summarize.py` writes the summary, and also works on a
results directory from `run.py` directly. A fully green run, with every
expected failure citing an issue, takes a line or two: the totals and
the issues behind skipped tests and expected failures, with a clean
build in one more line. Otherwise, or with `--verbose`, passing tests
take one line per class, with line ranges into `test.log`. Failed, unfinished and
skipped tests are listed with their source lines and the log lines
where their messages start. Expected failures are counted by the issue
number in their reason, and those without one are listed. The build
summary lists errors and compiler warnings outside Lemuria. It exits 0
when everything passed, 1 when a test failed, the run didn't finish, or
its test count differs from XCTest's, and 2 when the build failed. Its
own checks are in `Tests/Smoke/test_summarize.py`:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s Tests/Smoke -p 'test_summarize.py'
```

`Tests/Smoke/test_isolation.py` checks the launch refusal and the
runner's cleanup. Run it after changing `Core/AtlantisProfile.m`,
`main.m` or `run.py`:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s Tests/Smoke -p 'test_isolation.py'
```

### Choosing tests

Three options change which tests the runner runs. They all work with the
same build, so build once and give each run its own results directory.

- `--test CLASS` or `--test CLASS/TEST` runs only that class or test.
  Repeat it to run several. Write the class without the target, as in
  `--test EventSystemTests`. The xcodebuild form,
  `AtlantisTests/EventSystemTests`, is also accepted. Naming an opt-in
  test, an opt-in class, or a test in an opt-in class runs it. Naming the
  class of a single opt-in test doesn't.
- `--include-opt-in` also runs the opt-in tests: all of them in a full
  run, or those in the classes chosen with `--test`.
- `--normal-launch` runs only the tests of Atlantis launched without a
  profile directory: its default paths, saved Preferences window frames
  and the Dock badge. The staged bundle identifier and home folder isolate
  them instead. It can't be combined with the other two.

`capture.json` records the `--test` values, whether `--include-opt-in`
was given, and which opt-in and speech tests were skipped.

| Use case | Options |
| --- | --- |
| Verify a change to app logic before committing | None. Runs the full suite without the opt-in tests. |
| Rerun a failing live fixture test, or check a test while writing it, in the disposable profile | `--test ConnectionCharacterizationTests/testLiveProxyRejectionShowsItsStatusLine` |
| Run the live tests for one area | `--test ConnectionCharacterizationTests --test NetworkPreferencesTests` |
| Check the old behavior with only the new tests, before applying a fix | `--test` for each new test, on a build of the old code |
| Run an opt-in test on its own after the full suite has passed | `--test ConnectionCharacterizationTests/testLiveCompressedSessionsSoak` |
| Verify a change that needs an opt-in test, in one pass | `--include-opt-in` |
| Check a change to the default paths, the Preferences window's frame or the Dock badge | `--normal-launch` |
| Run one area including its opt-in tests | `--test ConnectionCharacterizationTests --include-opt-in` |
| Check speech after changing it | `--test` for each [speech test](#speech-tests) |
| Check world event conditions and actions after changing them or the event editor | `--test WorldEventConditionTests --test WorldEventActionTests --test WorldEventEmptyFieldTests --test WorldEventEditorControlTests` |

For example, to verify a compression change in one run:

```sh
python3 Tests/Smoke/run.py "$smoke_dir"/DerivedData/Build/Products/*.xctestrun \
  "$smoke_dir/results" --build-log "$smoke_dir/build.log" --revision "$(git rev-parse HEAD)" \
  --include-opt-in
```

When running the same build again, use a new results directory, such
as `"$smoke_dir/soak"`. The runner refuses to reuse one.

#### MCCP soak test

`ConnectionCharacterizationTests/testLiveCompressedSessionsSoak`
connects and disconnects 50 compressed fixture sessions and checks that
every zlib allocation is freed. It takes about 30 seconds. The full
suite runs the same check with 5 sessions in
`testLiveCompressedSessionsEndTheirStreamsOnDisconnect`.

Run the soak test before committing a change to any of the following.
Either run the full suite with `--include-opt-in`, or run the full suite
and then the soak test alone with
`--test ConnectionCharacterizationTests/testLiveCompressedSessionsSoak`.

- `Filter System/RDCompressionFilter.m` or `.h`: stream setup and
  teardown, the inflate loop, the holdover buffer, the catch-up timer,
  or the zlib allocation hooks and their counter.
- COMPRESS2 handling in `Filter System/RDTelnetFilter.m`: its
  negotiation, `processSuboption:withData:`, or the handoff of bytes
  after `IAC SE` through `addBytesToCompress:`.
- Compression state in `Worlds/RDAtlantisWorldInstance.m`:
  `compress:`, `addBytesToCompress:` and `isCompressing`, and any
  disconnect or close path that ends a session, such as
  `handleDisconnect:`.
- How filters are installed or refreshed: the input filter order in
  `RDAtlantisMainController`, `handleData:afterFilter:`, or
  `worldWasRefreshed`.
- How Atlantis links or calls zlib.

Other changes don't need it. If the soak test fails while the 5-session
test passes, treat it as a leak or teardown bug. Don't lower the session
count to make it pass.

#### Speech tests

The tests in `SPEECH_TESTS` in `Tests/Smoke/run.py` check the Speak Text
action and the script bridge's `speakText`. macOS's speech code can crash
([#112](https://github.com/jimcheng256/Atlantis/issues/112)) or freeze
([#118](https://github.com/jimcheng256/Atlantis/issues/118)) the test
host, which ends the whole run, and one of the tests speaks aloud. So
they run only when `--test` names the test itself. The full suite,
`--include-opt-in` and naming their class all skip them.

Run them only when changing speech: `Action-TextSpeak.m`, its editor, or
the speech code in `Scripting/ScriptBridge.m`.

```sh
python3 Tests/Smoke/check.py \
  --test ApplicationSmokeTests/testSpeakTextActionAndScriptBridgeSpeakAndInterrupt \
  --test ApplicationSmokeTests/testSpeakTextEditorKeepsItsConfiguredText \
  --test WorldEventEmptyFieldTests/testNewSpeakActionHasASpeechSynthesizer \
  --test WorldEventEmptyFieldTests/testSpeakAGivenString
```

The suite covers these areas:

| Area | Coverage |
| --- | --- |
| Launch and profile | Starts the hosted app with a disposable profile. Checks that storage resolves to that profile and that preferences and worlds persist when reopened in a separate store. |
| Preferences and world editors | Opens the preference panes, switches panes, commits changes, and exercises focus and resize. Checks network settings, world defaults, and hotkey and toolbar event archives. |
| Connection, input and output | Connects a real world to the loopback fixture. Checks ASCII and UTF-8 command bytes, a palette banner, a Truecolor prompt with a split sequence, disconnect and reconnect. |
| Spawns and events | Exercises terminal input, scrollback, draft selection, spawn routing, splits, event confirmation, and JavaScript callbacks and timers. |
| Script AML | Checks the AML validator, parser and serializer, the script bridge's validation errors, and a world event set up through the editor that runs JavaScript on a line from the loopback fixture. |
| World events | Sets up world events through the World Events editor's controls and triggers them from the loopback fixture: `WorldEventConditionTests` and `WorldEventActionTests` check each condition and action, and `WorldEventEmptyFieldTests` compares fields left untouched with fields typed empty. `WorldEventEditorControlTests` sets every control and checks that its value is stored, shown again and saved. Known bugs are expected failures that cite their issue. Gaps are listed in [#98](https://github.com/jimcheng256/Atlantis/issues/98). These classes are opt-in, so the full suite skips them; name them with `--test`. |
| Logging | Checks plain, formatted and HTML output, including Truecolor rendering in WebKit. |

Add targeted hosted tests when a change affects a path the suite does
not exercise.

### Manual checks in a disposable profile

To try a build by hand without touching your regular profile, launch it
with a new profile directory:

```sh
profile_dir="$(mktemp -d /tmp/atlantis-profile.XXXXXX)"
"/path/to/Atlantis.app/Contents/MacOS/Atlantis" --profile-directory "$profile_dir"
```

Reuse the same directory to check persistence across launches. See
[profile directories](AtlantisProfiles.md).

To verify opening a file from the Finder, launch a disposable copy with
its own bundle identifier and `--profile-directory`, then send the
document to that instance through Launch Services.

## Standalone regression tests

`Tests/WarningResolution` holds Python `unittest` files from the warning
work. Each one compiles a small Objective-C or Foundation program around
the production code or expression it checks, and asserts the output.
They were written to pass against both the original and the revised
code, and run without the app.

Run them when tracing a regression from the warning work, or when
changing code one of them covers. Routine verification of new work uses
the hosted tests.

```sh
python3 -m unittest discover -s Tests/WarningResolution -v
python3 -m unittest discover -s Tests/WarningResolution -p 'test_edit_grab_ranges.py' -v
```

The [warning resolution archive](WarningResolutionArchive.md) records
which batch added each test.

## Compiler warnings

Atlantis builds with no compiler warnings of its own. Lemuria still
reports its own, and is planned for replacement. Keep the Atlantis
count at zero. A warning that must stay needs the owner's approval and a
narrow suppression recorded in the
[warning suppressions register](WarningSuppressions.md).

Check the build log for warnings outside Lemuria:

```sh
grep 'warning:' "$smoke_dir/build.log" | grep -v '/Lemuria/' | sort -u
```

For a full comparison with fresh Derived Data, follow the
[between-increment gate](WarningResolutionWorkplan.md#between-increment-gate)
in the warning workplan.

## Before each commit

For each bug fix or workplan batch:

1. **Reproduce first.** Write the focused test and confirm that it fails,
   or records the old behavior, before changing the code. When the
   current behavior crashes, add the test with the fix.
2. **Fix within scope.** Fix crashes, data loss and use-after-free that
   users can reach. Log other defects found along the way, such as
   leaks, as
   [GitHub issues](https://github.com/jimcheng256/Atlantis/issues) and
   defer them. If a fix needs more than a small mechanical change, stop
   and consult the owner before committing.
3. **Build with no Atlantis warnings.**
4. **Run the focused tests. If any app logic has changed, then run the
   full suite through the smoke runner.** Commits that change only
   documentation or tests don't need the full suite, but run any tests
   they change. Compare exact output where it matters: bytes sent to the
   server, decoded text, persisted values and errors. For a bug that
   depends on where a read splits, test every split position by calling
   the filter directly, and at least one split through the loopback
   fixture.
   If an [opt-in test](#mccp-soak-test) covers the change, run it too,
   with `--include-opt-in` or `--test`, as in
   [choosing tests](#choosing-tests).
5. **Update the documentation in the same commit:** the workplan's
   status, any characterization tests the fix changes, and any
   architecture document whose behavior, integration points or test
   commands changed. When files are added, moved or removed, update the
   Xcode project and run `plutil -lint Atlantis.xcodeproj/project.pbxproj`.
6. **Stage only the change's files** and check the staged diff. Write
   the message as in AGENTS.md.
7. **Check in** before starting the next batch.

After the change merges, close its GitHub issue citing the commit hash
on `main`, and add a one- or two-line entry to
[Fixed bugs](FixedBugs.md) that links the issue and names that hash.
A branch commit's hash changes when it is rebased or squashed, so don't
cite it before the merge. Close an issue that is only partly fixed only
after its remaining work is done; until then, comment with what was
fixed and what remains.
