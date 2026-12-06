# Atlantis warning resolution workplan

Status as of 2026-12-05 is **complete**. Increment 7 finished with
batch 189, and the owner signed off on it after its review gate.
Increments 5, 6 and 7 passed their review gates at `1d8f54f`,
`a68ae7e` and `70d415b`. The [handoff](WarningResolutionHandoff.md#status)
records the baseline
and the remaining diagnostic groups. Consult the
[archive](WarningResolutionArchive.md) when reviewing completed increments
or their batch logs.

The scope is Atlantis code, resources, and project settings. Lemuria stays
in the build for integration coverage. Leave its 694 path-attributed warning
lines in the rebased capture and its own project settings outside this workplan. Track Xcode
environment diagnostics separately from the Atlantis warning counts.

### Non-goal: secure coding for archives

Modernizing archive security is explicitly out of scope for this effort.
That includes `NSSecureCoding` adoption, allowed-class lists and
secure-coding decoders. The owner decided on 2026-12-05 to move Atlantis
away from the coded archive format later. Securing the current format
would be replaced by that work.

Replace deprecated archive calls with their current equivalents with
secure coding off. Write with `archivedDataWithRootObject:requiringSecureCoding:NO`
and an explicit file write. Read with an `NSKeyedUnarchiver` whose
`requiresSecureCoding` is NO, following the batch 106 world reader.
Keep the existing keyed-archive format byte-compatible, and report
decoding and write errors where the old call ignored them.
Do not describe this replacement as resolving
[secure coding for archives](DiscoveredBugs.md#adopt-secure-coding-for-archives),
which stays open and deferred.

## Review and verification rules

- Work on one warning set at a time. Before editing, record the exact
  warning sites, their owning target, and the proposed scope. Keep changes
  for independent subsystems separately reviewable, especially within the
  larger sets. Preserve unrelated working-tree changes.
- After selecting a batch and before editing, send a progress update with
  the batch number and the warning sites or subsystem you are starting on.
  Continue working after the update without waiting for a reply.
- Triage bugs found during warning work by user exposure. Fix in the batch
  only what is needed to avoid a user-visible exception from a nil
  dereference, data loss, or undefined behavior such as a use-after-free.
  Log other defects, such as known reference leaks, in
  [DiscoveredBugs.md](DiscoveredBugs.md) and defer them, especially when
  fixing them would be a heavy change or make the commit hard to review.
  This branch fixes compiler warnings and deprecated usage. It does not
  rework architecture.
- Treat Xcode fix-its and “equivalent” suggestions as hypotheses. A
  name-only change or a documented deprecated constant replacement can use
  existing coverage after verifying the mapping. Any substantive change
  requires reviewing the old and new API contracts, callers, and runtime
  behavior. Check Objective-C selectors, AppKit ownership and lifecycle,
  Swift imports, and existing archive or wire formats where relevant.
- Suppress a warning only when the owner has approved keeping the
  deprecated call. Wrap each use in its own
  `#pragma clang diagnostic push`, `ignored` for the specific warning flag,
  and `pop`, scoped to the smallest possible span of code. Give every
  suppression an inline comment that says why the call stays and what
  would allow removing it. Never suppress warnings across a whole file,
  target or build setting. Record each suppression in the
  [warning suppressions](DiscoveredBugs.md#warning-suppressions) register
  so it is not counted as resolved without review.
- For every substantive change, express the focused behavior probes as
  standalone unit tests under `Tests/WarningResolution` and keep them in version
  control with the increment. Keep hosted coverage in `Tests/AtlantisTests`.
  Exercise the production code or expressions using deterministic fixtures.
  Run the same assertions against the original implementation before editing
  it and against the revised implementation afterward. Assert observable
  results, such as exact wire bytes, decoded text, persisted values, or
  errors. Add hosted tests where verification requires the actual window,
  pane, or editor. Use temporary defaults suites and archive paths for
  persistence tests.
- Record the source revisions, test paths and commands, expected results,
  and observed outcomes for each increment in the handoff. Identify
  intentional behavior corrections and any baseline checks that fail to
  compile or run. Keep the tests and this evidence available so a later
  regression can be traced by rerunning the relevant checks at earlier
  revisions.
- For numeric and byte-length changes, identify the unit and signedness at
  each boundary. Exercise zero, normal values, boundary values on both
  sides of a conversion, sentinels such as `NSNotFound`, split input,
  truncated input, and multibyte text where applicable. Assert exact bytes,
  range endpoints, and buffer consumption. Use synthetic values to test
  limits without large allocations. For unavoidable narrowing into a C or
  protocol field, test the intended overflow handling.
- If a warning exposes a bug, characterize the existing behavior and
  record the proposed behavior change for review. Preserve the valid-input
  cases and add a separate regression assertion for the agreed correction.
  A newly passing test on the revised implementation alone is insufficient
  evidence for an equivalence claim.
- When a warning fix changes editor teardown, use the real hosted
  removal path. Verify selection and persistence immediately, then test
  object release after draining the autorelease pool. Exercise normal
  navigation, cancellation, and any surviving editors.

## Remaining increment order

Counts are Atlantis-path warning lines from the baseline, including
repeats. Count distinct warning sites separately during each increment.

| Increment | Baseline lines | Mitigation risk and verification |
| --- | ---: | --- |
| 5. Deprecated API replacements | 234 | Split by subsystem, such as nib and sheet lifecycle, drawing and presentation, and archive or file handling. Treat persistence migrations separately. Test old archives, current round trips, and error paths, and compare visible output where applicable. |
| 6. XIB layout and compatibility | 132 | Work by window or pane. Compare initial layout, resizing, minimum size, clipping, labels, key-view order, and focus on the affected resources in the hosted app. |
| 7. Atlantis project and build settings | 1 bundle identifier line and 4 hosted-test linker lines, plus pathless build diagnostics | Review bundle identifier, header search, script phase, and metadata diagnostics separately. Lint project-file changes, build with fresh Derived Data, and inspect the app bundle, embedded frameworks, resources, and version metadata. |

### Increment 7 decisions

- Decided 2026-12-05: clear the hosted-test linker warnings by raising
  only the `AtlantisTests` target to macOS 14.0, the version Xcode's
  XCTest libraries are built for. The app, the project-level settings
  and Lemuria stay at 13.5.
- Raising the whole project to macOS 14 is outside this workplan and
  tracked in [#67](https://github.com/jimcheng256/Atlantis/issues/67).

### Queued at the end of increment 5

Work these after the remaining increment 5 warning batches and before the
increment's review gate. Each is a small, separate commit.

1. [Outgoing URLs lose their last character at the end of a command](DiscoveredBugs.md#outgoing-urls-lose-their-last-character-at-the-end-of-a-command)
   ([#64](https://github.com/jimcheng256/Atlantis/issues/64)). Completed in
   [batch 176](WarningResolutionArchive.md#batch-176-outgoing-url-end-offset).
   In `filterOutput:`, change the exclusive end from
   `[searchString length] - 1` to `[searchString length]`, as commit
   `f767a42` did in `filterInput:`. Add an outgoing case beside
   `Tests/WarningResolution/test_incoming_url_ranges.py`. Run it against
   the original code before the edit, with a URL at the very end of a
   command, a URL followed by a delimiter, and trailing punctuation.
   Then run it again after the edit.
2. Main actor isolation in `Tests/AtlantisTests/SpawnListSidebarTests.swift`
   (12 lines, 6 sites). Completed in
   [batch 177](WarningResolutionArchive.md#batch-177-sidebar-test-main-actor-isolation). Decided 2026-12-05 to bring them into this effort
   as one test-only commit. Mark the nested `color(at:)` helper in
   `testSidebarDrawsAboveContentPane` and `assertContentsFill(_:_:line:)`
   `@MainActor`, plus any callers the compiler requires. Verify that a
   fresh build drops all 12 lines without adding new ones, and that the
   sidebar tests pass in the hosted suite.

[Batch 95](WarningResolutionArchive.md#batch-95-plain-text-pasteboard-types)
completed the plain-text pasteboard migration deferred in increment 2.
[Batch 153](WarningResolutionArchive.md#batch-153-mcp-local-editor-loader)
completed the [MCP editor cleanup](WarningResolutionArchive.md#deferred-mcp-editor-cleanup)
without changing the editor's lifetime. The rebased baseline also includes 12 main actor isolation
warning lines from main's hosted sidebar tests.

Lemuria lifecycle hardening is deferred to a separate future work item,
tracked in [#66](https://github.com/jimcheng256/Atlantis/issues/66).
Use Lemuria `main` at `67a9eba` for the next Atlantis warning baseline.
The lifecycle research and hosted regression probes are recorded in
`Documentation/LifecycleHardening.md` on Atlantis `fix/mush-editor-lifetime`
at `c532921`, with the related Lemuria changes on `fix/tab-item-lifetime`
at `c722a67`.

### Pending fixes that overlap warning batches

The links below were checked against the batch 88 diagnostics and the
rebased source. GitHub listed all 47 issues linked from the
[discovered bugs list](DiscoveredBugs.md) as open on 2026-11-29.
Before editing, confirm the diagnostic in a fresh capture. Bring any
proposed behavior change to review under the rules above.

| Warning work | Pending overlap and verification |
| --- | --- |
| Increment 5, world archives | [Batch 167](WarningResolutionArchive.md#batch-167-profile-archives) moved hotkeys, toolbar events and global settings to `RDAtlantisReadArchive` and `RDAtlantisWriteArchive`. [Batch 168](WarningResolutionArchive.md#batch-168-world-archive-writers) completed the three world writers in `Worlds/WorldCollection.m`. Batch 106 replaced the deprecated startup reader and added [world root validation](DiscoveredBugs.md#validate-world-archive-roots-before-startup-sorting). Use its legacy compatibility fixtures for the remaining world writers. Handle hotkeys, toolbar events, and global settings with their own archive fixtures. Apply the [interim replacement](#non-goal-secure-coding-for-archives) with secure coding off. Verify that existing archives load and that rewritten files decode with the legacy reader. |
| Increment 5, MUSH pasteboard | Completed in [batch 169](WarningResolutionArchive.md#batch-169-mush-clipboard-format). Approved 2026-12-05: copy writes a keyed archive with secure coding off under a new private type, `net.riverdark.atlantis.attributed-text`, plus the plain-text copy, and stops writing `RDTextType`. Paste reads the new type first, then legacy `RDTextType` through `NSUnarchiver`, because Lemuria's output view and older Atlantis builds still write it. Then paste falls back to the default. The reader rejects data that fails to decode or is not an `NSAttributedString`. RTF was rejected because it drops `RDAnsiForegroundColor`, `RDAnsiBackgroundColor` and `RDAnsiInverseToggle`. Older builds paste plain text from the new type. Verify that every attribute round-trips, that legacy `RDTextType` fixtures still paste, and that malformed data is rejected. The legacy `NSUnarchiver` call stays until Lemuria stops writing the old format. Suppress its deprecation warning under the [suppression rule](#review-and-verification-rules), with an inline comment naming Lemuria's `RDTextView` copy as the reason. |
| Increment 5, outgoing URL shortening | Completed in [batch 174](WarningResolutionArchive.md#batch-174-shared-url-shortener). Decided 2026-12-05: give the outgoing filter, the input view and the Shrink URL action one shared shortening helper. It encodes with `NSURLComponents`, fetches TinyURL over HTTPS with `NSURLSession` and a short timeout, and accepts only a 200 response whose body is an `https://tinyurl.com/` URL. Otherwise it leaves the original text unchanged. It fixes the leaked results. A probe confirmed that today a failed request yields an empty string, which silently removes the URL from the outgoing command. Limit outgoing detection to `http://`, `https://` and bare `www.` text, matching the incoming allowlist, so softcode and other text containing `://` is no longer rewritten. The separate [end-of-command fix](#queued-at-the-end-of-increment-5) is queued for the end of the increment. The request still blocks until the timeout, and asynchronous submission stays with [autoshrink review](DiscoveredBugs.md#review-outgoing-url-autoshrink-and-command-rewriting). Use controlled responses for success, invalid bodies, HTTP errors and timeouts, and check the resulting command text. |
| Increment 5, Address Book confirmation sheets | Completed in [batch 166](WarningResolutionArchive.md#batch-166-address-book-confirmation-sheets) under the [interim decision](WarningResolutionHandoff.md#decision-cancel-pending-confirmations-on-collection-replacement) recorded ahead of a planned refactor. Collection replacement cancels a pending sheet with the No result, and the completion handler retains its record. The decision records the removal paths it does not cover. |
| Increment 5, toolbar icon picker | Completed in [batch 170](WarningResolutionArchive.md#batch-170-toolbar-icon-picker). Decided 2026-12-05: fix [invalid icon files](DiscoveredBugs.md#preserve-the-toolbar-icon-when-a-selected-file-is-invalid) in the same batch as the open-panel migration. Replace `runModalForDirectory:file:`, `directory` and `filename` with `directoryURL`, `runModal` and `URL`. Accept a selected file only if it decodes as a valid image. Otherwise keep the current icon and the last successful directory, and beep. Add a hosted test that selects a valid image and then a non-image file. |
| Increment 5, Sparkle updater | Completed in [batch 171](WarningResolutionArchive.md#batch-171-sparkle-update-feed). Decided 2026-12-05: disable the update feed on this fork. Replace the deprecated `SUUpdater` calls in `Core/RDAtlantisMainController.m` and remove `SUFeedURL` and `SUPublicEDKey` from `Info.plist`, so fork builds never check the original Atlantis feed or install an upstream release. Don't start an updater. Keep the Check for Updates menu item, and have it show an informational alert instead: this is a pre-production fork, and there is currently no pre-packaged distribution apart from building the project from source. Verify that launch never contacts the feed, with or without `--profile-directory`, and that the menu item shows the alert. Check the built app bundle's `Info.plist` for the removed keys. Keep `Sparkle.framework` linked unless removing it is reviewed as its own packaging change. A fork feed and signing setup is tracked in [#65](https://github.com/jimcheng256/Atlantis/issues/65). |
| Increment 5, speech synthesis | Completed in [batch 172](WarningResolutionArchive.md#batch-172-speech-synthesis). The voice probe was inconclusive, and the user accepted the change without that proof. Decided 2026-12-05: replace `NSSpeechSynthesizer` with `AVSpeechSynthesizer` in the Speak Text action (`Event System/Actions/Action-TextSpeak.m`) and the script bridge (`Scripting/ScriptBridge.m`, with the instance variable in `ScriptBridge.h`). Stop current speech immediately before speaking an `AVSpeechUtterance`, keep the synthesizer alive while it speaks, and set `prefersAssistiveTechnologySettings` so the Spoken Content voice and rate still apply. First, probe whether that keeps the user's Spoken Content voice. If it does not, stop and review before changing the voice. Verify with hosted tests that both paths start speaking, that a second request stops the first, and that saved Speak Text actions still load. |
| Increment 5, incoming link lookup | Completed in [batch 173](WarningResolutionArchive.md#batch-173-incoming-link-schemes). Decided 2026-12-05: link only `http`, `https` and `mailto` in world output, and leave every other scheme as plain text. This removes the deprecated `LSGetApplicationForURL` call without replacing it, because a fixed allowlist needs no application lookup. It also resolves [clickable schemes](DiscoveredBugs.md#limit-clickable-schemes-in-incoming-links) and the leaked application URL. Keep the existing end-of-string coverage. Verify that allowed schemes, bare `www.` text and trailing punctuation link as before, and that `telnet`, `file` and custom schemes stay plain text. The broader policy, including MUD-native `telnet` links and confirmation for other schemes, is deferred to [#63](https://github.com/jimcheng256/Atlantis/issues/63). |
| Increment 5, MUSH Text Editor nib loading | Completed in [batch 175](WarningResolutionArchive.md#batch-175-mush-text-editor-ownership), with the text system leak deferred. [Startup leaks and destructor reads](DiscoveredBugs.md#mush-text-editor-loses-startup-objects-and-reads-ivars-after-deallocation) and the [cursor image leak](DiscoveredBugs.md#mush-editor-cursor-rebuild-leaks-its-copied-image) have a [repair plan](WarningResolutionHandoff.md#proposed-mush-editor-repair-plan). The owner approved its reduced single-batch form on 2026-12-05: hosted weak-reference tests, the `init`, `dealloc` and cursor fixes, and then the loader migration. |

[Batch 92](WarningResolutionArchive.md#batch-92-date-expansion) completed the
`NSCalendarDate` portion of the [API review](DiscoveredBugs.md#replace-deprecated-apis-found-in-the-review).
Consult its date expansion fixtures if future
[script argument handling](DiscoveredBugs.md#keep-mud-output-out-of-script-source)
changes which callers still use expansion.

The API review's obsolete certificate message belongs with
[direct TLS trust](DiscoveredBugs.md#review-certificate-trust-for-direct-tls-connections).
The batch 88 log records no diagnostic for the message itself.

The remaining increment 4 editor-selection diagnostics concern AppKit
callback and selection state. [Event initialization](DiscoveredBugs.md#event-creation-skips-initialization-and-loses-the-world-idle-default)
concerns subclass defaults and ownership during object creation. Use the
linked hosted probe when a future picker change touches those creation
paths. The configured [hotkey registration bug](DiscoveredBugs.md#configured-global-hotkeys-ignore-registration-failures-and-lack-names)
is still open after batch 84 fixed scripted registration. Consult it if
increment 5 changes registration behavior in the shared hotkey center.
The [MCP session-key issue](DiscoveredBugs.md#generate-unguessable-mcp-session-keys)
touches authorization. The deferred MCP editor warning calls for window
lifecycle and ownership coverage.

The completed Address Book and Event Editor teardown fixes, Toolbar
Search callback fix, and scripted hotkey initializer fix are recorded in
the [discovered bugs list](DiscoveredBugs.md). The other open findings
remain tracked there. Revisit them if a warning batch changes the same
behavior or API contract.

## Between-increment gate

1. After profile support is accepted and before the first increment,
   establish the smoke baseline with a dedicated test world and disposable
   data. Record the app version, Xcode version, architectures, fixture
   configuration, and any existing failures.
2. For each increment, run the focused standalone unit tests before the edit
   and again afterward, then record the evidence in the handoff. Run the
   shared hosted suite for changes involving
   windows, panes, or editors. If Xcode requires separate environments, use
   `build-for-testing` and `test-without-building` with the same settings and
   Derived Data path. Report compilation and hosted execution separately.
3. Build the shared Atlantis scheme with fresh Derived Data for the warning
   comparison. Use the baseline configuration and architecture settings.
   Save the full log and a numbered warning extract outside the repository.
   Compare Atlantis sites by owning target, file and source position, and
   diagnostic kind. Account for shifted source lines when matching sites
   across edits. Retain raw counts and architecture repeats. Attribute
   pathless diagnostics by target or enclosing build step where possible.
   Report Lemuria, diagnostic echoes, and Xcode environment lines separately.
4. Run the automated application smoke suite below, with extra coverage
   for the affected subsystem. Keep the XCTest result bundle, capture
   summary, and test log with the warning comparison. Stop for
   review if the change introduces a regression or a behavior change
   outside the agreed scope. Review each increment before starting the next.
5. After verifying a batch or completing an increment, move its summary and
   batch logs to the [archive](WarningResolutionArchive.md) under the matching
   increment. Update links to the moved headings and leave the current
   checkpoint and next work in this plan and the handoff.

The captured Debug build used the macOS 26.5 SDK and compiled for arm64
and x86_64. Record the Xcode build version, SDK, and actual build
architectures on each run. On this machine, full Xcode is installed at
`/Applications/Xcode.app` (26.6, build 17F113). Use its developer directory
explicitly when Command Line Tools is selected. Use fresh Derived Data
for each warning comparison.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
capture_dir="$(mktemp -d /tmp/atlantis-warning-resolution.XXXXXX)"
xcodebuild -project Atlantis.xcodeproj -scheme Atlantis -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$capture_dir/DerivedData" \
  CODE_SIGNING_ALLOWED=NO build > "$capture_dir/build.log" 2>&1
```

Use the same full Xcode selection for the shared Debug hosted suite.

```sh
xcodebuild -project Atlantis.xcodeproj -scheme Atlantis -configuration Debug \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

## Automated application smoke tests

Current testing instructions are in [Testing Atlantis](Testing.md). This
section records how the smoke runner was used during the warning work.

For manual smoke checks, launch the executable with
`--profile-directory <path>` and a fresh directory.

```sh
profile_dir="$(mktemp -d /tmp/atlantis-profile.XXXXXX)"
"/path/to/Atlantis.app/Contents/MacOS/Atlantis" --profile-directory "$profile_dir"
```

The flag isolates Atlantis preferences, worlds, hotkeys, and default logs
from your regular profile. Reuse the same directory to check persistence
across launches. [Atlantis profile directories](AtlantisProfiles.md)

Run from the current macOS user context. The runner stages the Debug
products from `build-for-testing` and starts the hosted XCTest app with
a temporary bundle identifier and a new Atlantis profile. The original
build products stay intact. The test app uses its own macOS application
domain, a profile-specific Atlantis preferences suite, and a disposable
archive directory.
The runner records the effective profile and suite, toolchain, build
architecture, test log, and XCTest result bundle.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
smoke_dir="$(mktemp -d /tmp/atlantis-smoke.XXXXXX)"
xcodebuild -project Atlantis.xcodeproj -scheme Atlantis -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$smoke_dir/DerivedData" \
  CODE_SIGNING_ALLOWED=NO build-for-testing > "$smoke_dir/build.log" 2>&1
python3 Tests/Smoke/run.py "$smoke_dir"/DerivedData/Build/Products/*.xctestrun \
  "$smoke_dir/results" --build-log "$smoke_dir/build.log" --revision "$(git rev-parse HEAD)"
```

| Application area | Automated coverage |
| --- | --- |
| Launch and profile | Start the hosted app with a disposable profile. Verify that Atlantis resolves storage to that profile and that preferences and worlds persist when reopened in a separate store instance. |
| Preferences and world editors | Open the hosted preference panes, switch panes, commit changes, and exercise live focus and resize behavior. Verify network settings, world defaults, hotkey archives, and toolbar event archives. |
| Connection, input, and output | Connect a real Atlantis world to the loopback fixture. Verify ASCII and UTF-8 command bytes, a palette banner, a Truecolor prompt with a split sequence, disconnect, and reconnect. |
| Spawns and events | Exercise hosted terminal input, scrollback, draft selection, spawn routing, in-app splits, event confirmation, and JavaScript callbacks and timers. |
| Logging | Verify plain, formatted, and HTML output, including Truecolor rendering in WebKit. |

The smoke suite excludes macOS settings, live notification delivery,
Dock integration, and saved window frames. Add targeted hosted checks
when an increment affects an application path this suite does not exercise.

The post-profile warning baseline is captured at `9910494`.
