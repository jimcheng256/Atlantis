# Atlantis warning resolution handoff

## Resume here

- The warning workplan is complete. Increment 7 finished with
  [batch 189](WarningResolutionArchive.md#batch-189-version-check-removal).
  Its [review gate](#increment-7-review-gate) passed at `70d415b`, and
  the owner signed off on 2026-12-05.
- The build has no Atlantis warnings and no Atlantis project
  diagnostics. Outside this workplan, it still reports Lemuria's 692
  warning lines and Lemuria's headermap warning, plus two
  `appintentsmetadataprocessor` lines from Xcode.
- Follow-up work is tracked outside the workplan: open findings in
  [DiscoveredBugs.md](DiscoveredBugs.md), the
  [warning suppressions](#warning-suppressions), and raising the
  minimum macOS version in
  [#67](https://github.com/jimcheng256/Atlantis/issues/67).

## Increment 7 sign-off

- The [increment 7 review gate](#increment-7-review-gate) ran at
  Atlantis `70d415b` and Lemuria `67a9eba` and found no issues.
- The owner signed off on increment 7 on 2026-12-05.

## Batch 189 checkpoint

- [Batch 189](WarningResolutionArchive.md#batch-189-version-check-removal)
  removes the version check link script and the 2007 binary, as the
  owner approved. The baseline was Atlantis `dbd7e4b` and Lemuria
  `67a9eba`. Fresh builds before and after at the same paths differ
  only by the removed `Contents/MacOS/Atlantis-SystemVersionCheck`
  symlink. The other 474 bundle entries are byte-identical. The warnings
  match batch 188: no Atlantis, 692 Lemuria and three other lines. All
  198 hosted smoke tests passed on Intel. Captures are under
  `/tmp/atlantis-versioncheck.sIWCdL`.

## Batch 188 checkpoint

- [Batch 188](WarningResolutionArchive.md#batch-188-reconnect-test-wait)
  makes `testLiveReconnectDiscardsWorldInfoDraft` wait for the loopback
  fixture to record the second connection. The baseline was Atlantis
  `9d36f35` and Lemuria `67a9eba`. A fresh build ran the smoke suite
  three times, and all 198 tests passed each time. The warnings match
  batch 187: no Atlantis, 692 Lemuria and three other lines. Captures
  are under `/tmp/atlantis-reconnect-wait.QmThXA`.

## Batch 187 checkpoint

- [Batch 187](WarningResolutionArchive.md#batch-187-version-check-link-script)
  marks the version check link script to run on every build, as it
  already did. The baseline was Atlantis `e039562` and Lemuria
  `67a9eba`. The fresh build created the link, and an incremental
  rebuild ran the phase again. The build has no Atlantis warnings. It
  leaves 692 Lemuria lines and three other lines: Lemuria's headermap
  warning and two `appintentsmetadataprocessor` lines from Xcode.
  Captures are under `/tmp/atlantis-batch187.FcF1ta`.
- The first smoke run had one failure,
  `testLiveReconnectDiscardsWorldInfoDraft` at line 284. The app had
  counted its second connection before the loopback fixture's main-queue
  handler recorded it. Two reruns on the same products passed all 198
  tests, in `smoke-rerun1` and `smoke-rerun2`.

## Batch 186 checkpoint

- [Batch 186](WarningResolutionArchive.md#batch-186-header-search-mode)
  sets the app target's `ALWAYS_SEARCH_USER_PATHS` to NO. The baseline
  was Atlantis `168de8b` and Lemuria `67a9eba`. All 426 objects kept
  the same header dependencies. The fresh universal Debug test build
  removed the Atlantis traditional headermap line and added none,
  leaving no Atlantis, 692 Lemuria and four other warning lines. All 198
  hosted smoke tests passed on Intel. Captures are under
  `/tmp/atlantis-batch186.jPEGfo`.

## Batch 185 checkpoint

- [Batch 185](WarningResolutionArchive.md#batch-185-app-bundle-identifier)
  sets the app's `PRODUCT_BUNDLE_IDENTIFIER` and has `Info.plist` use
  it. The baseline was Atlantis `12010d9` and Lemuria `67a9eba`. The
  built `Info.plist` is byte-identical to batch 184's. The fresh
  universal Debug test build removed the bundle identifier line and
  added none, leaving no Atlantis, 692 Lemuria and five other warning
  lines. All 198 hosted smoke tests passed on Intel. Captures are under
  `/tmp/atlantis-batch185.5ORj9T`.

## Batch 184 checkpoint

- [Batch 184](WarningResolutionArchive.md#batch-184-hosted-test-deployment-target)
  starts increment 7. It raises only the `AtlantisTests` target to
  macOS 14.0, as decided in the
  [workplan](WarningResolutionWorkplan.md#increment-7-decisions). The
  baseline was Atlantis `bdf4117` and Lemuria `67a9eba`. The fresh
  universal Debug test build removed exactly the four hosted-test
  linker lines and added none, leaving 1 Atlantis, 692 Lemuria and five
  other warning lines. The built app declares a 13.5 minimum and the
  test bundle 14.0. All 198 hosted smoke tests passed on Intel.
  Captures are under `/tmp/atlantis-batch184.bs82Ws`.

## Increment 7 review gate

- The gate ran at Atlantis `70d415b`, after
  [batch 189](WarningResolutionArchive.md#batch-189-version-check-removal),
  with Lemuria `67a9eba`. It used fresh builds with Xcode 26.6 (17F113)
  and the macOS 26.5 SDK, compiled for arm64 and x86_64 and run on
  Intel. Captures are under `/tmp/atlantis-gate7.b8qdQP`.
- The Debug test build matched batch 189 by site, message and repeat
  count: no Atlantis, 692 Lemuria and three other warning lines. The
  three are Lemuria's headermap warning and two
  `appintentsmetadataprocessor` lines from Xcode. Compared with the
  [increment 6 gate](#increment-6-review-gate), increment 7 removed all
  five Atlantis lines and the Atlantis headermap and Run Script
  diagnostics, and added none. The comparison is
  `increment7-delta.txt`.
- The app diff changes the test target's deployment version, the app's
  bundle identifier setting and header search mode, the `Info.plist`
  identifier, and removes the version check script, file reference and
  binary. The only test change is the reconnect wait in batch 188.
- The gate built the increment 6 end, `bdf4117`, and the gate revision
  from fresh Derived Data in this checkout at the same path, so build
  paths matched. Of 475 bundle entries, 472 were byte-identical,
  including the app executable, its `Info.plist` and every nib. The
  version check symlink is gone. The test bundle's `Info.plist`
  differs only in its minimum system version, 13.5 to 14.0, and its
  binary declares 14.0 and contains the batch 188 test change. The
  results are in `bundle-diff.txt`.
- No increment 7 batch had built Release, so the gate built it too. It
  succeeded with the identifier `net.riverdark.Atlantis`, a 13.5
  minimum and only `Atlantis` in `Contents/MacOS`. The only warning was
  Lemuria's headermap line. The log is `release.log`.
- All 198 hosted smoke tests passed through `Tests/Smoke/run.py`, and
  all 194 standalone tests passed, logged in `standalone.log`.

## Increment 6 completion

- Increment 6 is complete through
  [batch 183](WarningResolutionArchive.md#batch-183-remaining-windows-and-the-main-menu).
  No XIB warnings remain. The
  [increment 6 review gate](#increment-6-review-gate) passed at
  `a68ae7e`, and the owner signed off on 2026-12-05.

## Batch 183 checkpoint

- [Batch 183](WarningResolutionArchive.md#batch-183-remaining-windows-and-the-main-menu)
  moves the last six XIBs, the main menu, About box, MUSH Text Editor,
  rename picker, MCP editor and Address Book, to the macOS 13.0 target.
  The baseline was Atlantis `daf3bcc` and Lemuria `67a9eba`. Each
  compiles to a nib byte-identical to the variant the app loaded
  before. The fresh universal Debug test build removed exactly the nine
  warning lines from these files and added none, leaving 5 Atlantis,
  692 Lemuria and five other warning lines. All 198 hosted smoke tests
  passed on Intel. Captures are under `/tmp/atlantis-batch183.kufOnZ`.

## Batch 182 checkpoint

- [Batch 182](WarningResolutionArchive.md#batch-182-event-editor) moves
  `EventEditor.xib` to the macOS 13.0 target and replaces its invisible
  old-style box, deprecated at that target, with a borderless custom
  box. The baseline was Atlantis `2655e97` and Lemuria `67a9eba`. The
  XIB test matched the view tree, key view links and pixels after hosted
  layout at two sizes, apart from the box type and AppKit's private
  custom box view. The fresh universal Debug test build removed exactly
  the three warning lines for this file and added none, leaving 14
  Atlantis, 692 Lemuria and five other warning lines. All 198 hosted
  smoke tests passed on Intel, 29 of them in the event editors.
  Captures are under `/tmp/atlantis-batch182.mwirZY`.

## Batch 181 checkpoint

- [Batch 181](WarningResolutionArchive.md#batch-181-world-preference-panes)
  moves the five world preference pane XIBs to the macOS 13.0 target.
  The baseline was Atlantis `8a84bb0` and Lemuria `67a9eba`. The XIB
  test compared the three table panes after hosted layout, because their
  nibs differ only in a private header view's initial frame. A one-point
  frame change failed that comparison. The fresh universal Debug test
  build removed exactly the 61 warning lines from these files and added
  none, leaving 17 Atlantis, 692 Lemuria and five other warning lines.
  All 198 hosted smoke tests passed on Intel, 39 of them in the world
  preference panes. Captures are under `/tmp/atlantis-batch181.b8FJTo`.

## Batch 180 checkpoint

- [Batch 180](WarningResolutionArchive.md#batch-180-log-options) moves
  the log save options panel and the formatted log options XIBs to the
  macOS 13.0 target. The baseline was Atlantis `352b6b7` and Lemuria
  `67a9eba`. The fresh universal Debug test build removed exactly the 11
  warning lines from these files and added none, leaving 78 Atlantis,
  692 Lemuria and five other warning lines. The XIB test and all 198
  hosted smoke tests passed on Intel. Captures are under
  `/tmp/atlantis-batch180.2R8BVC`.

## Batch 179 checkpoint

- [Batch 179](WarningResolutionArchive.md#batch-179-event-condition-configuration-views)
  moves the seven event condition configuration XIBs to the macOS 13.0
  target. The baseline was Atlantis `ec39a76` and Lemuria `67a9eba`.
  The fresh universal Debug test build removed exactly the 16 warning
  lines from these files and added none, leaving 89 Atlantis, 692
  Lemuria and five other warning lines. The XIB test and all 198 hosted
  smoke tests passed on Intel. Captures are under
  `/tmp/atlantis-batch179.U6XSDc`.

## Batch 178 checkpoint

- [Batch 178](WarningResolutionArchive.md#batch-178-event-action-configuration-views)
  starts increment 6. It moves the nine event action configuration XIBs
  to the macOS 13.0 target. The new
  [XIB verification test](WarningResolutionArchive.md#sixth-increment-batches)
  checks warnings and compares each nib with the one the app loaded
  before. The baseline was Atlantis `0a7f40f` and Lemuria `67a9eba`.
  The fresh universal Debug test build removed exactly the 26 warning
  lines from these files and added none, leaving 105 Atlantis, 692
  Lemuria and five other warning lines. All 198 hosted smoke tests
  passed on Intel. Captures are under `/tmp/atlantis-batch178.25qq80`.

## Increment 6 sign-off

- The [increment 6 review gate](#increment-6-review-gate) ran at
  Atlantis `a68ae7e` and Lemuria `67a9eba` and found no issues. The
  build, the comparison of every built nib with the increment 5 app,
  the hosted smoke suite and all 194 standalone tests passed.
- The owner signed off on increment 6 on 2026-12-05.

## Increment 6 review gate

- The gate ran at Atlantis `a68ae7e`, after
  [batch 183](WarningResolutionArchive.md#batch-183-remaining-windows-and-the-main-menu),
  with Lemuria `67a9eba`. It used a fresh Debug `build-for-testing` with
  Xcode 26.6 (17F113) and the macOS 26.5 SDK, compiled for arm64 and
  x86_64 and run on Intel. Captures are under
  `/tmp/atlantis-gate6.LDFAp1`.
- The build matched batch 183 by site, message and repeat count: 5
  Atlantis, 692 Lemuria and five other warning lines. For the increment
  as a whole, the gate compared it with the
  [increment 5 gate](#increment-5-review-gate) build at `1d8f54f`. Only
  documentation and standalone tests changed between that build and
  the increment 5 end, `0a7f40f`. Increment 6 removed 126 Atlantis
  lines from 30 XIBs and added none: 30 old-target warnings, 67
  automatic preferred width warnings and 29 image position warnings.
  Lemuria and the other lines were unchanged. The comparison is
  `increment6-delta.txt`.
- The app diff changes 31 lines in 30 XIBs: each deployment version
  and the event editor's box type. No source file changed. No outlet,
  binding or code refers to that box, and it declares no colors.
- The gate compared every nib in the built app with the gate 5 app,
  using the variant AppKit loads. No old package held a variant newer
  than macOS 13.5, so systems from 13.5 to 26 loaded the same file. Of
  48 nibs, 44 were byte-identical, including the 18 this increment did
  not change. The four that differ are the Highlights, Spawns and
  UserConf panes and the event editor. Hosted from the two app bundles,
  each matched in view tree, key view links and rendered pixels at its
  own size and 150 points larger, in both the light and dark
  appearances. A dark run of the XIB test's comparison for the same
  four files also passed, and each dark dump differed from its light
  dump, which confirmed the appearance applied. The results are in
  `bundle-nibs.txt`.
- All 198 hosted smoke tests passed through `Tests/Smoke/run.py`, and
  all 194 standalone tests passed, logged in `standalone.log`.

## Increment 6 plan

- Planned increment 6 batches: event actions (178), event conditions,
  log options and formatting, world preference panes, the event editor,
  and the remaining windows (main menu, About box, MUSH Text Editor,
  rename picker, MCP editor and Address Book). Raising the deployment
  version clears every warning except in `EventEditor.xib`. There it
  reveals an old-style box deprecation. A scratch check replaced that
  invisible box with a borderless custom box without changing layout
  or pixels. Three world preference panes compile to nibs that differ
  only in the initial frame of a private table header view, and match
  after layout.

## Increment 5 sign-off

- The [increment 5 review gate](#increment-5-review-gate) ran at
  Atlantis `1d8f54f` and Lemuria `67a9eba`. The build and the hosted
  smoke suite passed. The five stale standalone tests it found are fixed
  in `d6f5a13`, `6e12d47`, `33fcf84`, `6296516` and `e8281ee`, and all
  192 standalone tests now pass.
- The owner signed off on increment 5 on 2026-12-05.

## Increment 5 review gate

- The gate ran at Atlantis `1d8f54f`, after
  [batch 177](WarningResolutionArchive.md#batch-177-sidebar-test-main-actor-isolation)
  and the increment 1–5 correctness reviews, with Lemuria `67a9eba`.
  It used a fresh Debug `build-for-testing` with Xcode 26.6 (17F113)
  and the macOS 26.5 SDK, compiled for arm64 and x86_64 and run on
  Intel. Captures are under `/tmp/atlantis-gate5.9Z0dXc`.
- The build matched batch 177 by site, message and repeat count: 131
  Atlantis, 692 Lemuria and five other warning lines. Of the 131
  Atlantis lines, 126 are XIB warnings for increment 6. The other five,
  one bundle identifier and four hosted-test linker warnings, belong to
  increment 7. No increment 5 deprecation warnings remain. The
  suppressed legacy paste reader is listed under
  [warning suppressions](#warning-suppressions).
- For the increment as a whole, the gate also built the increment 4
  end, `77271dc`, from an exported copy against the same Lemuria. That
  build had 495 Atlantis warning lines. Increment 5 removed 364 of them
  and added none. Lemuria was unchanged. The other lines lost four
  `NSSpeechSynthesizer` echoes. The comparison is
  `/tmp/atlantis-gate5.9Z0dXc/increment5-delta.txt`, with the baseline
  build under `/tmp/atlantis-gate5-inc4`.
- All 198 hosted smoke tests passed through `Tests/Smoke/run.py`. They
  cover every subsystem increment 5 changed: log save and scrollback
  export, upload, rename and sound sheets, hotkey sheets, Address Book
  confirmations, profile and world archives, styled paste, codepages,
  Speak Text, the update alert, the notepad and the MUSH Text Editor.
- The first standalone run reported 185 tests with five failures. The
  two classes whose setup failed held seven tests that did not run.
  The failures came from tests that later increment 5 batches made
  stale. In each case the app behaves as intended:
  - `test_address_book_action_indexes` and `test_editor_indexes` no
    longer compile their probes. The instance variable blocks added by
    `ba70ead` and `2ba2144` changed the source these tests extract.
  - `test_toolbar_icon_response` stubs an open panel that lacks
    `setDirectoryURL:`, which `efd9468` now calls. The hosted
    `testIconPickerKeepsTheIconWhenTheFileIsNotAnImage` covers the
    current behavior.
  - `test_codepage_saves` still expects a codepage with no menu
    selection to save as autodetect. Since `5f89c5c`, the saved value
    is kept, by design.
  - `test_monospace_ruler_drawing` samples fixed pixels that assume a
    1x display. On this Retina display the bitmap is 2x. At the
    matching 2x positions, the tick and background differ in both
    appearances.
- Each stale test was then updated in its own commit, without changing
  app code. The probes draw the ruler into a 1x bitmap, stub the
  current panel, preference and nib-object interfaces, and expect the
  saved codepage to be kept. The editor probe also asserts that each tab
  commit runs inside one balanced sync update. A mutated probe confirmed
  that assertion, and a ruler without its background fill still fails
  the drawing check. All 192 standalone tests passed on the rerun,
  logged in `/tmp/atlantis-gate5.9Z0dXc/standalone-rerun.log`.

## Warning suppressions

Each suppression follows the
[suppression rule](WarningResolutionWorkplan.md#review-and-verification-rules)
and is not counted as resolved.

| Site | Warning | Reason and removal condition |
| --- | --- | --- |
| `Misc/RDMUSHTextView.m`, `styledPasteboardString` | `NSUnarchiver` deprecated | Reads legacy `RDTextType` styled text from Lemuria's `RDTextView` copy and earlier Atlantis builds. Remove once Lemuria writes the keyed type. Added in batch 169. |

## Batch 176 checkpoint

- [Batch 176](WarningResolutionArchive.md#batch-176-outgoing-url-end-offset)
  fixes the outgoing URL off-by-one
  ([#64](DiscoveredBugs.md#outgoing-urls-lose-their-last-character-at-the-end-of-a-command)),
  the first item queued at the end of increment 5. The baseline was
  Atlantis `2976313` and Lemuria `67a9eba`. On the old code, the new
  end-of-command test failed as expected. After the change, all four URL
  standalone tests passed, and all 198 hosted tests passed on Intel. The
  fresh universal Debug test build matched batch 175: 143 Atlantis, 692
  Lemuria and five other warning lines. Captures are under `/tmp/atlantis-batch176.8B1IAa`.

## Batch 175 checkpoint

- [Batch 175](WarningResolutionArchive.md#batch-175-mush-text-editor-ownership)
  implements the reduced MUSH Text Editor plan: the `init`, `dealloc`
  and cursor fixes and the nib loader migration. The baseline was
  Atlantis `9daa32a` and Lemuria `67a9eba`. On the old code, the new
  hosted test showed the startup ruler and layout manager discarded, a
  second ruler installed on open, and the window outliving its
  controller. After the change, those checks passed, and all 198 hosted
  tests passed on Intel. The analyzer's destructor read and cursor image
  leak are gone. One finding is deferred: the editor's text system still
  outlives a disposable editor, logged as
  [a new bug](DiscoveredBugs.md#mush-editor-text-system-outlives-a-disposable-editor)
  under the lifecycle hardening umbrella
  ([#66](https://github.com/jimcheng256/Atlantis/issues/66)) and marked
  as a strict expected failure. Compared with batch 174, the
  fresh universal Debug test build removed the two `MUSHTextEditor.m`
  loader lines. It left 143 Atlantis, 692 Lemuria and five other warning
  lines. Captures are under `/tmp/atlantis-batch175.DFM6li`.

## Batch 174 checkpoint

- [Batch 174](WarningResolutionArchive.md#batch-174-shared-url-shortener)
  replaces the three `shrinkURL:` copies with the shared
  `Misc/RDURLShortener` helper. It requests TinyURL over HTTPS with a
  five-second timeout and accepts only a 200 response whose body is an
  `https://tinyurl.com/` URL. Outgoing rewriting is limited to `http`
  and `https` addresses. The baseline was Atlantis `a2024d2` and Lemuria
  `67a9eba`. On the old filter, the new standalone test showed a failed
  request emptying the address and softcode with `foo://` being
  rewritten, the two expected failures. After the change, both
  shortening tests and the URL standalone tests passed, and all 197
  hosted tests passed on Intel. Compared with batch 173, the fresh
  universal Debug test build removed twelve lines across the three
  copies. It left 145 Atlantis, 692 Lemuria and five other warning
  lines. Captures are under `/tmp/atlantis-batch174.3pX2wb`.

## Batch 173 checkpoint

- [Batch 173](WarningResolutionArchive.md#batch-173-incoming-link-schemes)
  links only `http`, `https` and `mailto` in world output and removes
  `LSGetApplicationForURL`, which resolves
  [#32](DiscoveredBugs.md#limit-clickable-schemes-in-incoming-links).
  The baseline was Atlantis `2da0ef2` and Lemuria `67a9eba`. On the old
  code, the new standalone scheme test linked the allowed cases and
  also linked `telnet`, `file` and custom schemes, the expected failure.
  After the change, all three URL standalone tests passed, and all 197
  hosted tests passed on Intel. Compared with batch 172, the fresh
  universal Debug test build removed the two `RDURLFilter.m` lines. It
  left 157 Atlantis, 692 Lemuria and five other warning lines. The
  `PSMTabBarControl.m` comparison noise from batch 172 reversed. Captures
  are under `/tmp/atlantis-batch173.2bzcVy`.

## Batch 172 checkpoint

- [Batch 172](WarningResolutionArchive.md#batch-172-speech-synthesis)
  moves the Speak Text action and the script bridge to
  `AVSpeechSynthesizer` with `prefersAssistiveTechnologySettings`. The
  voice probe was inconclusive on this Mac, and the user accepted the
  change without that proof on 2026-12-05. The baseline was Atlantis
  `e92a7b7` and Lemuria `67a9eba`. On the old code, the new hosted
  speech test passed its generic checks. After the change, all 197
  hosted tests passed on Intel, including the AV-only checks. Compared
  with batch 171, the fresh universal Debug test build removed ten
  `NSSpeechSynthesizer` lines. Four continuation lines of the same
  deprecation also dropped out of the "other" count. One Lemuria
  `setNeedsDisplay` line in `PSMTabBarControl.m` changed form in the
  comparison, but the Lemuria total is unchanged. The build left 159
  Atlantis, 692 Lemuria and five other warning lines. Captures are
  under `/tmp/atlantis-batch172.HrBXo2`.

## Batch 171 checkpoint

- [Batch 171](WarningResolutionArchive.md#batch-171-sparkle-update-feed)
  disables the update feed. It removes both `SUUpdater` calls and the
  `SUFeedURL` and `SUPublicEDKey` keys, and Check for Updates now shows
  an informational alert. The baseline was Atlantis `efd9468` and
  Lemuria `67a9eba`. On the old code, the new hosted test failed on both
  keys and the missing alert, the three expected failures, and the
  binary referenced `SUUpdater`. After the change, all 196 hosted tests
  passed on Intel. Neither architecture of the binary references a
  Sparkle updater class, and the built `Info.plist` has neither key.
  `Sparkle.framework` is still embedded and linked. Compared with batch
  170, the fresh universal Debug test build removed the four `SUUpdater`
  lines. It left 169 Atlantis, 692 Lemuria and nine other warning lines.
  Captures are under `/tmp/atlantis-batch171.qUC3yc`.

## Batch 170 checkpoint

- [Batch 170](WarningResolutionArchive.md#batch-170-toolbar-icon-picker)
  moves the toolbar icon picker to `directoryURL`, `runModal` and `URL`
  and fixes [#57](DiscoveredBugs.md#preserve-the-toolbar-icon-when-a-selected-file-is-invalid).
  The baseline was Atlantis `6a0b39f` and Lemuria `67a9eba`. The new
  hosted test stubs the open panel. On the old code, the valid image
  passed and the non-image file replaced the icon and the saved
  directory, the two expected failures. After the change, all 195
  hosted tests passed on Intel. Compared with batch 169, the fresh
  universal Debug test build removed the six `ToolbarUserEvent.m`
  lines. It left 173 Atlantis, 692 Lemuria and nine other warning
  lines. Captures are under `/tmp/atlantis-batch170.Y7nEIL`.

## Batch 169 checkpoint

- [Batch 169](WarningResolutionArchive.md#batch-169-mush-clipboard-format)
  moves MUSH styled copy to a keyed archive under
  `net.riverdark.atlantis.attributed-text`, keeps a suppressed legacy
  `RDTextType` reader, and falls back to plain text for malformed data.
  The baseline was Atlantis `6edd940` and Lemuria `67a9eba`. With the
  updated tests on the old code, the legacy paste passed. The keyed and
  malformed cases failed, and a malformed `RDTextType` payload raised in
  `paste:`. After the change, the paste, pasteboard type and profile
  archive tests passed. All 194 hosted tests passed on Intel. Compared
  with batch 168, the fresh universal Debug test build removed the four
  `RDMUSHTextView.m` lines, one suppressed. It left 179 Atlantis,
  692 Lemuria and nine other warning lines. Captures are under `/tmp/atlantis-batch169.sfVHEx`.

## Batch 168 checkpoint

- [Batch 168](WarningResolutionArchive.md#batch-168-world-archive-writers)
  moves the three world archive writers to `RDAtlantisWriteArchive`,
  which completes the keyed-archive group. The baseline was Atlantis
  `773e1b8` and Lemuria `67a9eba`. The standalone writer test gave
  identical results before and after the change: the same worlds
  selected, identical bytes, dirty flags cleared, and an existing file
  kept when a write fails. The world loading and profile archive tests
  also passed. All 194 hosted tests passed on Intel. Compared with batch
  167, the fresh universal Debug test build removed exactly eight
  Atlantis lines: six from `WorldCollection.m` and two from the ANSI
  color test fixture. It left 183 Atlantis, 692 Lemuria and nine other
  warning lines. Captures are under `/tmp/atlantis-batch168.ykmC5l`.

## Batch 167 checkpoint

- [Batch 167](WarningResolutionArchive.md#batch-167-profile-archives)
  moves the main controller's hotkey, toolbar event and global settings
  archives to shared reader and writer helpers in `Core/AtlantisProfile.m`,
  with secure coding off. The baseline was Atlantis `ee79ba9` and Lemuria
  `67a9eba`. Before the edit, the standalone test recorded the
  deprecated calls' behavior, and its helper section failed because the
  helpers did not exist. Afterward, it confirmed identical bytes,
  compatibility in both directions, and rejection of corrupt, empty,
  wrong-type and missing files. All 194 hosted tests passed on Intel,
  including a new profile archive round trip. Compared with batch 166, the
  fresh universal Debug test build removed exactly 18 Atlantis lines: 12
  from the controller and 6 from the hotkey and toolbar test fixtures. It
  left 191 Atlantis, 692 Lemuria and nine other warning lines. Captures
  are under `/tmp/atlantis-batch167.a8FujT`.

## Batch 166 checkpoint

- [Batch 166](WarningResolutionArchive.md#batch-166-address-book-confirmation-sheets)
  migrates the Address Book's Yes and No confirmations to completion
  handlers that retain their records. It applies the
  [recorded decision](#decision-cancel-pending-confirmations-on-collection-replacement)
  to cancel a pending confirmation when the world collection is
  replaced. The baseline was Atlantis `82800d1` and Lemuria `67a9eba`.
  With the new tests on the unchanged app, the staged suite ran 193
  tests on Intel. Only the three collection replacement checks failed,
  each with the sheet still attached. After the change, all 193 passed,
  including Yes and No for both removals and a second loopback
  connection. Compared with batch 165, the fresh universal Debug test
  build removed exactly the ten warning lines from the five
  `Worlds/AddressBook.m` sites, one per architecture. It left 209
  Atlantis, 692 Lemuria and nine other warning lines. The
  `AddressBook.xib` deployment warning remains for increment 6.
  Captures are under `/tmp/atlantis-batch166.iQtbXB`.
- Secure coding for archives is now an explicit
  [non-goal](WarningResolutionWorkplan.md#non-goal-secure-coding-for-archives).
  The keyed-archive sites in `Core/RDAtlantisMainController.m` and
  `Worlds/WorldCollection.m`, plus the matching hosted test fixtures,
  are unblocked for the interim replacement with secure coding off.
  The MUSH pasteboard still needs a decision on its non-keyed format.

## Batch 165 checkpoint

- [Batch 165](WarningResolutionArchive.md#batch-165-mush-styled-paste)
  replaces the deprecated insertion call in the MUSH editor's styled
  paste path. The standalone checks passed before and after for styling,
  selection, edit validation, Undo and marked text. The clipboard
  compatibility check still matches the archived bytes. The baseline
  was Atlantis `545d06c` and Lemuria `67a9eba`. The fresh universal
  Debug test build removed the paste warning once per architecture,
  leaving 219 Atlantis, 692 Lemuria and nine other warning lines.
  All 189 hosted smoke tests passed on Intel, including styled paste
  and Undo in the MUSH editor. Captures are under
  `/tmp/atlantis-batch165.58qBIL`.

## Batch 164 checkpoint

- [Batch 164](WarningResolutionArchive.md#batch-164-hotkey-capture-sheet-lifecycle)
  restores the key capture nib in `0307b0d` and migrates the hotkey
  sheet to a window completion handler. Closing the parent cancels
  the capture and releases the hotkey and callback target. The
  standalone ownership check failed before the lifecycle change and
  passed afterward. The baseline was Atlantis `0307b0d` and Lemuria
  `67a9eba`. The fresh universal Debug test build removed the
  sheet API warning once per architecture and retained the hotkey nib.
  It reported 221 Atlantis, 692 Lemuria and nine other warning lines.
  All 187 hosted smoke tests passed, including Add, Cancel, editing an
  existing binding and releasing the delegate after parent close.
  The resource restoration capture is under
  `/tmp/atlantis-hotkey-restore.GAXt1W` and the lifecycle capture is
  under `/tmp/atlantis-batch164-final.KvD35C`.

## Batch 163 checkpoint

- [Batch 163](WarningResolutionArchive.md#batch-163-legacy-picker-sheets)
  removes the legacy Action and Condition Picker sheets and their
  delegate entry points. The Event Editor keeps its direct menus.
  The baseline was Atlantis `376d70a` and Lemuria `67a9eba`.
  The fresh universal Debug test build removed eight Atlantis warning
  lines, leaving 223 Atlantis, 692 Lemuria and nine other lines.
  The app bundle contains the Event Editor nib and omits both picker
  sheet nibs. The standalone and hosted menu tests passed before
  and after removal. All 185 staged smoke tests passed on Intel.
  Captures are under `/tmp/atlantis-batch163.5Ygfeo`.

## Batch 162 checkpoint

- [Batch 162](WarningResolutionArchive.md#batch-162-mush-editor-ruler)
  draws the MUSH editor ruler with the system text background color.
  The standalone drawing check passed before and after on Intel.
  Fresh universal Debug test builds used the rebased Atlantis baseline
  `ba70ead` and Lemuria `67a9eba`. Atlantis warning lines fell from
  233 to 231, including hosted test diagnostics. Exactly the two ruler
  deprecations disappeared, one per architecture. Lemuria remained at
  692, with nine other warning lines. The final staged smoke suite
  passed all 185 tests on Intel, including the two partial-line tests
  from main. A preliminary run failed once while waiting for the
  loopback fixture's second connection to be recorded. The final run
  passed that test. Captures are under `/tmp/atlantis-batch162.HsmIV9`.

## Batch 161 checkpoint

- [Batch 161](WarningResolutionArchive.md#batch-161-address-book-loader)
  migrates the Address Book to `loadNibNamed:owner:topLevelObjects:` and
  releases the top-level objects in `dealloc`. The deprecated loader
  leaked the window, its only top-level object; it is now freed with
  the controller. The main controller never releases its Address Book,
  so the app's behavior is unchanged. A hosted probe showed AppKit keeps
  a window that has been on screen until it closes, so the release test
  leaves the window offscreen. The window and table delegates are weak
  in the macOS 26.5 SDK, so a surviving window does not point at a freed
  Address Book. `s_addyBook` in `AddressBook.m` is assigned but never
  read. The baseline was Atlantis `31bb454` and Lemuria `67a9eba`. The
  release test failed before the change; all 183 hosted tests passed
  after it on Intel. The fresh universal Debug build had 203 Atlantis,
  692 Lemuria and 8 other warning lines, with exactly the two target
  lines gone. Captures are under
  `~/Developer/atlantis-captures/2026-12-05-batch161-addressbook-loader`.
- The MCP editor ownership investigation is logged in
  [Discovered Bugs](DiscoveredBugs.md#mcp-local-editor-remains-open-when-its-world-closes),
  with three related entries: Send dropped while disconnected, closed
  worlds never deallocated, and the unretained output timer. They are
  deferred so that work stays on the increment goal.
- Batches 155 to 160 complete the small fixes for the
  [stale preference editor writes](DiscoveredBugs.md#world-configuration-tabs-write-stale-snapshots).
  The RhostMUSH load is on hold. Draft loss on unrelated updates,
  implied spawn folders and character keepalive need the structural
  work in the [preference state plan](PreferenceStatePlan.md).

## Batch 153 checkpoint

- [Batch 153](WarningResolutionArchive.md#batch-153-mcp-local-editor-loader)
  resumed after batch 160. The MCP Local Editor loads its nib with
  `loadNibNamed:owner:topLevelObjects:`, and the edit handler discards
  the initializer result explicitly while keeping today's lifetime. Two
  hosted tests record the editor's contents, exact Send response, Close
  and lifetime; both passed before and after the change. The
  [ownership change](DiscoveredBugs.md#mcp-local-editor-remains-open-when-its-world-closes)
  is proposed for review. The baseline was Atlantis `a62310b` and
  Lemuria `67a9eba`. All 181 hosted tests passed on Intel. The fresh
  universal Debug build had 205 Atlantis, 692 Lemuria and 8 other
  warning lines; exactly the two target sites, once per architecture,
  are gone. Earlier site comparisons skipped paths containing spaces;
  rechecked with full paths, batches 155 to 160 had identical sites.
  Captures are under
  `~/Developer/atlantis-captures/2026-12-05-batch153-mcp-local-editor`.

## Batch 160 checkpoint

- [Batch 160](WarningResolutionArchive.md#batch-160-adopt-external-removals)
  makes World Variables, Events and Aliases adopt an external removal of
  a value they loaded, instead of
  [restoring removed variables](DiscoveredBugs.md#world-variables-can-restore-removed-preferences)
  or [collections](DiscoveredBugs.md#events-and-aliases-can-restore-removed-collections).
  A world that never had the value keeps its first draft. The baseline
  was Atlantis `6fc441c` and Lemuria `67a9eba`. The two removal tests
  failed before the change, and the two first-draft tests passed before
  and after. All 179 hosted tests passed on Intel afterward. The fresh
  universal Debug build had 209 Atlantis, 692 Lemuria and 8 other
  warning lines, with the same Atlantis sites. Captures are under
  `~/Developer/atlantis-captures/2026-12-05-batch160-adopt-removals`.

## Batch 159 checkpoint

- [Batch 159](WarningResolutionArchive.md#batch-159-tab-switch-commits)
  commits the outgoing configuration tab inside a sync update, and the
  Info tab reads every field before saving any, so a
  [tab switch](DiscoveredBugs.md#info-tab-switch-can-save-the-old-description)
  no longer saves the old description or icon. The baseline was
  Atlantis `b45b7b4` and Lemuria `67a9eba`. The two new tests failed
  before the change. All 177 hosted tests passed on Intel afterward.
  The fresh universal Debug build had 209 Atlantis, 692 Lemuria and 8
  other warning lines, with the same Atlantis sites. Captures are under
  `~/Developer/atlantis-captures/2026-12-05-batch159-tab-switch-commit`.

## Batch 158 checkpoint

- [Batch 158](WarningResolutionArchive.md#batch-158-address-book-rebuild)
  reloads the Address Book outline as soon as `setWorldCollection:`
  releases its records, fixing the
  [rebuild crash](DiscoveredBugs.md#rebuilding-the-address-book-can-crash-on-a-world-without-a-uuid).
  The baseline was Atlantis `0297137` and Lemuria `67a9eba`. The new
  test crashed the host before the change with the original stack. All
  176 hosted tests passed on Intel afterward. The fresh universal Debug
  build had 209 Atlantis, 692 Lemuria and 8 other warning lines, with
  the same Atlantis sites. Captures are under
  `~/Developer/atlantis-captures/2026-12-05-batch158-addressbook-rebuild`.

## Batch 157 checkpoint

- [Batch 157](WarningResolutionArchive.md#batch-157-spawns-loader)
  makes the World Spawn editor load the main spawn's weight, activity,
  line limit and status bar without requiring a spawn dictionary, and
  copy each child's status bar. Untouched and focus-loss commits no
  longer reset
  [status bars](DiscoveredBugs.md#opening-spawn-preferences-can-reset-status-bar-visibility)
  or [main view settings](DiscoveredBugs.md#spawns-loses-main-view-settings-without-a-spawn-dictionary),
  and open editors keep
  [runtime toggles](DiscoveredBugs.md#spawns-can-undo-runtime-status-bar-toggles).
  The baseline was Atlantis `0059fa0` and Lemuria `67a9eba`. The seven
  updated tests failed before the change. All 175 hosted tests passed
  on Intel afterward. The fresh universal Debug build had 209 Atlantis,
  692 Lemuria and 8 other warning lines, with the same Atlantis sites.
  Captures are under
  `~/Developer/atlantis-captures/2026-12-05-batch157-spawns-loader`.

## Batch 156 checkpoint

- [Batch 156](WarningResolutionArchive.md#batch-156-saved-codepage-restore)
  restores the World Formatting codepage menu with `unsignedIntValue`
  and saves nothing when no menu item is selected. Untouched commits,
  including the Address Book and World Defaults commits, now keep
  [high-bit codepages](DiscoveredBugs.md#restore-saved-codepages-with-high-bit-ids)
  and IDs missing from the menu. The baseline was Atlantis `31b54aa`
  and Lemuria `67a9eba`. The four updated tests failed before the
  change. All 175 hosted tests passed on Intel afterward. The fresh
  universal Debug build had 209 Atlantis, 692 Lemuria and 8 other
  warning lines by the batch 154 extraction, with the same Atlantis
  sites. Captures are under
  `~/Developer/atlantis-captures/2026-12-05-batch156-codepage-restore`.

## Batch 155 checkpoint

- [Batch 155](WarningResolutionArchive.md#batch-155-saved-encoding-read)
  reads the saved encoding as unsigned during connection setup. The
  signed read sign-extended Core Foundation encodings. Sent and received
  bytes were unaffected, but telnet CHARSET negotiation no longer
  preferred the world's encoding. The
  [codepage entry](DiscoveredBugs.md#restore-saved-codepages-with-high-bit-ids)
  records the probe, and a separate entry records
  [charset names that map to other identifiers](DiscoveredBugs.md#match-negotiated-charset-names-to-foundation-encodings).
  The baseline was Atlantis `538a1ad` and Lemuria `67a9eba`. The new
  loopback test failed four assertions before the change. All 174 hosted
  tests passed on Intel afterward. The fresh universal Debug build had
  209 Atlantis, 692 Lemuria and 8 other warning lines by the batch 154
  extraction, with the same Atlantis sites. Captures are under
  `~/Developer/atlantis-captures/2026-12-05-batch155-encoding-read`.

## Batch 154 checkpoint

- [Batch 154](WarningResolutionArchive.md#batch-154-untouched-preference-commit-characterization)
  adds characterization tests only. They commit world, character and
  global configuration editors without edits and compare every saved
  key. They record the
  [untouched commit rewrites](DiscoveredBugs.md#untouched-commits-rewrite-other-saved-preferences),
  including the [RhostMUSH setting](DiscoveredBugs.md#world-formatting-never-restores-the-rhostmush-setting),
  [implied spawn folders](DiscoveredBugs.md#spawns-saves-implied-parent-folders-as-spawn-records),
  [character main view settings](DiscoveredBugs.md#spawns-loses-main-view-settings-without-a-spawn-dictionary)
  and [character keepalive](DiscoveredBugs.md#character-editors-copy-inherited-keepalive-into-the-character).
  The baseline was Atlantis `cf9f281` and Lemuria `67a9eba`. All 173
  hosted tests passed on Intel. The universal Debug `build` compiles no
  test sources, so its warnings are unchanged by construction. Its fresh
  log has 209 lines naming Atlantis paths, 692 naming Lemuria paths and
  8 others, using a plain `warning:` line extraction that differs from
  the method behind the batch 152 counts. Captures are under
  `~/Developer/atlantis-captures/2026-12-05-batch154-roundtrip`.

## Batch 152 checkpoint

- [Batch 152](WarningResolutionArchive.md#batch-152-world-formatting-configuration)
  migrates the World Formatting loader. Commit `54fe2c7` records the
  [high-bit codepage overwrite](DiscoveredBugs.md#restore-saved-codepages-with-high-bit-ids)
  and leaves the behavior deferred. All 160 hosted baseline tests
  passed. The loader baseline was Atlantis `54fe2c7` and Lemuria
  `67a9eba`. The standalone codepage save test passed. Captures are
  under `/tmp/atlantis-batch152-codepage.uQlTnM` and
  `/tmp/atlantis-batch152-final.mA9BhV`.
- The universal Debug build removed one warning per architecture,
  leaving 239 Atlantis, 692 Lemuria, and nine other warning lines.
  All 161 hosted tests passed on Intel, including selected-codepage
  persistence and editor release.

## Batch 151 checkpoint

- [Batch 151](WarningResolutionArchive.md#batch-151-world-spawn-configuration)
  migrates the World Spawn loader. Commit `da1f071` records the hosted
  test showing that opening and closing the editor can
  [overwrite saved status bar visibility](DiscoveredBugs.md#opening-spawn-preferences-can-reset-status-bar-visibility).
  All 158 hosted tests in the probe passed. The probe patch and smoke
  capture are under `/tmp/atlantis-batch151-spawn-status-probe.QzFa9B`.
- The loader baseline was Atlantis `da1f071` and Lemuria `67a9eba`.
  Sixteen standalone outline, pattern, and removal tests passed before
  and after migration. The first migrated run found an extra retain on
  added records. The failing capture is under
  `/tmp/atlantis-batch151-final.MCFEtR` and the final capture is under
  `/tmp/atlantis-batch151-verified.RUZZO1`.
- All 159 hosted tests passed on Intel. The universal Debug build
  removed one warning per architecture, leaving 241 Atlantis, 692
  Lemuria, and nine other warning lines.

## Batch 150 checkpoint

- [Batch 150](WarningResolutionArchive.md#batch-150-script-action-configuration)
  migrates the script action editor. The baseline was Atlantis
  `323b411` and Lemuria `67a9eba`. The hosted check covers source
  restoration, selected and unavailable languages, and editor release.
  Two standalone expansion checks passed. Captures are under
  `/tmp/atlantis-batch150-baseline.nH00oZ` and
  `/tmp/atlantis-batch150-final.1pnqnD`.
- The universal Debug build removed one warning per architecture,
  leaving 243 Atlantis, 692 Lemuria, and nine other warning lines.
  All 157 hosted tests passed on Intel.

## Batch 149 checkpoint

- [Batch 149](WarningResolutionArchive.md#batch-149-world-variables-and-highlights-configuration)
  migrates the World Variables and Highlights nibs.
  Commit `6c1bb17` records the hosted test showing that World Variables
  [writes back a removed preference](DiscoveredBugs.md#world-variables-can-restore-removed-preferences).
  The behavior fix remains deferred. All 155 hosted baseline tests
  passed. The probe patch and smoke
  capture are under `/tmp/atlantis-batch149-variable-probe.EbAgmj`.
- The loader baseline was Atlantis `6c1bb17` and Lemuria `67a9eba`.
  Nine standalone index checks passed before and after the migration.
  All 156 hosted smoke tests passed on Intel, including persistence,
  view release, and the unchanged bug characterization.
  The universal Debug build removed four warning lines, leaving 245
  Atlantis, 692 Lemuria, and nine other warning lines. The final
  capture is under `/tmp/atlantis-batch149-final.cEj5ok`.

## Batch 148 checkpoint

- [Batch 148](WarningResolutionArchive.md#batch-148-world-main-and-info-configuration)
  migrates the World Main and World Info nib loaders. Commit `b835d39`
  records two hosted tests showing
  [world updates discarding unsaved Info edits](DiscoveredBugs.md#world-info-refresh-can-discard-unsaved-edits).
  The behavior fix is deferred. All 153 hosted baseline tests passed at
  `/tmp/atlantis-batch148-characterization.ZKCovy`.
- The loader baseline was Atlantis `b835d39` and Lemuria `67a9eba`.
  The hosted teardown test checks preference persistence and view
  release. Four standalone Main editor checks passed before and after
  the migration. The universal Debug build removed one warning per
  loader per architecture, leaving 249 Atlantis, 692 Lemuria, and nine
  other warning lines. All 154 hosted tests passed on Intel. The final capture is in
  `/tmp/atlantis-batch148-final.v0mDo7`.

## Batch 147 checkpoint

- [Batch 147](WarningResolutionArchive.md#batch-147-display-status-text-configuration)
  migrates the Display Status Text editor. The baseline was Atlantis
  `668f09b` and Lemuria `67a9eba`. The hosted test verified the default
  destination and restoration of both edited fields before and after
  migration, and verified view release with the new loader. Both
  standalone variable expansion checks passed.
- The fresh universal Debug build removed one warning per architecture,
  leaving 253 Atlantis, 692 Lemuria, and nine other warning lines.
  All 151 hosted smoke tests passed on Intel.
- Captures are under `/tmp/atlantis-batch147-baseline.iNkCLB` and
  `/tmp/atlantis-batch147-final.j2lvMC`.

## Batch 146 checkpoint

- [Batch 146](WarningResolutionArchive.md#batch-146-substitute-text-configuration)
  migrates the Substitute Text loader. A Foundation probe at `9406c22` reproduced an
  [exception when the replacement field is untouched](DiscoveredBugs.md#handle-an-untouched-regex-replacement-field)
  and a register matches. Explicitly empty replacements delete the
  matched text. Commit `1f14bcf` records the regression test and bug.
  The three standalone cases passed before and after migration. The
  hosted test verified restoring the register and replacement on both
  versions and view release on the migrated loader.
- The loader baseline was Atlantis `1f14bcf` and Lemuria `67a9eba`.
  The fresh universal Debug build removed one warning per architecture,
  leaving 255 Atlantis, 692 Lemuria, and nine other warning lines.
  All 150 hosted smoke tests passed on Intel.
  Captures are under `/tmp/atlantis-batch146-baseline.YxXg6Z` and
  `/tmp/atlantis-batch146-final.aRtAoo`.

## Batch 145 checkpoint

- [Batch 145](WarningResolutionArchive.md#batch-145-speak-text-configuration)
  migrates the Speak Text editor. The baseline was Atlantis `2e89da5`
  and Lemuria `67a9eba`. Hosted checks covered the blank default,
  restoring edited text, archive round trips, and view release.
  Two standalone text expansion tests passed.
- The fresh universal Debug build removed one loader warning per
  architecture, leaving 257 Atlantis, 692 Lemuria, and nine other
  warning lines. All 149 hosted smoke tests passed on Intel.
  Captures are under `/tmp/atlantis-batch145-baseline.J0Zvrd`
  and `/tmp/atlantis-batch145-final.vX8mw8`.

## Batch 144 checkpoint

- [Batch 144](WarningResolutionArchive.md#batch-144-action-and-condition-pickers)
  migrates the shared Action and Condition Picker nibs. The baseline was
  Atlantis `743b2a0` and Lemuria `67a9eba`. Four standalone picker
  index tests passed before and after the migration, and the Event
  Editor delegate ownership test passed. The legacy Action Picker probe
  confirmed a [stale sheet callback](DiscoveredBugs.md#action-picker-can-update-an-event-removed-while-its-sheet-is-open).
  Current Event Editor controls use direct menus.
  [Batch 163](WarningResolutionArchive.md#batch-163-legacy-picker-sheets)
  removed the legacy sheets. The probe patch and capture are under
  `/tmp/atlantis-batch144-picker-probe.0L2gXT`.
- The fresh universal Debug build removed both loader warnings on arm64
  and x86_64, leaving 259 Atlantis, 692 Lemuria, and nine other warning
  lines. All 148 hosted smoke tests passed on Intel.
  The final capture is under `/tmp/atlantis-batch144-final.0q6Ysy`.

## Batch 143 checkpoint

- [Batch 143](WarningResolutionArchive.md#batch-143-highlight-text-configuration)
  migrates the Highlight Text editor. The baseline was Atlantis
  `6160c5c` and Lemuria `67a9eba`. The same hosted check verified both
  colors, reopening, and disabling foreground color before and after
  migration. The migrated view released after detaching from its host
  window. The standalone pattern cursor check passed.
- The universal Debug build removed one loader warning per architecture,
  leaving 263 Atlantis, 692 Lemuria, and nine other warning lines.
  All 147 hosted smoke tests passed on Intel.
  Captures are under `/tmp/atlantis-batch143-baseline.qSEDDM` and
  `/tmp/atlantis-batch143-final.SuYkeD`.

## Batch 142 checkpoint

- [Batch 142](WarningResolutionArchive.md#batch-142-complex-and-negated-condition-configuration)
  migrates the Complex and Negated Condition editors. Commit `7bdeef6`
  records the hosted test for the
  [child lost at creation](DiscoveredBugs.md#event-creation-skips-initialization-and-loses-the-world-idle-default).
  The shared creation fix remains deferred. The original hosted probe
  at `7e7dda3` and its isolated smoke capture are under
  `/tmp/atlantis-batch142-complex-probe.bsqVJd`.
- The loader baseline was Atlantis `7bdeef6` and Lemuria `67a9eba`.
  Four standalone index checks passed before and after the change.
  The fresh universal Debug build removed both loader warnings on arm64
  and x86_64, leaving 265 Atlantis, 692 Lemuria, and nine other warning
  lines. All 145 hosted smoke tests passed on Intel, including the
  unchanged creation behavior and nested editor release.
  The final capture is under `/tmp/atlantis-batch142-final.TC4taD`.

## Batch 141 checkpoint

- Increment 5 is through [batch 141](WarningResolutionArchive.md#batch-141-string-match-and-variable-match-configuration).
  Batch 141 first [corrected the Variable Match menu order](DiscoveredBugs.md#align-variable-match-menu-labels-with-their-match-types)
  in a separate commit. The hosted test reproduced four incorrect labels
  on baseline `d16667e` and confirmed that the corrected menu and reopened
  archives agree with the stored exact or substring behavior.
  Captures are under `/tmp/atlantis-batch141-menu-old.hh97ns` and
  `/tmp/atlantis-batch141-menu-fixed.Fzkbk1`. The fresh universal build
  retained all 273 Atlantis warnings. All 142 hosted tests passed.
- The loader baseline was Atlantis `59e0643` and Lemuria `67a9eba`.
  Both standalone popup index checks passed before and after the loader
  change. On the migrated loaders alone, the hosted removal test found
  that discarded condition rows still retained their views. Clearing both
  content references on detachment made row refresh, cancellation, removal,
  and release pass. The failing comparison is in
  `/tmp/atlantis-batch141-verified.ecLAUt`.
- The final fresh universal Debug build removed two nib-loader warnings
  per architecture, leaving 269 Atlantis, 692 Lemuria, and nine other
  warning lines. All 143 hosted smoke tests passed on Intel.
  The build, diagnostic comparison, and smoke capture
  are under `/tmp/atlantis-batch141-final.3F42eT`.

## Batch 140 checkpoint

- Increment 5 is through [batch 140](WarningResolutionArchive.md#batch-140-set-variable-configuration).
  The baseline was Atlantis `be4e0bd` and Lemuria `67a9eba`.
  [Set Variable field validation](DiscoveredBugs.md#handle-missing-set-variable-fields)
  remains deferred. The hosted test verified reopening with the edited
  name, value, and scope before and after the nib-loader change and
  verified view release with the new loader. Both standalone scope checks
  passed before and after the change. All 140 hosted smoke tests passed
  on Intel.
- The fresh universal Debug build removed one nib-loader warning per
  architecture, leaving 273 Atlantis, 692 Lemuria, and nine other warning
  lines. Captures are under `/tmp/atlantis-batch140-old.wYwtCl` and
  `/tmp/atlantis-batch140-final.3hxQg8`.

## Batch 139 checkpoint

- Increment 5 is through [batch 139](WarningResolutionArchive.md#batch-139-timer-and-world-idle-configuration).
  The baseline was Atlantis `d40f59e` and Lemuria `67a9eba`.
  The hosted interval test verified the original defaults from direct
  initialization, editing, reopening, and archive round trips before and
  after the loader changes. It also verified release of all three
  interval editors. All 139 hosted smoke tests passed on Intel, and four
  standalone Computer Idle checks passed.
- The fresh universal Debug build removed both nib-loader warnings on
  arm64 and x86_64, leaving 275 Atlantis, 692 Lemuria, and nine other
  warning lines. Captures are under `/tmp/atlantis-batch139-old.5y8pd4`
  and `/tmp/atlantis-batch139-final.5B1X2p`.

## Batch 138 checkpoint

- Increment 5 is through [batch 138](WarningResolutionArchive.md#batch-138-copy-or-move-to-spawn-configuration).
  The baseline was Atlantis `77d4241` and Lemuria `67a9eba`.
  [Missing destinations](DiscoveredBugs.md#handle-missing-copy-or-move-to-spawn-destinations)
  now skip routing and present a modal alert at most once per launch.
  Explicit destinations, including a saved empty string, retain their
  behavior. The standalone destination test reproduced the baseline
  exception and passed after the fix. The hosted test verified the
  alert, suppression for another action, and editor release. All 139
  hosted smoke tests passed on Intel in the `smoke-final` run.
- The fresh universal Debug build removed one nib-loader warning per
  architecture, leaving 279 Atlantis, 692 Lemuria, and nine other warning
  lines. Captures are under `/tmp/atlantis-batch138-final.Mnun8z`.

## Batch 137 checkpoint

- Increment 5 is through [batch 137](WarningResolutionArchive.md#batch-137-display-notification-configuration).
  The baseline was Atlantis `e9f11ac` and Lemuria `67a9eba`.
  The hosted editor test verified title and body restoration before and
  after the nib-loader change. The updated test also verified view release.
  All 138 hosted smoke tests passed on Intel.
- The fresh universal Debug build removed the nib-loader warning on both
  architectures, leaving 281 Atlantis, 692 Lemuria, and nine other warning
  lines. Captures are under `/tmp/atlantis-batch137-old.standC` and
  `/tmp/atlantis-batch137-final.6fbUxs`.

## Batch 136 checkpoint

- Increment 5 is through [batch 136](WarningResolutionArchive.md#batch-136-delete-all-scrollback-configuration).
  The baseline was Atlantis `ef442e2` and Lemuria `67a9eba`.
  The Delete All Scrollback action's
  [relative target lookup](DiscoveredBugs.md#resolve-relative-targets-in-delete-all-scrollback)
  remains deferred. The hosted test verified that the relative name
  leaves scrollback intact and the full path clears it before and after
  the migration. It also verified editor release with the new loader.
  All 137 hosted smoke tests passed on Intel.
- The fresh universal Debug build removed one nib-loader warning per
  architecture, leaving 283 Atlantis, 692 Lemuria, and nine other warning
  lines. Captures are under `/tmp/atlantis-batch136-probe.x7LQEe` and
  `/tmp/atlantis-batch136-final.MxiKVp`.

## Batch 135 checkpoint

- Increment 5 is through [batch 135](WarningResolutionArchive.md#batch-135-specific-spawn-configuration).
  The baseline was Atlantis `64190c0` and Lemuria `67a9eba`.
  The focused hosted test reopened the configured path and verified exact
  matching against real spawns before and after the loader change. The
  updated test also checked view release after the autorelease pool drained.
  All 136 hosted smoke tests passed on Intel.
- The fresh universal Debug build removed the nib-loader warning on both
  architectures, leaving 285 Atlantis, 692 Lemuria, and nine other warning
  lines. Captures are under `/tmp/atlantis-batch135-old.Fd5WVB` and
  `/tmp/atlantis-batch135-final.4Iofrf`.

## Batch 134 checkpoint

- Increment 5 is through [batch 134](WarningResolutionArchive.md#batch-134-active-spawn-configuration).
  The baseline was Atlantis `e40bb96` and Lemuria `67a9eba`.
  The focused hosted test reproduced the missing chooser on the baseline
  and verified both choices, archive round trips, matching, and view release
  after the repair. All 135 hosted smoke tests passed on Intel.
- The fresh universal Debug build removed the nib-loader warning on both
  architectures and two XIB warnings, leaving 287 Atlantis, 692 Lemuria,
  and nine other warning lines. Captures are under
  `/tmp/atlantis-batch134-old.FbZmw8` and `/tmp/atlantis-batch134-final.cdeMoV`.

## Batch 133 checkpoint

- Increment 5 is through [batch 133](WarningResolutionArchive.md#batch-133-computer-idle-configuration).
  The baseline was Atlantis `551ffe0` with Lemuria `67a9eba`. The
  [condition creation bug](DiscoveredBugs.md#event-creation-skips-initialization-and-loses-the-world-idle-default)
  also applies to Computer Idle. The registry creates a zero-second
  condition that can match immediately. The broader creation fix is
  deferred.
- The batch 133 captures are under `/tmp/atlantis-batch133-baseline.wdStV6`,
  `/tmp/atlantis-batch133-old.r8pZ7B`, and
  `/tmp/atlantis-batch133-final.MheLro`. The registry probe is under
  `/tmp/atlantis-batch133-defaults.6BkQql`. The fresh universal Debug
  build removed one warning on each architecture, leaving 291 Atlantis,
  692 Lemuria, and nine other warning lines. The editor test and four
  standalone idle-reader checks passed before and after the change.
  All 134 hosted smoke tests passed on Intel with the new loader.

## Batch 132 checkpoint

- Increment 5 is through [batch 132](WarningResolutionArchive.md#batch-132-set-spawn-prefix-defaults).
  The baseline was Atlantis `f4642fd` and Lemuria `67a9eba`.
  The fresh universal Debug test build removed the prefix action's
  nib-loader warning on arm64 and x86_64, leaving 293 Atlantis,
  692 Lemuria, and nine other warning lines. Captures are under
  `/tmp/atlantis-batch132.IjHg8I`.
- The Foundation probe confirmed that missing values no longer raise
  an exception. Blank and nonempty prefixes still queue for named
  spawns that have not opened. All 133 hosted smoke tests passed on Intel,
  including the blank defaults, pending prefixes, and clearing a live
  spawn's prefix.

## Batch 131 checkpoint

- Increment 5 is through [batch 131](WarningResolutionArchive.md#batch-131-focus-on-specific-spawn-configuration).
  The baseline was Atlantis `7da73c4` with Lemuria `67a9eba`.
  The fresh universal Debug test build removed the focus action's
  nib-loader warning on arm64 and x86_64, leaving 295 Atlantis,
  692 Lemuria, and nine other warning lines.
- The hosted check reopened the action's editor with its target intact
  and focused a relative spawn before and after the edit. All 132
  hosted smoke tests passed on Intel. Captures are under
  `/tmp/atlantis-batch131-base.CI7NsT` and
  `/tmp/atlantis-batch131-final.DweIqy`.

### Set Spawn Prefix configuration review

The action initializes both fields to nil and displays both as blank.
An untouched field stays nil when the action runs. A Foundation probe
of the production world prefix setter at `f4642fd` confirmed that a
nil path or nil prefix raises an exception on the pending-prefix path
for a spawn that has neither a live descriptor nor a saved record.
The same probe confirmed that an explicitly blank path does nothing
and a blank prefix for a named spawn is stored as an empty string.
The source and output are in `/tmp/atlantis-spawn-prefix-probe.3reZrf`.

The chosen defaults are empty strings. A blank path leaves the world
alone, and a blank prefix for a named spawn sets an empty prefix.
The before-and-after Foundation probes for the action and world setter
are under `/tmp/atlantis-batch132.IjHg8I`.

## Batch 130 checkpoint

- Increment 5 is through [batch 130](WarningResolutionArchive.md#batch-130-line-class-configuration).
  The baseline was Atlantis `ae4b12d` and Lemuria `67a9eba`.
  The fresh universal Debug test build removed the action and condition
  nib-loader warnings on arm64 and x86_64, leaving 297 Atlantis,
  692 Lemuria, and nine other warning lines. A split formatting XIB
  diagnostic was joined for the comparison. Captures are under
  `/tmp/atlantis-batch130.bSLLy4`.
- The hosted regression passed for a new blank action, a legacy archive
  without a class, a saved class, and condition matching. All 131
  hosted smoke tests passed on Intel.

## Batch 129 checkpoint

- Increment 5 is through [batch 129](WarningResolutionArchive.md#batch-129-open-specific-logfile-defaults).
  The baseline was Atlantis `028549a` with Lemuria `67a9eba`.
  The fresh universal Debug build removed the action's nib-loader
  warning for arm64 and x86_64, leaving 301 Atlantis, 692 Lemuria,
  and nine other warning lines. Captures are in
  `/tmp/atlantis-batch129.fTnJQl`.
- The hosted Open Specific Logfile test passed. It verifies the format
  picker and opens a formatted log with the profile's configured
  57-column wrap width. The Options button is absent. All 130 hosted
  smoke tests passed on Intel.

### Line class configuration review

The next candidate is the action and condition line-class configuration
nib loaders. A Foundation probe at `ae4b12d` ran the action's production
method against a nonempty line with an existing class. An unset class
raised `NSInvalidArgumentException` because the attributed-string
operation received a nil value. An explicitly empty string overwrote
the existing class with an empty attribute. A nonempty string replaced
the class normally. The probe isolated the attribute write from
variable expansion. Its source and output are in
`/tmp/atlantis-line-class-probe.Jiauy6`.

The chosen default is an empty string for new actions and archives
without a class. Existing saved values populate the field when edited.
An unset class now has the same effect as an explicitly empty class.
The updated Foundation probe is in `/tmp/atlantis-batch130.bSLLy4`.

## Batch 128 checkpoint

- Increment 5 is through [batch 128](WarningResolutionArchive.md#batch-128-save-and-close-world-notepads).
  The baseline was Atlantis `3a12d39` and Lemuria `67a9eba`.
  The fresh universal Debug build removed the Notepad nib-loader warning
  on both architectures, leaving 303 Atlantis, 692 Lemuria, and nine
  other warning lines. See `/tmp/atlantis-batch128-final.t4dTVe`.
- All 130 hosted smoke tests passed on Intel. Final verification is in
  `/tmp/atlantis-batch128-accepted.26jNq5`.
  The release checks remain deferred to lifecycle hardening.
  See [World Notepad teardown review](#world-notepad-teardown-review).

### Open Specific Logfile options review

The next candidate is the deprecated configuration nib loader in
`Action-OpenLog.m`. Source review found that the action keeps the
options selected in its dialog and passes them to the logger, but its
archive encoder and decoder omit the options. The persisted action
therefore retains the selected format but loses its per-action settings.
The chosen behavior is to remove the action's Options button and
always use the selected format's profile defaults. Existing archives
already omit overrides, so this requires no archive migration.

## Batch 127 checkpoint

- Increment 5 is through [batch 127](WarningResolutionArchive.md#batch-127-per-window-rename-window-sheets).
  The baseline was Atlantis `26c49df` with Lemuria `67a9eba`.
  Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  The fresh Debug test build removed both Rename Window deprecations
  on each architecture, leaving 305 Atlantis, 692 Lemuria, and nine
  other warning lines.
- The legacy standalone AppKit probe showed that the second request
  moved a shared sheet from the first parent to the second. The
  per-window probe retained both parent assignments and delivered
  independent Rename and Cancel responses. Both probes are under
  `/tmp/atlantis-rename-probe.5vzY3V`.
- Both updated hosted runs passed all 129 tests on Intel, including
  independent drafts, Rename, Cancel, and release after closing the
  parent. The final build also removes a Swift type inference warning
  from the new test. The captures are under
  `/tmp/atlantis-batch127.NUmPio` and `/tmp/atlantis-batch127-final.rFtL3m`.

### World Notepad teardown review

The remaining `WorldNotesView.m` nib-loader warning overlaps world
teardown. A hosted probe at `3a12d39` found that closing a world removes
its Notepad when it is nested under the main spawn. With the Notepad
placed in a separate window through Lemuria's per-view placement key,
the Notepad stayed registered and attached after `closeAndRemove`.
The probe kept the world alive for cleanup. The view's unretained
world reference is read by its editing and close callbacks.

The user approved saving and closing the Notepad through Lemuria during
world shutdown, including when it is detached. The regression covers
final text persistence, removal, and a surviving unrelated world.
Controller release was deferred with Lemuria lifecycle hardening.
The original probe sources and results are
in `/tmp/atlantis-notepad-probe.9wdVGi`.

The fresh universal build reduced Atlantis
diagnostics from 305 to 303 warning lines. The hosted regression
verified that both placements close, save the latest draft to a
disposable world archive, and leave an unrelated world registered.
Both controller-release assertions failed with Lemuria `67a9eba`.
The same release assertions also fail on Atlantis `3a12d39`, where
the detached Notepad additionally remains registered and attached.
Captures are in `/tmp/atlantis-batch128-base.ZGzkWP` and
`/tmp/atlantis-batch128-final.t4dTVe`.

Lemuria's deferred `c722a67` balances the tab-item allocations in both
sidebar displays. A diagnostic build used that revision in an isolated
checkout under `/tmp/atlantis-batch128-lemuria.B0WWdz`. The focused
hosted runs against both dependency revisions and the full run with
`c722a67` encountered an out-of-range toolbar item removal in
`ToolbarSearch.m` during teardown. The paired lifecycle research at
Atlantis `c532921` documents a toolbar detachment repair in `b20ac2f`
as well as the Lemuria change. The workplan still defers those repairs.

## Batch 126 checkpoint

- Increment 5 is through [batch 126](WarningResolutionArchive.md#batch-126-formatted-log-options-nib-ownership).
  The baseline was Atlantis `260cca6` with Lemuria `67a9eba`.
  Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  The fresh Debug test build removed the formatted log options nib
  warning on both architectures, leaving 309 Atlantis, 692 Lemuria,
  and nine other warning lines.
- All 128 hosted smoke tests passed on Intel before and after the edit,
  including Cancel and accept after reopening the formatted options
  dialog. The standalone modal-response probe passed before and after,
  and all eight focused log checks passed on the updated source.
  Captures are under `/tmp/atlantis-batch126-base.zcLoG2` and
  `/tmp/atlantis-batch126-final.Kd4DpR`.

## Batch 125 checkpoint

- Increment 5 is through [batch 125](WarningResolutionArchive.md#batch-125-log-save-dialog-nib-ownership).
  The baseline was Atlantis `338f9d9` with Lemuria `67a9eba`.
  The fresh universal Debug build removed the log save dialog's
  deprecated nib loader warning on arm64 and x86_64. Counts are
  311 Atlantis, 692 Lemuria, and nine other warning lines.
- The hosted save dialog test verifies that the opener remains alive
  through presentation and releases after Cancel. All 127 hosted smoke
  tests passed on Intel, and eight focused standalone log checks passed. The build, diagnostics, and hosted
  capture are under `/tmp/atlantis-batch125.ZCizdf`.

## Batch 124 checkpoint

- Increment 5 is through [batch 124](WarningResolutionArchive.md#batch-124-log-dialog-and-progress-sheet-parent).
  Baseline Atlantis `549aea7` and Lemuria `67a9eba` had 317 Atlantis
  warning lines. The fresh universal build removed the two progress
  sheet deprecation sites on arm64 and x86_64, leaving 313 Atlantis,
  692 Lemuria, and nine other warning lines.
- The legacy progress sheet raised an exception without a key window.
  The parented hosted baseline passed presentation, Cancel, and close.
  The updated guard rejects an invalid world or window before opening the
  dialog, and the progress test passes with the same explicit parent and
  no key window. Baseline captures are under
  `/tmp/atlantis-batch123-final.OP9xzS`. All 127 hosted smoke tests passed
  on Intel, and eight focused standalone log checks passed. The final
  captures are under `/tmp/atlantis-log-window-guard.02WL45`.

## Batch 123 checkpoint

- Increment 5 is through [batch 123](WarningResolutionArchive.md#batch-123-canceling-scrollback-exports).
  The baseline was Atlantis `7825cfe` with Lemuria `67a9eba`. The
  [scrollback export fix](DiscoveredBugs.md#preserve-the-destination-when-canceling-scrollback-log-export)
  stages log output and defers HTML stylesheet creation until scrollback
  writing succeeds. The fresh Debug build compiled arm64 and x86_64 with
  317 Atlantis, 692 Lemuria, and nine other warning lines.
- All 125 hosted smoke tests passed on Intel, including exact destination
  bytes, lock and conflict checks, canceled HTML export, and stylesheet
  collision rejection. Nine focused standalone log and stylesheet checks
  passed. Captures are under `/tmp/atlantis-batch123-final.OP9xzS`.

## Batch 122 checkpoint

- Increment 5 is through
  [batch 122](WarningResolutionArchive.md#batch-122-outgoing-punctuation-encoding).
  The Atlantis baseline was `706120f` with Lemuria `67a9eba`. The fresh
  universal Debug build removed six deprecated C-string conversion sites
  on each architecture, reducing Atlantis warning lines from 329 to 317.
  Lemuria held at 692 lines for this batch. Its scrollback fix removed two
  lines since batch 121. The other nine warning lines were unchanged.
- Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  The build logs and numbered warning extracts are under
  `/tmp/atlantis-batch122-base.oe4eRh` and
  `/tmp/atlantis-batch122-final.XdUSxV`. The outgoing punctuation probe
  passed against the baseline and current source with exact ASCII and
  UTF-8 byte assertions. All 17 numeric aliases matched.
- All 121 hosted smoke tests passed on Intel before and after the change.
  Each capture directory contains `smoke/test.log`, `smoke/capture.json`,
  and `smoke/Smoke.xcresult`. The standalone run completed 180 checks on
  the baseline and 181 after the change, with one sandbox pasteboard
  error in each run. The isolated pasteboard check passed in the macOS
  user session. See `standalone.log`, `outgoing-punctuation.log`, and
  the final capture's `pasteboard.log`.
- Lemuria lifecycle hardening is deferred to a separate work item as
  recorded in the [workplan](WarningResolutionWorkplan.md#remaining-increment-order).
  The MUSH Text Editor migration still awaits review. Check usage and
  consult a fresh warning capture before selecting another batch.

## Batch 121 checkpoint

- Increment 5 is through
  [batch 121](WarningResolutionArchive.md#batch-121-about-window-nib-loading).
  The baseline revision was `b05b476`. The fresh universal Debug capture at
  `/tmp/atlantis-batch121.DExYXK/build.log` removed two Atlantis warning lines,
  leaving 329 Atlantis lines and 694 Lemuria lines. The other nine diagnostic
  lines were unchanged.
- Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 121 Intel hosted smoke tests passed before and after migration,
  including `ApplicationSmokeTests/testAboutWindowReopensWithBuildInformationAndCredits`.
  The hosted captures are in `baseline-gui` and `smoke` under
  `/tmp/atlantis-batch121.DExYXK`. The standalone suite passed 179 checks
  in the sandbox. The isolated pasteboard check passed in the macOS user
  session on rerun, completing the 180 checks. All 17 numeric aliases matched.
- The next proposed migration is the [MUSH Text Editor nib loader](#mush-text-editor-ownership-review).
  The investigation and [repair plan](#proposed-mush-editor-repair-plan) are
  documented. Implementation awaits approval. The batch 121 commit is
  `e2d3261`.

### MUSH Text Editor ownership review

The [editor initializer](../Misc/MUSHTextEditor.m) loads the nib before
clearing its font, ruler, and layout manager references. The owner's
`awakeFromNib` invokes `setupForWorld:nil`, which sets those references.
Clearing the references loses the editor's ownership of the objects created
during setup. The next open can create a second ruler and layout manager
because the controller sees a nil ruler. The deallocator also calls
`[super dealloc]` before reading its ivars.

Hosted probes at `e2d3261` confirmed that the first open replaces the startup
ruler and layout manager. Weak references survived autorelease pool drainage
after the original ruler lost its superview and the original manager lost
its text storage. Closing and reopening reused the replacements. Closing the
editor and removing its world still left the editor holding that world.
Reopening with a nil world cleared the reference.

Evidence is under `/tmp/atlantis-mush-ownership.glxzzR`. An AddressSanitizer
hosted run under `/tmp/atlantis-mush-asan.Kpt436` passed open, text conversion,
and three close/reopen cycles. These runs kept the shared controller alive.
Final controller deallocation remains untested at runtime. Clang's ownership
checker reported the ivar read after `[super dealloc]` in `analysis.log`.
Its `RDMUSHTextView.log` also reports the copied cursor image's outstanding
allocation reference.

The temporary probes were removed from the checkout after building.
The ASan probe source remains at `/tmp/atlantis-mush-asan.Kpt436/probe.swift`.
Its selected test is `MUSHLifetimeDiagnostics/testSharedWindowLifecycle`.
The earlier probe selected
`MUSHOwnershipProbe/testStartupObjectsAndWorldRetention`.
Both hosted runs passed one test on Intel. The earlier build compiled arm64
and x86_64, and the ASan build compiled x86_64 with
`-enableAddressSanitizer YES ONLY_ACTIVE_ARCH=YES`.
Each capture contains `hosted/test.log`, `hosted/capture.json`, and
`hosted/Smoke.xcresult`. Temporary artifacts can disappear. Recreate the
assertions from this record if the directories are unavailable.

To rerun the existing ASan products while they remain available, use full
Xcode and the disposable-profile smoke runner:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 Tests/Smoke/run.py \
  /tmp/atlantis-mush-asan.Kpt436/dd/Build/Products/Atlantis_macosx26.5-x86_64.xctestrun \
  /tmp/atlantis-mush-asan-rerun \
  --build-log /tmp/atlantis-mush-asan.Kpt436/build.log --revision e2d3261
```

Choose a new output directory for each run. GUI execution requires the
current macOS user session. The selected test checks retained detached
objects, text conversion, and three reopen cycles. It provides no runtime
coverage of the destructor. The [bug log](DiscoveredBugs.md#mush-text-editor-loses-startup-objects-and-reads-ivars-after-deallocation)
tracks that remaining gap and the separate cursor image leak.

### Proposed MUSH editor repair plan

**Decision (2026-12-05): the owner approved a reduced plan instead of the
six steps below.** The steps remain as reference. Implement it as one
batch:

- Add hosted tests with weak references, following the Address Book
  (batch 161) and MCP Local Editor (batch 153) loader migrations. Cover
  first open, close and reopen, text conversion, and release of a
  disposable controller after its autorelease pool drains.
- Remove the nil assignments in `init` that discard the objects
  `awakeFromNib` creates. Move `[super dealloc]` to the end of
  `dealloc`. Release the copied cursor image in `recolorCursor`.
- Migrate the deprecated nib loader with balanced top-level object
  ownership.
- Confirm with Clang's static analyzer that the destructor read and the
  cursor image leak are gone. Run AddressSanitizer only if the release
  test shows a problem. Skip the separate Instruments tracing.
- Log any further ownership findings in `DiscoveredBugs.md` rather than
  expanding the batch, under the
  [triage rule](WarningResolutionWorkplan.md#review-and-verification-rules).

1. Preserve reproducible baseline probes in hosted XCTest coverage. Use a
   disposable controller, temporary world preferences, and autorelease pools.
   Record weak references to the controller, window, original and active rulers,
   layout managers, and world. Cover startup, first open, text conversion,
   reopening, world switching, and closing the world while the editor holds
   a draft. Verify existing draft and palette behavior before changing ownership.
2. Exercise final controller release in its own hosted AddressSanitizer run.
   Close the disposable window and drop all test-owned strong references before
   draining the pool. Capture the allocation, deallocation, and invalid-read
   stacks if the current destructor fails. If the controller survives, trace
   remaining window/controller ownership with Instruments Allocations or
   reference tracking before changing the test. Use weak references for release
   assertions. Retain counts alone cannot establish correctness.
3. Fix initialization and teardown as a distinct ownership change. Let zeroed
   allocation state provide the initial nil values, and preserve objects created
   by `awakeFromNib` when nib loading returns. Release the editor's owned world,
   font, layout manager, and ruler before calling `[super dealloc]` last.
   Account for the text system's manager ownership and the scroll view's ruler
   ownership. Verify that the original objects stay installed on first open,
   replacements occur only when intended, and the disposable controller and
   its owned graph release after pool drainage. Check notification cleanup for
   the ruler. Keep world retention through close consistent with the existing
   reusable editor and draft behavior, pending a separate product decision.
4. Fix the cursor image allocation reference in a separate small change.
   Balance the copied image after cursor construction. Exercise repeated cursor
   rebuilds and background changes, then verify cursor and image release using
   allocation tracking. Confirm the cursor remains usable after the local image
   reference is released. Rerun Clang's retain-count analysis.
5. Migrate the deprecated nib loader after ownership verification. Trace every
   top-level nib object and the inherited strong `window` property. Use the
   supported bundle loader with balanced ownership and check failed loading.
   Repeat first-open, close/reopen, conversion, and final-release assertions.
6. Before each commit, rerun focused baseline assertions and static analysis,
   plus hosted AddressSanitizer coverage for teardown. Then run the shared
   hosted smoke suite, standalone warning tests, and a fresh universal warning
   comparison with Lemuria included. Save logs and result bundles outside the
   checkout. Update this handoff with observed results and any residual
   retention. Stop for review if testing exposes additional lifecycle behavior
   changes. Commit each verified repair separately before resuming warning
   batches.

## Batch 120 checkpoint

- Increment 5 is through
  [batch 120](WarningResolutionArchive.md#batch-120-upload-panel-ownership).
  The fresh Debug warning capture is
  `/tmp/atlantis-upload-panel-fix.OO9QeF/fresh.log`. It removed eight
  Atlantis warning lines, leaving 331 Atlantis lines and 694 Lemuria lines.
- The final universal build and 180 standalone tests passed. The 120
  Intel hosted smoke tests include the upload panel ownership checks.
  The hosted capture is under
  `/tmp/atlantis-upload-panel-fix.OO9QeF/final-smoke`.
- Work paused by request at the end of this batch.

## Batch 119 checkpoint

- Increment 5 is through
  [batch 119](WarningResolutionArchive.md#batch-119-formatted-uploader-text).
  The fresh universal Debug baseline is `/tmp/atlantis-batch119.emgRj0/build.log`.
  The separately approved upload startup fix at `5eb1094` removed four
  Atlantis warning lines. Batch 119 removed two more, leaving 339
  Atlantis lines and 694 Lemuria lines.
- The byte comparison passed at `5eb1094` and after the edit. The blank
  line probe reproduced a buffer underflow under AddressSanitizer and
  passed after the bounded trim. Xcode 26.6 (17F113) and macOS SDK 26.5
  compiled arm64 and x86_64. All 179 standalone tests, 17 numeric alias
  checks, and 118 Intel hosted smoke tests passed. Smoke results under
  `/tmp/atlantis-batch119.emgRj0/smoke` record the pre-commit revision `5eb1094`.
- Check current usage before choosing the next deprecated API batch.

### Address Book confirmation review

The Address Book confirmation review started at `0597486` after
batch 114. The migration in `Worlds/AddressBook.m` is pending a decision
on obsolete confirmations. Its legacy sheet passes an unretained
`AddressBookRecord` through `contextInfo`. The duplicate connection,
world removal, and character removal paths share the sheet helper.

The hosted probe used `AddressBookTests.withAddressBook` and the real
**Remove World?** sheet:

1. Select the fixture world and keep a zeroing weak reference to its
   outline record inside an autorelease pool.
2. Invoke `removeWorld:` and verify the sheet is attached.
3. With the sheet open, call `setWorldCollection:` with an empty
   disposable collection and drain the pool.
4. Verify the sheet is still attached. The weak record reference is
   already nil.
5. Cancel the sheet. The probe never submitted Yes, so it established
   the lifetime gap without observing a crash.

Collection replacement was a direct code call. No ordinary UI workflow
has been reproduced. The temporary test was removed from the checkout.
If the temporary artifacts are still available, see
`/tmp/atlantis-address-book-review.y78Bml/probe-test.swift` and
`/tmp/atlantis-address-book-review.y78Bml/baseline/test.log`.

#### Decision: cancel pending confirmations on collection replacement

Decided 2026-12-05. `setWorldCollection:` cancels any pending
confirmation before it releases the old records. The migrated completion
handler also captures its record strongly. This is an interim fix for
the warning effort. It aims for a stable, modern baseline. A later
architectural refactor of the Address Book is planned and may replace
this design.

Implementation requirements:

- Keep a reference to the attached alert so that `setWorldCollection:`
  can end its sheet.
- End the sheet with the No return code. Never use the Yes code. The
  completion handler still runs and must treat this result as a no-op.
- Cancel before `removeAllObjects`, so the handler runs while the old
  records are still alive.
- Capture the record strongly in the completion block instead of passing
  an unretained `contextInfo` pointer.

Consequences:

- The fix closes the only path known to release records while a sheet is
  attached. In the shipping app, both callers of `setWorldCollection:`
  run immediately after creating the Address Book, in
  `-[RDAtlantisMainController loadWorlds]` and `addressBook:`. Neither
  call can coincide with a sheet. Only direct calls, such as hosted
  tests, reach the race.
- Collection replacement does not cover other paths. If a future change
  removes a world or character record another way while a sheet is open,
  such as a scripting command, the strongly held record could act on a
  world that is no longer in the collection. It would not crash. A
  membership check on completion was the rejected alternative. Add it
  then, or let the planned refactor tie confirmations to the active
  model.
- `refreshWorldCollection` only adds records, so it needs no
  cancellation. Character removal is reachable only through the
  Address Book's own sheet.

[Batch 166](WarningResolutionArchive.md#batch-166-address-book-confirmation-sheets)
implemented this decision.

Verification for the migration: ordinary Yes and No for duplicate
connection, world removal and character removal. Also verify that
replacing the collection while a sheet is attached closes the sheet
without removing or connecting anything, and that the old record is
released once the sheet closes.

## Batch 118 checkpoint

- Increment 5 is through
  [batch 118](WarningResolutionArchive.md#batch-118-sound-action-configuration-lifecycle).
  The fresh universal Debug baseline is `/tmp/atlantis-batch118.zBJWta/build.log`.
  At `1fa4c35`, it removed two Atlantis warning lines compared with
  batch 117, leaving 345 Atlantis lines and 694 Lemuria lines.
- Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 171 standalone tests, 17 numeric alias checks, and 118 Intel
  hosted smoke tests passed. Smoke results under `/tmp/atlantis-batch118.zBJWta/smoke`
  include the three Sound configuration lifecycle tests.
- Check current usage before choosing the next deprecated API batch.

## Batch 117 checkpoint

- Increment 5 is through
  [batch 117](WarningResolutionArchive.md#batch-117-play-sound-file-picker).
  The fresh universal Debug baseline is `/tmp/atlantis-batch117.wwnA8G/build.log`.
  Compared with batch 116, it removed six Atlantis warning lines,
  leaving 347 Atlantis lines and 694 Lemuria lines.
- The sound panel probe passed at `834a4c7` and after the edit.
  Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  The full standalone run passed 169 tests. The two existing sound
  completion tests passed on rerun after updating their selector and URL
  fixture. All 17 numeric alias checks and 115 Intel hosted smoke tests
  passed. Smoke results under `/tmp/atlantis-batch117.wwnA8G/smoke`
  record the pre-commit revision `834a4c7`.
- The Play Sound follow-ups track
  [decode failures](DiscoveredBugs.md#preserve-the-working-sound-when-a-selected-file-cannot-decode)
  and [modern formats](DiscoveredBugs.md#expand-play-sound-to-modern-audio-file-formats).
- Check current usage before choosing the next deprecated API batch.

## Batch 116 checkpoint

- Increment 5 is through
  [batch 116](WarningResolutionArchive.md#batch-116-about-box-credits).
  The fresh universal Debug baseline is `/tmp/atlantis-batch116.jxSkVC/build.log`.
  Compared with batch 115, it removed two Atlantis warning lines,
  leaving 353 Atlantis lines and 694 Lemuria lines.
- The credits probe passed at `b9288ec` and after the edit. Xcode 26.6
  (17F113) and macOS SDK 26.5 compiled arm64 and x86_64. All 170
  standalone tests, 17 numeric alias checks, and 115 Intel hosted smoke
  tests passed. Smoke results under `/tmp/atlantis-batch116.jxSkVC/smoke` record the
  pre-commit revision `b9288ec`.
- Check current usage before choosing the next deprecated API batch.

## Batch 115 checkpoint

- Increment 5 is through
  [batch 115](WarningResolutionArchive.md#batch-115-spawn-divider-background).
  The fresh universal Debug baseline is `/tmp/atlantis-batch115.V0EArJ/build.log`.
  Compared with batch 114, it removed two Atlantis warning lines,
  leaving 355 Atlantis lines and 694 Lemuria lines.
- The divider asset assertions passed at `0597486` and after the edit.
  Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 169 standalone tests, 17 numeric alias checks, and 115 Intel
  hosted smoke tests passed. Smoke results under
  `/tmp/atlantis-batch115.V0EArJ/smoke` record the pre-commit revision
  `0597486`.
- Check current usage before choosing the next deprecated API batch.

## Batch 114 checkpoint

- Increment 5 is through
  [batch 114](WarningResolutionArchive.md#batch-114-spawn-removal-sheet).
  The fresh universal Debug baseline is `/tmp/atlantis-batch114.DCrmhJ/build.log`.
  Compared with batch 113, it removed six Atlantis warning lines,
  leaving 357 Atlantis lines and 694 Lemuria lines.
- The same five focused cases passed at `db8db8a` and after migration.
  Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 168 standalone tests passed across the suite and a rerun of the
  six format checks after removal of the obsolete spawn formatter probe.
  All 17 numeric alias checks and 115 Intel hosted smoke tests passed.
  Smoke results under `/tmp/atlantis-batch114.DCrmhJ/smoke` record the
  pre-commit revision `db8db8a`.
- The [toolbar icon picker migration](DiscoveredBugs.md#preserve-the-toolbar-icon-when-a-selected-file-is-invalid)
  is deferred pending image validation.
- Check current usage before choosing the next deprecated API batch.

## Batch 113 checkpoint

- Increment 5 is through
  [batch 113](WarningResolutionArchive.md#batch-113-quit-confirmation-alert).
  The fresh universal Debug baseline is `/tmp/atlantis-batch113.kjEMHL/build.log`.
  Compared with batch 112, it removed four Atlantis warning lines,
  leaving 363 Atlantis lines and 694 Lemuria lines.
- The quit response test passed at `7959305` and after the edit. The AppKit
  probe verified both button responses and the expected key equivalents.
  Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 167 standalone tests, 17 numeric alias checks, and 114 Intel
  hosted smoke tests passed.
  Smoke results are under `/tmp/atlantis-batch113.kjEMHL/smoke` and
  record the pre-commit revision `7959305`.
- The [toolbar icon picker migration](DiscoveredBugs.md#preserve-the-toolbar-icon-when-a-selected-file-is-invalid)
  is deferred pending image validation.
- Check current usage before choosing the next deprecated API batch.

## Batch 112 checkpoint

- Increment 5 is through
  [batch 112](WarningResolutionArchive.md#batch-112-toolbar-nib-loading).
  The fresh universal Debug baseline is `/tmp/atlantis-batch112.XzAZ4v/build.log`.
  Compared with batch 111, it removed four Atlantis warning lines,
  leaving 367 Atlantis lines and 694 Lemuria lines.
- The ownership probe passed at `95eb9de` and after the edit. Xcode 26.6
  (17F113) and macOS SDK 26.5 compiled arm64 and x86_64. The standalone
  run passed 166 tests, and the new test passed on rerun after its fixture
  was corrected to accept a null output argument. All 17 numeric alias
  checks and 114 Intel hosted smoke tests passed. Smoke results are under
  `/tmp/atlantis-batch112.XzAZ4v/smoke` and record the pre-commit revision
  `95eb9de`.
- The [toolbar icon picker migration](DiscoveredBugs.md#preserve-the-toolbar-icon-when-a-selected-file-is-invalid)
  is deferred pending image validation.
- Check current usage before choosing the next deprecated API batch.

## Batch 111 checkpoint

- Increment 5 is through
  [batch 111](WarningResolutionArchive.md#batch-111-toolbar-view-sizing).
  The fresh universal Debug baseline is `/tmp/atlantis-batch111.ZlIf2E/build.log`.
  Compared with the fresh build at `f30fbce`, it removed eight Atlantis
  warning lines, leaving 371 Atlantis lines and 694 Lemuria lines.
- The standalone sizing check and hosted resize check passed before and
  after the edit. Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64
  and x86_64. All 166 standalone tests, 17 numeric alias checks, and 113
  Intel hosted smoke tests passed. The smoke results are under
  `/tmp/atlantis-batch111.ZlIf2E/smoke` and record the pre-commit revision
  `f30fbce`.
- Check current usage before choosing the next deprecated API batch.

## Batch 110 checkpoint

- Increment 5 is through
  [batch 110](WarningResolutionArchive.md#batch-110-main-toolbar-items).
  The fresh universal Debug baseline is `/tmp/atlantis-batch110.KqsAAs/build.log`.
  Compared with `fba1bbd`, it removed six Atlantis warning lines,
  leaving 379 Atlantis lines and 694 Lemuria lines.
- The focused AppKit test passed before and after the edit. Xcode 26.6
  (17F113) and macOS SDK 26.5 compiled arm64 and x86_64. All 165
  standalone tests and 17 numeric alias checks passed, including the
  current-user rerun of the pasteboard test. All 110 Intel hosted smoke
  tests passed. Results are under `/tmp/atlantis-batch110.KqsAAs/smoke-final`.
  The sandboxed smoke attempt could not reach the XCTest helper.
  The capture records the pre-commit revision `fba1bbd`.
- Check current usage before choosing the next deprecated API batch.

## Batch 109 checkpoint

- Increment 5 is through
  [batch 109](WarningResolutionArchive.md#batch-109-html-logfile-options).
  The fresh universal Debug baseline is `/tmp/atlantis-batch109.uGoD1l/build.log`.
  Compared with `fd031f9`, it removed two Atlantis deprecation lines,
  leaving 385 Atlantis lines and 694 Lemuria lines.
- The AppKit probe reproduced the stuck modal before the edit and passed
  after the edit. The standalone response check passed before and after.
  Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 164 standalone tests, 17 numeric alias checks, and 110 hosted smoke
  tests on Intel passed. The final smoke results are under
  `/tmp/atlantis-batch109.uGoD1l/smoke-final`. The capture records the
  pre-commit revision `fd031f9`.
- Check current usage before choosing the next deprecated API batch.

## Batch 108 checkpoint

- Increment 5 is through
  [batch 108](WarningResolutionArchive.md#batch-108-close-logs-sheet).
  The fresh universal Debug baseline is `/tmp/atlantis-batch108.KX8fqj/build.log`.
  Compared with `6402775`, it removed four Atlantis deprecation lines,
  leaving 387 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- All four focused checks passed before and after the edit. Xcode 26.6
  (17F113) and macOS SDK 26.5 compiled arm64 and x86_64. All 164
  standalone tests, 17 numeric alias checks, and 109 hosted smoke tests
  on Intel passed. The final smoke results are under
  `/tmp/atlantis-batch108.KX8fqj/smoke-final`. The capture records the
  pre-commit revision `6402775`.
- Check current usage before choosing the next deprecated API batch.

## Batch 107 checkpoint

- Increment 5 is through
  [batch 107](WarningResolutionArchive.md#batch-107-log-timestamps).
  The fresh universal Debug baseline is `/tmp/atlantis-batch107.C8Crh0/build.log`.
  Compared with `9bc16f0`, it removed six Atlantis deprecation lines,
  leaving 391 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- The focused exact-output probe passed before and after the edit.
  The first standalone run passed 163 tests. The formatted-log wrap
  probe needed to include the shared timestamp method. Its two
  affected assertions and all other wrap cases passed on rerun.
- Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 17 numeric alias checks and 108 hosted smoke tests on Intel passed.
  The smoke results are under `/tmp/atlantis-batch107.C8Crh0/smoke`.
  The capture records the pre-commit revision `9bc16f0`.
- Check current usage before choosing the next deprecated API batch.

## Batch 106 checkpoint

- Increment 5 is through
  [batch 106](WarningResolutionArchive.md#batch-106-world-archive-loading).
  The fresh universal Debug baseline is `/tmp/atlantis-batch106.oXOcAu/build.log`.
  Compared with `572296b`, it removed two Atlantis deprecation lines,
  leaving 397 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- The legacy archive probe passed on `572296b` and after the edit.
  The rejection probe passed after the edit. The first standalone run
  passed 160 tests and exposed a stale method extraction in the world
  count probe. After updating the extraction, all seven world probes
  passed, including the two new archive checks.
- Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 17 numeric alias checks and 108 hosted smoke tests on Intel passed.
  The smoke results are under `/tmp/atlantis-batch106.oXOcAu/smoke`.
  The capture records the pre-commit revision `572296b`.
- Check current usage before choosing the next deprecated API batch.

## Batch 105 checkpoint

- Increment 5 is through
  [batch 105](WarningResolutionArchive.md#batch-105-file-removal).
  The fresh universal Debug baseline is `/tmp/atlantis-batch105.25hIKC/build.log`.
  Compared with `271d20b`, it removed four Atlantis deprecation lines,
  leaving 399 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- Both focused tests passed before and after the edit. Xcode 26.6
  (17F113) and macOS SDK 26.5 compiled arm64 and x86_64. All 161
  standalone tests, 17 numeric alias checks, and 106 hosted smoke tests
  on Intel passed. The smoke results are under
  `/tmp/atlantis-batch105.25hIKC/smoke`. The capture records the
  pre-commit revision `271d20b`.
- Check current usage before choosing the next deprecated API batch.

## Batch 104 checkpoint

- Increment 5 is through
  [batch 104](WarningResolutionArchive.md#batch-104-log-command-filename-declaration).
  The fresh universal Debug baseline is `/tmp/atlantis-batch104.z8er93/build.log`.
  Compared with `0a374f4`, it removed two Atlantis deprecation lines,
  leaving 403 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 160 standalone tests, 17 numeric alias checks, and 106 hosted
  smoke tests on Intel passed. The standalone pasteboard test needed
  a current-user rerun to access the isolated pasteboard service.
  The smoke results are under `/tmp/atlantis-batch104.z8er93/smoke`.
  The capture records the pre-commit revision `0a374f4`.
- Check current usage before choosing the next deprecated API batch.

## Batch 103 checkpoint

- Increment 5 is through
  [batch 103](WarningResolutionArchive.md#batch-103-address-book-row-selection).
  The fresh universal Debug baseline is `/tmp/atlantis-batch103.Ffvbvr/build.log`.
  Compared with `cd44cbf`, it removed eight Atlantis deprecation lines,
  leaving 405 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- All 12 focused checks passed before and after the edit. Xcode 26.6
  (17F113) and macOS SDK 26.5 compiled arm64 and x86_64. All 160
  standalone tests, 17 numeric alias checks, and 106 hosted smoke tests
  on Intel passed. The smoke log, capture, and result bundle are under
  `/tmp/atlantis-batch103.Ffvbvr/smoke`. The capture records the pre-commit revision `cd44cbf`.
- Check current usage before choosing the next deprecated API batch.

## Batch 102 checkpoint

- Increment 5 is through
  [batch 102](WarningResolutionArchive.md#batch-102-world-spawn-editor-row-selection).
  The fresh universal Debug baseline is `/tmp/atlantis-batch102.6pZ1iw/build.log`.
  Compared with `5e10e88`, it removed eight Atlantis deprecation lines,
  leaving 413 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- All 14 focused checks passed before and after the edit. Xcode
  26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 160 standalone tests, 17 numeric alias checks, and 106 hosted
  smoke tests on Intel passed. The smoke log, capture, and result
  bundle are under `/tmp/atlantis-batch102.6pZ1iw/smoke`.
  The capture records the pre-commit revision `5e10e88`.
- Check current usage before choosing the next deprecated API batch.
  Consult the [issue reconciliation](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches)
  for reports that overlap the remaining warnings.

## Batch 101 checkpoint

- Increment 5 is through
  [batch 101](WarningResolutionArchive.md#batch-101-html-color-conversion).
  The fresh universal Debug baseline is `/tmp/atlantis-batch101.JhabtI/build.log`.
  Compared with `b2bc760`, it removed four Atlantis deprecation lines,
  leaving 421 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- The focused CSS color comparison passed before and after the edit.
  Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 160 standalone tests, 17 numeric alias checks, and 106 hosted
  smoke tests on Intel passed. The smoke log, capture, and result
  bundle are under `/tmp/atlantis-batch101.JhabtI/smoke`.
  The capture records the pre-commit revision `b2bc760`.
- Check current usage before choosing the next deprecated API batch.
  Consult the [issue reconciliation](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches)
  for reports that overlap the remaining warnings.

## Batch 100 checkpoint

- Increment 5 is through
  [batch 100](WarningResolutionArchive.md#batch-100-i-beam-cursor-registration).
  The fresh universal Debug baseline is `/tmp/atlantis-batch100.e0dtu0/build.log`.
  Compared with `4f1a472`, it removed four Atlantis deprecation lines,
  leaving 425 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- The focused AppKit cursor test passed before and after the edit. Xcode
  26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 159 standalone tests, 17 numeric alias checks, and 106 hosted
  smoke tests on Intel passed. The smoke log, capture, and result
  bundle are under `/tmp/atlantis-batch100.e0dtu0/smoke`.
  The capture records the pre-commit revision `4f1a472`.
- Check current usage before choosing the next deprecated API batch.
  Consult the [issue reconciliation](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches)
  for reports that overlap the remaining warnings.

## Batch 99 checkpoint

- Increment 5 is through
  [batch 99](WarningResolutionArchive.md#batch-99-i-beam-cursor-color-space).
  The fresh universal Debug baseline is `/tmp/atlantis-batch99.qrr0oD/build.log`.
  Compared with `bf1cdf9`, it removed four Atlantis deprecation lines,
  leaving 429 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- The focused tint comparison passed before and after the edit. Xcode
  26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 158 standalone tests, 17 numeric alias checks, and 106 hosted
  smoke tests on Intel passed. The smoke log, capture, and result
  bundle are under `/tmp/atlantis-batch99.qrr0oD/smoke`.
  The capture records the pre-commit revision `bf1cdf9`.
- Check current usage before choosing the next deprecated API batch.
  Consult the [issue reconciliation](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches)
  for reports that overlap the remaining warnings.

## Batch 98 checkpoint

- Increment 5 is through
  [batch 98](WarningResolutionArchive.md#batch-98-carbon-hotkey-signature).
  The fresh universal Debug baseline is `/tmp/atlantis-batch98.5Zm5Gz/build.log`.
  Compared with `7e9f2bf`, it removed four Atlantis deprecation lines,
  leaving 433 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- The focused hotkey signature test passed before and after the edit.
  Xcode 26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 157 standalone tests, 17 numeric alias checks, and 106 hosted
  smoke tests on Intel passed. The smoke log, capture, and result
  bundle are under `/tmp/atlantis-batch98.5Zm5Gz/smoke`.
  The capture records the pre-commit revision `7e9f2bf`.
- Check current usage before choosing the next deprecated API batch.
  Consult the [issue reconciliation](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches)
  for reports that overlap the remaining warnings.

## Batch 97 checkpoint

- Increment 5 is through
  [batch 97](WarningResolutionArchive.md#batch-97-mush-single-underline).
  The fresh universal Debug baseline is `/tmp/atlantis-batch97.66e24C/build.log`.
  Compared with `c30c752`, it removed two Atlantis deprecation lines,
  leaving 437 Atlantis lines and 694 Lemuria lines. The comparison and
  numbered warning extract are beside the build log.
- All 17 numeric alias checks passed before and after the edit. Xcode
  26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 106 hosted smoke tests passed on Intel. The smoke log, capture,
  and result bundle are under `/tmp/atlantis-batch97.66e24C/smoke`.
  The capture records the pre-commit revision `c30c752`.
- Check current usage before choosing the next deprecated API batch.
  Consult the [issue reconciliation](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches)
  for reports that overlap the remaining warnings.

## Batch 96 checkpoint

- Increment 5 is through
  [batch 96](WarningResolutionArchive.md#batch-96-i-beam-cursor-compositing).
  The fresh universal Debug baseline is `/tmp/atlantis-batch96.bi94mT/build.log`.
  Compared with `cc0ae4d`, it removed four Atlantis deprecation lines,
  leaving 439 Atlantis lines and 694 Lemuria lines. The comparison
  rejoined one split XIB warning and found no new warning sites.
- All 16 numeric alias checks passed before and after the edit. Xcode
  26.6 (17F113) and macOS SDK 26.5 compiled arm64 and x86_64.
  All 106 hosted smoke tests passed on Intel. The smoke log, capture,
  and result bundle are under `/tmp/atlantis-batch96.bi94mT/smoke`.
  The capture records the pre-commit revision `cc0ae4d`.
- Check current usage before choosing the next deprecated API batch.
  Consult the [issue reconciliation](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches)
  for reports that overlap the remaining warnings.

## Batch 95 checkpoint

- Increment 5 is through
  [batch 95](WarningResolutionArchive.md#batch-95-plain-text-pasteboard-types).
  The fresh universal Debug baseline is
  `/tmp/atlantis-batch95.WuIaE6/build.log`. Compared with rebased
  `11afd02` (`/tmp/atlantis-rebase.fu0nFQ/verified-build.log`), it removed
  12 Atlantis deprecation lines, leaving 443 Atlantis lines and 694 Lemuria
  lines. The warning comparison and numbered extract are beside the build log.
- The focused pasteboard test passed before and after the edit. The build
  used Xcode 26.6 (17F113) and macOS SDK 26.5 for arm64 and x86_64.
  All 156 standalone checks and the 15-alias check passed on the revised
  code. All 106 hosted smoke tests passed on Intel before and after the
  edit. The smoke logs, captures, and result bundles are under
  `/tmp/atlantis-rebase.fu0nFQ/smoke` and `/tmp/atlantis-batch95.WuIaE6/smoke`.
  The revised capture records the pre-commit revision `11afd02`.
- Check current usage before choosing the next deprecated API batch.
  Consult the [issue reconciliation](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches)
  for reports that overlap the remaining warnings.

## Batch 94 checkpoint

- Increment 5 is through
  [batch 94](WarningResolutionArchive.md#batch-94-highlights-and-user-variables-row-selection).
  The fresh universal Debug baseline is
  `/tmp/atlantis-batch94.EFg0zW/build.log`. Compared with `8e0ef2a`,
  it removed four Atlantis deprecation lines and left 441 Atlantis
  lines and 698 Lemuria lines.
- All nine focused checks and 96 Intel hosted smoke tests passed
  before and after the edit. All 155 standalone tests and the 15-alias
  check passed on the revised code. Xcode 26.6 (17F113) and the macOS
  26.5 SDK compiled arm64 and x86_64.
- Smoke logs, captures, and XCTest result bundles are under
  `/tmp/atlantis-batch94.EFg0zW/smoke-before` and
  `/tmp/atlantis-batch94.EFg0zW/smoke`. The revised capture records
  the pre-commit revision `8e0ef2a`.
- Check current usage before choosing the next deprecated API batch.
  The [issue reconciliation](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches)
  links open reports whose behavior overlaps the remaining batches.

## Batch 93 checkpoint

- Increment 5 is through [batch 93](WarningResolutionArchive.md#batch-93-event-editor-row-selection).
  The fresh universal Debug baseline is
  `/tmp/atlantis-batch93.fQ5Gcx/build.log`. Compared with `d02559c`,
  it removed six Atlantis deprecation lines and left 445 Atlantis
  lines and 698 Lemuria lines.
- All 19 focused standalone checks and 96 Intel hosted smoke tests
  passed before and after the edit. All 155 standalone tests and the
  15-alias check passed on the revised code. Xcode 26.6 (17F113) and
  the macOS 26.5 SDK compiled arm64 and x86_64.
  The logs, captures, and XCTest result bundles are under
  `/tmp/atlantis-batch93.fQ5Gcx/smoke-before` and
  `/tmp/atlantis-batch93.fQ5Gcx/smoke`. The latter capture records the
  pre-commit revision `d02559c`.

## Batch 92 checkpoint

- Increment 5 is through [batch 92](WarningResolutionArchive.md#batch-92-date-expansion).
  The fresh universal Debug baseline is
  `/tmp/atlantis-batch92.J4Lava/build.log`. Compared with the increment 4
  gate at `d3d63fd`, it removed 30 Atlantis deprecation warning lines
  and left 451 Atlantis lines and 698 Lemuria lines.
- The focused expansion assertions passed before and after the edit.
  All 155 standalone tests, the 15-alias check, and 96 Intel hosted
  smoke tests passed. The build used Xcode 26.6 (17F113) and the
  macOS 26.5 SDK for arm64 and x86_64. The smoke capture, log, and
  XCTest result bundle are under `/tmp/atlantis-batch92.J4Lava/smoke`.
  The capture records the pre-commit revision `d3d63fd`.

## Increment 4 review gate

- Increment 4 passed its review gate at `69fe9f0` after
  [batch 91](WarningResolutionArchive.md#batch-91-address-book-selectors).
  The fresh universal Debug baseline is
  `/tmp/atlantis-batch91-after.LKLlIf/build.log`. It removed the final
  four lines for the two tracked Address Book selector diagnostics,
  leaving 481 Atlantis warning lines and 698 Lemuria lines.
- All 154 standalone tests, the numeric alias check, and 96 Intel
  hosted smoke tests passed. The smoke capture, log, and XCTest
  result bundle are under `/tmp/atlantis-batch91-after.LKLlIf/smoke`.
- On 2026-11-30, a fresh Debug `build-for-testing` with Xcode 26.6
  (17F113) and the macOS 26.5 SDK compiled arm64 and x86_64 and matched
  every path-attributed warning in the batch 91 capture by site,
  message, and repeat count. The 481 Atlantis lines include 342
  deprecation, 132 XIB, two deferred MCP editor, one bundle identifier,
  and four hosted-test linker warnings.
- The gate reran all 154 standalone tests, verified 15 numeric aliases,
  and passed all 96 hosted smoke tests on Intel. The initial sandboxed
  run could not reach the XCTest helper. The successful disposable
  run, including its test log, capture, and result bundle, is under
  `/tmp/atlantis-increment4-review.6ROAYF/smoke-retry`. The build log
  and warning extract are in its parent directory.
- The [MCP editor cleanup](WarningResolutionArchive.md#deferred-mcp-editor-cleanup)
  remained deferred.

## Batch 90 checkpoint

- Increment 4 is through [batch 90](WarningResolutionArchive.md#batch-90-parent-directory-creation).
  Fresh universal Debug captures are under
  `/tmp/atlantis-batch90-before.H35mPi` at `097ee3c` and
  `/tmp/atlantis-batch90-after.4H3OzG` for the revised code.
  The comparison removed 16 Atlantis warning lines and left 485
  Atlantis lines and 698 Lemuria lines.
- All 154 standalone tests, the numeric alias check, and 95 Intel
  hosted smoke tests passed. The smoke capture, log, and XCTest result
  bundle are in the revised capture's `smoke` directory.

## Batch 89 checkpoint

- Increment 4 is through [batch 89](WarningResolutionArchive.md#batch-89-editor-selection-refresh).
  The fresh universal Debug comparison is under
  `/tmp/atlantis-batch89-after.ntRHwT`. The matching baseline at
  `95547ba` is under `/tmp/atlantis-batch89-before.Z61zWb`.
  The comparison removed 14 Atlantis warning lines and left 501
  Atlantis lines and 698 Lemuria lines.
- All 153 standalone tests, the numeric alias check, and all 92 Intel
  hosted smoke tests passed. The capture, log, and XCTest result
  bundle are under `/tmp/atlantis-batch89-after.ntRHwT/smoke`.
- The
  [relative log path bug](DiscoveredBugs.md#relative-log-paths-create-directories-at-the-filesystem-root)
  found while tracing the directory creation diagnostics was fixed
  separately in `097ee3c`.

## Batch 88 checkpoint

- Increment 4 is through [batch 88](WarningResolutionArchive.md#batch-88-address-book-configuration-removal),
  verified before the rebase at `93129ee` and replayed as `a81a7bb`
  on `warning-resolution`.
- The universal Debug comparison against batch 87 removed both Address
  Book nil callback sites on arm64 and x86_64. The resulting comparison
  counts were 515 Atlantis warning lines and 698 Lemuria lines. The
  fresh `build.log` and final incremental `lifetime-build.log` are in
  `/tmp/atlantis-removal.z1p4ys`. Regenerate a fresh capture from the
  verified code revision if those temporary artifacts are gone.
- The final smoke log, capture, and XCTest result bundle are under
  `/tmp/atlantis-removal.z1p4ys/lifetime-smoke`. All 91 hosted tests
  passed on Intel. The lifetime test verified release of the deleted
  preferences, configuration views, editors, and pages. All 153
  standalone tests and the numeric alias check passed. The smoke
  capture records the pre-commit `HEAD` (`5111347`) because it was run
  against the pending changes that became `93129ee`.

## Batch 87 checkpoint

- The [Play Sound file picker batch](WarningResolutionArchive.md#batch-87-play-sound-file-picker)
  established a fresh universal Debug baseline at
  `/tmp/atlantis-batch87.csfhpq/build.log`. Xcode 26.6 (17F113) with
  the macOS 26.5 SDK captured 519 Atlantis warning lines, 698 Lemuria
  lines, and 1,227 total. All 153 standalone tests, the numeric alias
  check, and 88 Intel hosted smoke tests passed.
- Review paused before batch 88 when hosted tests showed that
  [removing the last Address Book world left its editor visible](DiscoveredBugs.md#removing-an-address-book-world-leaves-its-editor-visible).

## Batch 86 checkpoint

- Increment 4 is through [batch 86](WarningResolutionArchive.md#batch-86-blocking-outline-click-delegate)
  on `warning-resolution`. The fresh universal Debug baseline is
  `/tmp/atlantis-batch86.ftJQix/build.log`. Xcode 26.6 (17F113) with
  the macOS 26.5 SDK captured 523 Atlantis warning lines, 698 Lemuria
  lines after rejoining one split diagnostic, and 1,231 total. All
  151 standalone tests, the numeric alias check, and 88 Intel hosted
  smoke tests passed.
- Check current usage before selecting batch 87. Remaining contract
  diagnostics include nil arguments to nonnull APIs and Objective-C
  selector contracts.

## Batch 85 checkpoint

- Increment 4 is through [batch 85](WarningResolutionArchive.md#batch-85-spawn-input-delegate-dispatch)
  on `warning-resolution`. The fresh universal Debug baseline is
  `/tmp/atlantis-batch85.C4IP0b/build.log`. Xcode 26.6 (17F113) with
  the macOS 26.5 SDK captured 525 Atlantis warning lines, 698 Lemuria
  lines, and 1,233 total. All 151 standalone tests, the numeric alias
  check, and 88 Intel hosted smoke tests passed.
- Check current usage before selecting batch 86. Remaining contract
  diagnostics include nil arguments to nonnull APIs and Objective-C
  selector contracts.

## Batch 84 checkpoint

- Increment 4 is through [batch 84](WarningResolutionArchive.md#batch-84-scripted-global-hotkey-registration)
  on `warning-resolution`. The fresh universal Debug baseline is
  `/tmp/atlantis-batch84.uSGnWN/build.log`. Xcode 26.6 (17F113) with
  the macOS 26.5 SDK captured 527 Atlantis warning lines, 698 Lemuria
  lines, and 1,235 total. All 151 standalone tests, the numeric alias
  check, and 88 Intel hosted smoke tests passed.
- Scripted global registration now uses the bundled hotkey API. Check
  current usage before selecting batch 85. Remaining contract diagnostics
  include nil arguments to nonnull APIs and Objective-C selector contracts.

## Batch 83 checkpoint

- Increment 4 is through [batch 83](WarningResolutionArchive.md#batch-83-hotkey-notification-symbol-visibility)
  on `warning-resolution`. The fresh universal Debug baseline is
  `/tmp/atlantis-batch83.Qp7Jil/build.log`. Xcode 26.6 (17F113)
  with the macOS 26.5 SDK captured 529 Atlantis warning lines,
  698 Lemuria lines, and 1,237 total. All 149 standalone tests,
  the numeric alias check, and 88 Intel hosted smoke tests passed.
- Paused before batch 84 for review of the
  [scripted global hotkey registration failure](DiscoveredBugs.md#registering-a-scripted-global-hotkey-calls-a-missing-initializer).
  Remaining contract diagnostics include nil arguments to nonnull
  APIs and Objective-C selector contracts. Check current usage
  before selecting the next batch.

## Batch 82 checkpoint

- Increment 4 is through [batch 82](WarningResolutionArchive.md#batch-82-toolbar-search-command-callback)
  on `warning-resolution`. The fresh universal Debug baseline is
  `/tmp/atlantis-batch82.ulDazg/build.log`. Xcode 26.6 (17F113)
  with the macOS 26.5 SDK captured 533 Atlantis warning lines,
  698 Lemuria lines, and 1,241 total. All 149 standalone tests,
  the numeric alias check, and 88 Intel hosted smoke tests passed.
  The toolbar search regression also passed before the fix.
- Check current usage before selecting batch 83. Remaining contract
  diagnostics include nil arguments to nonnull APIs, Objective-C
  selector contracts, and legacy symbol visibility.

## Batch 81 checkpoint

- Increment 4 is through [batch 81](WarningResolutionArchive.md#batch-81-swift-actor-isolation)
  on `warning-resolution`. The fresh baseline is
  `/tmp/atlantis-batch81.EOuxgG/build.log`. Xcode 26.6 (17F113)
  with the macOS 26.5 SDK compiled the Debug test products for arm64
  and x86_64. The build captured 537 Atlantis warning lines, 698
  Lemuria lines, and 1,245 total. All 149 standalone tests, the
  numeric alias check, and 87 Intel hosted smoke tests passed.
- Paused before batch 82 for review of the
  [Toolbar Search command callback](DiscoveredBugs.md#toolbar-search-uses-an-incompatible-appkit-command-callback).
  Remaining contract diagnostics include nil arguments to nonnull
  APIs, ambiguous Objective-C selectors, and legacy symbol visibility.
  Check current usage before resuming.

## Batch 80 checkpoint

- Increment 4 is through [batch 80](WarningResolutionArchive.md#batch-80-global-world-editor-bridge)
  on `warning-resolution`. The fresh baseline is
  `/tmp/atlantis-batch80.ubjA0P/build.log`. Xcode 26.6 (17F113) and
  the macOS 26.5 SDK compiled the Debug test products for arm64 and
  x86_64. The build captured 559 Atlantis warning lines, 698 Lemuria
  lines, and 1,267 total. All 149 standalone tests, the numeric alias
  check, and 87 Intel hosted smoke tests passed.
- Check current usage before selecting batch 81. Remaining increment
  4 diagnostics include calls passing nil to nonnull APIs, Swift
  actor isolation, ambiguous Objective-C selectors, and the legacy
  symbol visibility declaration. The earlier Event Removal change
  added actor isolation diagnostics in its hosted test helpers.

## Batch 79 checkpoint

- Increment 4 is through [batch 79](WarningResolutionArchive.md#batch-79-event-editor-delegate-ownership),
  committed at `f251702` on `warning-resolution`. At this checkpoint
  the working tree was clean and the branch was six commits ahead of
  `origin/warning-resolution` (`006c96c`).
  The fresh baseline is `/tmp/atlantis-editor-complete.e06cDg/build.log`.
  Xcode 26.6 (17F113), macOS 26.5 SDK, and the Debug build-for-testing
  action covered arm64 and x86_64. The build captured 615 Atlantis
  warning lines, 698 Lemuria lines, and 1,323 total.
  All 149 standalone tests, the numeric alias check, and 84 Intel
  hosted smoke tests passed. If the temporary baseline is gone,
  regenerate it at `f251702` with fresh Derived Data and the workplan's
  build-for-testing settings before comparing diagnostics.
- Work stopped at 8% remaining in the five-hour window. Check current
  usage before selecting batch 80. Remaining increment 4 diagnostics
  include the global-world editor bridge's nullability, calls passing
  nil to nonnull APIs, Swift actor isolation, ambiguous Objective-C
  selectors, and the legacy symbol visibility declaration. Check the
  saved diagnostics by site and choose a batch that shares one contract.
- The Event Editor delegate cycle is resolved. The
  [configuration container leak](DiscoveredBugs.md#world-configuration-retains-its-tabs-after-teardown)
  requires a separate teardown audit. Hosted tests verify the real
  Events and Aliases tabs in isolation and exercise picker callbacks
  through the Swift panes. The editor owns its event collection and nib
  objects. Its delegate and the chain-view target's editor reference
  are zeroing weak.
- [Batch 78](WarningResolutionArchive.md#batch-78-mutable-event-line-reset)
  is committed at `3dc03e8`. Its baseline is
  `/tmp/atlantis-event-line-build.tclN5e/build.log`.
  The universal Debug build captured 619 Atlantis warning lines.
  All 148 standalone tests, the numeric alias check, and 81 Intel
  hosted smoke tests passed.
- [Batch 77](WarningResolutionArchive.md#batch-77-spawn-editor-path-contract)
  is committed at `57612ae`. Its baseline is
  `/tmp/atlantis-spawn-save-build.dgmh50/build.log`.
  The universal Debug build captured 621 Atlantis warning lines.
  All 147 standalone tests, the numeric alias check, and 81 Intel
  hosted smoke tests passed.
- [Batch 76](WarningResolutionArchive.md#batch-76-multi-file-open-replies)
  is committed at `a69741b`. Its baseline is
  `/tmp/atlantis-open-files.7pCceq/build.log`.
  The universal Debug build matched the batch 75 diagnostics.
  All 146 standalone tests, the numeric alias check, and 81 Intel
  hosted smoke tests passed.
- [Batch 75](WarningResolutionArchive.md#batch-75-file-open-validation-and-world-persistence)
  is committed at `d979d30`. Its baseline is
  `/tmp/atlantis-file-open-verified.N64cb9/build.log`.
  The universal Debug build captured 623 Atlantis warning lines and
  removed the single-file delegate return type warning and the import
  archive API warning. All 145 standalone tests, the numeric alias
  check, and 80 Intel hosted smoke tests passed.
- [Batch 74](WarningResolutionArchive.md#batch-74-rendered-link-wrapper-ownership)
  is committed at `1453259`.
  The fresh baseline is `/tmp/atlantis-link-contract.pQkJNS/build.log`.
  The universal Debug build removed both pointer type sites, and all
  144 standalone tests, the numeric alias check, and 77 Intel hosted
  smoke tests passed.

## Increment 3 completion

- Increment 3 is complete through batch 73, outgoing URL scheme
  offsets, on `warning-resolution`. The fresh comparison baseline is
  `/tmp/atlantis-outgoing-url-build.xzfqNy/build.log`. Debug
  build-for-testing with Xcode 26.6 (17F113) and the macOS 26.5 SDK
  compiled for arm64 and x86_64. It captured 631 Atlantis warning lines
  (601 app, 30 test target), 698 Lemuria lines, and 1,339 total. There
  are zero Atlantis `-Wshorten-64-to-32` diagnostics. All 143 standalone
  tests, the numeric alias check, and 77 Intel hosted smoke tests passed.
- The final four batches cover [decoded-line offsets](WarningResolutionArchive.md#batch-70-incoming-decoded-line-offsets)
  at `22839ca`, [SOCKS port settings](WarningResolutionArchive.md#batch-71-socks-proxy-port-settings)
  at `d6ba5bc`, [MUSH palette indexes](WarningResolutionArchive.md#batch-72-mush-editor-palette-indexes)
  at `5d4b7d9`, and [outgoing URL scheme offsets](WarningResolutionArchive.md#batch-73-outgoing-url-scheme-offsets).
  The workplan links the focused probes and lists their build artifacts.
- The open SOCKS configuration behavior is recorded with batch 71.
  The remaining [MUSH ANSI wrapper issue](DiscoveredBugs.md#preserve-color-across-mush-ansi-function-export-runs)
  and [outgoing URL rewriting follow-up](DiscoveredBugs.md#review-outgoing-url-autoshrink-and-command-rewriting)
  are in the discovered bugs record. See the batch 69 checkpoint for
  earlier follow-ups.

## Batch 69 checkpoint

- Increment 3 is through batch 69, stored proxy selectors, committed at
  `508af2a` on `warning-resolution`. The fresh comparison baseline is
  `/tmp/atlantis-proxy-types-build.RFn4lB/build.log`. Xcode 26.6 (17F113)
  Debug build-for-testing with macOS 26.5 SDK covered arm64 and x86_64.
  It captured 647 Atlantis warning lines (617 app, 30 test target),
  698 Lemuria lines, and 1,355 total. There are 8 distinct Atlantis
  narrowing sites. All 139 standalone tests, the numeric alias check,
  and 77 Intel hosted smoke tests passed.
- The five-hour window crossed the stop threshold during batch 69.
  The user authorized finishing that batch. Check current usage before
  starting batch 70. The working tree was clean after the batch commit.
- The eight remaining sites in the verified build are:
  - `RDAtlantisWorldInstance.m` lines 2019, 2029, and 2034, incoming
    decoded-line length and cursor. Keep the deferred stream-decoding
    and MCP framing changes separate from the offset review.
  - `RDAtlantisWorldInstance.m` line 1808, SOCKS proxy port defaults
    to the stream settings dictionary. Check the port contract and
    leave the [HTTP parser and legacy type](DiscoveredBugs.md#buffer-http-proxy-responses-and-resolve-the-legacy-proxy-type)
    and [proxy modernization](DiscoveredBugs.md#evaluate-updated-proxy-options-for-world-connections)
    as separate follow-ups.
  - `MUSHTextEditor.m` lines 69, 148, and 312, palette tags and lookup
    results. Review the native-width missing-color sentinel alongside
    the [existing palette and ANSI export follow-up](DiscoveredBugs.md#preserve-color-across-mush-ansi-function-export-runs).
  - `RDURLFilter.m` line 55, outgoing URL scan cursor. The
    [outgoing URL rewriting review](DiscoveredBugs.md#review-outgoing-url-autoshrink-and-command-rewriting)
    is deferred.
- The MUSH Unicode export fix is committed separately at `cd2d5cb`. The invalid
  world XML import alert is committed separately at `6323207`. The
  [MUD-mode MCP buffering follow-up](WarningResolutionArchive.md#mcp-required-tokens)
  is deferred. The separate
  MCCP2 catch-up delivery fix is at `ffc8dff`. The incoming
  link endpoint correction is at `e11709a`. The
  `lineCount` caller comment and spawn input diagnostics
  are committed separately at `eb95a15` and `61187a1`.
- Follow-ups include [Grab and FugueEdit read boundaries](DiscoveredBugs.md#review-newline-and-read-boundaries-in-grab-and-fugueedit),
  [unterminated AML tags](DiscoveredBugs.md#handle-unterminated-aml-tags-without-throwing),
  [status-text AML contract](DiscoveredBugs.md#clarify-whether-the-spawn-status-text-api-accepts-aml),
  [world archive validation](DiscoveredBugs.md#validate-world-archive-roots-before-startup-sorting),
  [stacked-command execution and documentation](DiscoveredBugs.md#evaluate-stacked-command-send-limits-and-partial-execution),
  [MUSH ANSI function export and palette lookup](DiscoveredBugs.md#preserve-color-across-mush-ansi-function-export-runs),
  [codepage restoration and stream decoding](DiscoveredBugs.md#restore-saved-codepages-with-high-bit-ids),
  [saved view weights](DiscoveredBugs.md#investigate-the-unreachable-saved-view-weight-fallback),
  [zero-version migration](DiscoveredBugs.md#investigate-the-zero-version-startup-preferences-reset),
  [direct TLS certificate trust](DiscoveredBugs.md#review-certificate-trust-for-direct-tls-connections),
  and a [comprehensive text expansion reference](JavaScriptScripting.md#follow-up-comprehensive-text-expansion-reference).
- Verify and commit each batch locally. For an Atlantis bug found during
  a batch, make a surgical fix when possible and record it in the
  workplan and commit message. Review with the user if a fix is
  unavailable or needs significant refactoring. Record Lemuria findings
  in `../Lemuria/DiscoveredBugs.md`, currently an untracked file in that
  checkout. The [World Idle initialization bug](DiscoveredBugs.md#event-creation-skips-initialization-and-loses-the-world-idle-default)
  is deferred to separate work.
- Check in after a batch if a needed fix spans more than a few lines
  or has cross-cutting concerns, if the five-hour window falls below
  8%, or if the weekly window falls below 5%. Consult the user at the
  end of the increment.

## Current state

- Branch `warning-resolution` starts from `main` at `ee9deed`
  (`feat(telnet): prefer UTF-8 in CHARSET`).
- The [warning resolution workplan](WarningResolutionWorkplan.md) has a
  fresh warning capture and an automated application smoke baseline.
  The first increment is committed at `b5836e8`. The second increment
  is committed at `f576972`. The picker batch is committed at
  `49330c1`, the editor batch at `76b2a75`, and the log-closing table batch
  at `cc5291e`. The User Variables batch is committed at `afe6dc5` and
  the Highlights batch at `659e515`. The shared outline click batch is
  committed at `62a75f0`, the Spawn outline batch at `2e26532`, and the
  Spawn table batch at `66ef54e`, and the Spawn removal batch at
  `734abb6`. The Address Book outline data-source batch is committed at
  `adecaa0`, the selection batch at `2b40fd4`, and the add and focus
  batch at `8f4b35a`, and the column and tab lookup batch at `b593707`.
  The Event Editor table data-source batch is committed at `c3ae6e1`.
- The Event Editor move batch is committed at `909740a`, the
  Conditions tab batch at `968d412`, hit testing at `06df675`,
  whole-event reordering at `a3cc2b1`, chain removal at `ae0c0fb`,
  selected-row checks at `7a7d79f`, and extra-data columns at
  `d0c3e80`. EventCollection is committed at `e4e4610` and BaseEvent
  move indexes at `9676ce1`. The collected-conditions batch is committed
  at `1856fb5` and Computer Idle at `0919fb7`. The twenty-sixth batch
  checks the String Match and Variable Match pattern menus. Its universal
  Debug capture has 789 Atlantis warning lines and 1,550 total.
  Artifacts are in `/tmp/atlantis-increment3-condition-patterns.I5lKJG`.
- The Negated Condition batch is committed at `fdd69ca`. Its universal
  Debug capture has 785 Atlantis warning lines and 1,494 total. Artifacts
  are in `/tmp/atlantis-negate-verified.rnD965`.
- The Text Spawn batch is committed at `c4ff8d6`. Its universal
  Debug capture has 781 Atlantis warning lines and 1,490 total. Artifacts
  are in `/tmp/atlantis-text-spawn-verified.NVpOJe`.
- The generated change in `English.lproj/InfoPlist.strings` predates this
  effort. Preserve its pre-build diff and stage only explicit task files.
  The duplicate root `EngineeringLearnings.md` was removed from the
  working tree and index. The tracked copy is under `Documentation/`.
- Scope is Atlantis source, resources, and project settings. Lemuria
  remains in the build for integration coverage.

## Build baseline

The Debug build succeeded on 2026-11-26 using full Xcode, the shared
`Atlantis` scheme, the macOS destination, signing disabled, and a new
Derived Data directory. The capture contains 2,182 warning lines including
repeats, dependency warnings, and Xcode diagnostics. By path, 1,421 are
Atlantis and 698 are Lemuria. Project-level warnings can lack a source path.

The local artifacts are in `/tmp/atlantis-warning-resolution.HMegBN`:

- `build.log` has the full build output and diagnostic context.
- `warnings.log` lists captured warning lines with the original line numbers.
- `warnings-by-group.tsv` identifies the group and origin for each line.

These files are temporary. If unavailable, regenerate the baseline at
`ee9deed` in a fresh Derived Data directory using the same configuration
and record any Xcode or SDK difference before comparing counts.

## First-increment results

The original implementation returned the expected HID idle time for numeric
values and exact-size data, and accepted oversized data. The revised code
preserves both valid paths and rejects short and oversized payloads. The
invalid-regex path still returns no match and now logs the original pattern
with its percent signs intact.

The MCP multiline message probe compared exact UTF-8 bytes across the
four-digit hex boundary. It also verified the entry at `ffffffff` and the
next entry, which now emits `100000000` across the header, continuations,
and terminator. The session-key, connected-time, idle-description, and
alert probes exercised the production formatting expressions with
deterministic inputs. They verified whole elapsed seconds beyond the
32-bit range, a fractional idle threshold, whole reference-date seconds
for the session key, and matching text with a literal percent sign in both
AppKit alerts.

The hosted Open Log test passed against the original code. It opens the
real configuration view and checks the Options button on initial load,
after switching between Plain Text and Plain Text (Formatted), and after
refreshing the view.

The fresh universal Debug build used Xcode 26.6 (17F113) and the macOS
26.5 SDK. It removed all 20 planned warning lines and the two architecture
repeats for the HID copy method. The Atlantis count fell from 1,421 to
1,399 and the raw count fell from 2,182 to 2,160. No new source diagnostics
appeared. Lemuria stayed at 698, Xcode environment at 52, diagnostic echoes
at 6, and pathless diagnostics at 5.

The build log, numbered warning extract, source comparison, and focused
probe logs are in `/tmp/atlantis-increment1.4Qs2hz`.

The current-user smoke suite passed all 58 selected tests before and after
the changes, including the new Open Log check. XCTest ran on Intel. The
`smoke-before` and `smoke-after` directories under the same artifact
directory contain the result bundles, captures, and test logs.

The seven standalone format tests passed for the first-increment changes.
The same harness rejected all seven original format calls at compile time
on the pre-increment revision, `7b16ab8`. The
[archive](WarningResolutionArchive.md#first-increment-behavior) records
the command. The temporary probe logs retain the before-and-after output
observations.

## Second-increment results

The comparison baseline is `2bbe48d`, which retains the first increment's
app sources and warning capture. The second increment replaces 15 distinct
numeric AppKit aliases. An SDK check verified equal values for all 15 and
compatible expression types for 13. The two legacy modal constants have
type `int` and the replacements use `NSModalResponse`. Their values and
the comparisons and arguments at the Atlantis call sites are preserved.
The check compiled for arm64 and x86_64 and ran on Intel.

The 18 literal simplifications preserve the original string contents,
including MUSH escaping, with ownership operations intact. The removed
XML local had a constant initializer and no reads. The pasteboard
replacement and the MCP editor initializer are deferred as described in
the [archive](WarningResolutionArchive.md#second-increment-scope).

To reproduce the numeric alias check from the repository root, run:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
alias_dir="$(mktemp -d /tmp/atlantis-alias-check.XXXXXX)"
xcrun clang -arch arm64 -arch x86_64 -Wno-deprecated-declarations \
  -framework AppKit -framework Foundation Tests/WarningResolution/warning_constant_aliases.m \
  -o "$alias_dir/warning-constant-aliases"
"$alias_dir/warning-constant-aliases"
```

The fresh Debug build compiled for arm64 and x86_64 with Xcode 26.6
(17F113) and the macOS 26.5 SDK. It removed 418 warning lines across 209
source sites. Atlantis dropped from 1,399 to 981 lines and the raw count
dropped from 2,160 to 1,742. Lemuria stayed at 698 and the other diagnostic
counts were unchanged. The comparison rejoined one split XIB diagnostic
to match the existing baseline warning. No new source diagnostics remained.

The seven standalone format checks passed on both the baseline sources
and the second-increment sources. The current-user application smoke suite
passed all 58 selected tests on Intel, matching the first-increment run.
The build log, numbered warning extracts, comparison, focused check logs,
and hosted test artifacts are in `/tmp/atlantis-increment2.jacwyS`.

## Third increment, picker indexes

The source baseline is `4ed1986`, which retains the second increment's
application sources. Both picker callbacks now use AppKit's signed
selection index directly and check it against the backing array before
looking up a class or calling the delegate.

The standalone picker tests at `8e468c5`
compile both production callbacks with synthetic menus and class arrays.
On the baseline, ordinary selections passed for both pickers. Ten
subcases failed because the old callbacks truncated the wide index or
attempted an invalid lookup. On the revised sources, all four tests
passed for both pickers. The cases include a valid index above
`UINT32_MAX`, `-1`, `NSNotFound` with a normal array count, an empty
array, and an index equal to the array count.

The [archive](WarningResolutionArchive.md#third-increment-batches)
records the test command. Before-and-after logs are in
`/tmp/atlantis-increment3-pickers.3ldSoW`.

The fresh universal Debug build removed both picker warning sites across
arm64 and x86_64. Atlantis warning lines fell from 981 to 977 and the raw
count fell from 1,742 to 1,738. The comparison found no new source
diagnostics. The build log, numbered warning extract, and comparison are
in the same artifact directory. All 11 Python-driven standalone tests
passed, including the seven existing format tests.
The current-user hosted smoke suite passed all 58 selected tests on Intel.
Its capture and XCTest result bundle are in the `smoke` subdirectory.

## Third increment, editor indexes

The baseline is picker-batch commit `49330c1`. World Configuration and
Open Log now keep AppKit indexes at full width. World Configuration skips
the commit when there is no current tab. Open Log ignores a missing or
out-of-range format selection and preserves the existing default when
restoring the format menu.

The [standalone editor tests](../Tests/WarningResolution/test_editor_indexes.py)
compile the three production methods with synthetic selections and
collections. The baseline preserved ordinary selections and already
skipped the tab commit for an invalid index. Seven subcases failed on
the baseline because the methods truncated wide indexes or Open Log
attempted an invalid lookup. All five editor tests passed on the revised
sources, along with the eleven existing Python tests.

The [archive](WarningResolutionArchive.md#third-increment-batches)
records the test command. Logs are in
`/tmp/atlantis-increment3-editors.gjQ8r6`.

The fresh universal Debug build removed three narrowing warning sites
across arm64 and x86_64. Atlantis warning lines fell from 977 to 971 and
the raw count fell from 1,738 to 1,732. The comparison found no new
source diagnostics. The build log, numbered warning extract, and
comparison are in the same artifact directory.

The current-user hosted smoke suite passed all 58 selected tests on
Intel, including the Open Log format and World Configuration tab
checks. The `smoke` subdirectory contains the capture and result bundle.

## Third increment, log-closing table indexes

The baseline is editor-batch commit `76b2a75`. The log-closing table data
source now matches the AppKit protocol's `NSInteger` return and row
parameter types. Row labels retain their zero-based decimal format.
Closing a selected log already used `NSUInteger` indexes.

The [standalone log-closer tests](../Tests/WarningResolution/test_log_closer_indexes.py)
compile the production data-source and close methods with a synthetic
log collection. On the baseline, the empty and ordinary row cases
passed. The runtime signatures disagreed with AppKit and the wide row
truncated in the row label and metadata lookup. On the revised sources,
all four tests passed, including the selected-log close and removal
assertions. All 20 Python standalone tests passed.

The [archive](WarningResolutionArchive.md#third-increment-batches)
records the run command. Before-and-after logs are in
`/tmp/atlantis-increment3-log-closer.D5Y9Ps`.

The fresh arm64 and x86_64 Debug build removed three warning sites,
including the row-count narrowing and both protocol signature
mismatches. Atlantis warning lines fell from 971 to 965 and the raw
count fell from 1,732 to 1,726. The comparison found no new source
diagnostics. Build logs and the numbered warning extract are in the
same artifact directory.

All 58 current-user hosted smoke tests passed on Intel. The `smoke`
subdirectory contains the capture and XCTest result bundle.

## Third increment, User Variables table indexes

The baseline is log-closing batch commit `cc5291e`. The User Variables
table uses AppKit's signed `NSInteger` row count and row parameters. Add
Variable passes the full-width index of the new row when selecting it and
starting inline editing. The existing removal action already checks for a
missing or out-of-range selection before looking up the variable.

The [standalone User Variables tests](../Tests/WarningResolution/test_user_variable_indexes.py)
compile the production callbacks and Add action with synthetic row counts.
The original code passed the empty and ordinary cases. Its runtime
signatures disagreed with AppKit, and it truncated wide indexes during
lookup, editing, and selection. All four cases passed after the change.
All 24 Python standalone tests and the numeric alias check passed.

The [archive](WarningResolutionArchive.md#third-increment-batches)
records the test command. Artifacts are in
`/tmp/atlantis-increment3-user-variables.4JH5MQ`.

The fresh Debug build used Xcode 26.6 (17F113) and the macOS 26.5 SDK
for arm64 and x86_64. It removed five warning sites across both
architectures. Atlantis warning lines fell from 965 to 955 and the raw
count fell from 1,726 to 1,716. There were no new source diagnostics.
Use this capture as the comparison baseline for the next batch.

The hosted test target built successfully. The first smoke attempt could
not reach the XCTest service from the sandbox. The current-user run
passed all 58 selected tests on Intel, including the User Variables
check for no selection before Add and selection of the new row after Add.
The capture, test log, and result bundle are in `smoke-current-user`.

## Third increment, Highlights table indexes

The baseline is User Variables batch commit `afe6dc5`. The Highlights
table data-source callbacks now match AppKit's signed row types. The
selection delegate and the pattern and color actions use full-width row
indexes. Add Highlight checks `NSNotFound` at the array lookup before
passing the index to AppKit. The pattern popup preserves the current
pattern when its selection is outside the four supported pattern types.
The removal confirmation already used full-width indexes.

The [standalone Highlights tests](../Tests/WarningResolution/test_highlight_indexes.py)
compile the production table and action methods with synthetic indexes.
All four normal menu choices passed on the baseline. Six baseline
subcases failed across the runtime signatures, wide rows, the missing
Add index, and invalid menu selections. The
[archive](WarningResolutionArchive.md#third-increment-batches) records
the test command. Artifacts are in
`/tmp/atlantis-increment3-highlights.sxCEEb`.

All five focused tests passed after the change, and all 29 Python
standalone tests and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed 12 warning sites. Atlantis warning lines fell from
955 to 931 and the raw count fell from 1,716 to 1,692. The comparison
found no new source diagnostics. Use this capture as the baseline for the
next batch.

The hosted test target built successfully. All 58 selected smoke tests
passed on Intel with a disposable profile. The hosted Highlights test
checked no selection, selection after Add, and canceling and confirming
removal. The capture, test log, and result bundle are in
`smoke-current-user`.

## Third increment, outline click indexes

The baseline is Highlights batch commit `659e515`. The shared outline
view used by the Address Book and Spawn editor preserves the signed
row and column indexes from AppKit hit testing. The custom click
delegate runs only when the click hits both a row and a column.
Clicks outside a cell and mouse drags continue through AppKit.

The [standalone outline click tests](../Tests/WarningResolution/test_outline_click_indexes.py)
compile the production mouse handler with synthetic events and indexes.
The baseline passed the ordinary click, drag, and missing-row cases.
It truncated both wide indexes and tried to look up a column when
AppKit returned its missing-column sentinel. The
[archive](WarningResolutionArchive.md#third-increment-batches) records
the test command. Artifacts are in
`/tmp/atlantis-increment3-outline-clicks.xLOOi8`.

All four focused tests passed after the change. All 33 Python
standalone tests and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed both warning sites. Atlantis warning lines fell
from 931 to 927 and the raw count fell from 1,692 to 1,688. The
comparison found no new source diagnostics. Use this capture as the
baseline for the next batch.

The hosted test target built successfully. All 59 selected smoke tests
passed on Intel, including the new test that clicks the hosted Spawn
outline and checks the item and column delivered to its delegate.
The capture, test log, and result bundle are in `smoke-current-user`.

## Third increment, Spawn editor outline indexes

The baseline is shared outline click batch commit `62a75f0`. The Spawn
outline data-source signatures now match AppKit. Child lookup retains
the branch bounds check. Reading and restoring the selection and
selecting an added spawn now retain full-width row indexes.

The [standalone Spawn outline tests](../Tests/WarningResolution/test_spawn_outline_indexes.py)
compile the production callbacks and actions with synthetic indexes.
The baseline preserved ordinary rows and the missing and out-of-range
cases. The signature check and the wide-index subcase failed on the
baseline. The
[archive](WarningResolutionArchive.md#third-increment-batches) records
the test command. Artifacts are in
`/tmp/atlantis-increment3-spawn-outline.WPjSfq`.

All five focused tests passed after the change, and all 38 Python
standalone tests and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build used Xcode 26.6 (17F113) and the
macOS 26.5 SDK. It removed eight warning sites. Atlantis warning lines
fell from 927 to 911 and the raw count fell from 1,688 to 1,672. The
comparison rejoined a split Formatting XIB diagnostic and found no new
source diagnostics. Use this capture as the baseline for the next batch.

The hosted test target built successfully. All 60 selected smoke tests
passed on Intel, including the new test that adds and renames a spawn
and verifies that the same item stays selected after the outline reloads.
The capture, test log, and result bundle are in `smoke-current-user`.

## Third increment, Spawn pattern and exception table indexes

The baseline is Spawn outline batch commit `2e26532`. Both tables now
use AppKit's signed row types in their data-source methods. Add preserves
the array lookup index and checks the missing sentinel before selecting
and editing the row. Remove validates the selected row at full width
before making a mutable copy.

The [standalone Spawn table tests](../Tests/WarningResolution/test_spawn_pattern_indexes.py)
compile the production callbacks and actions with synthetic indexes.
The baseline passed ordinary reads, edits, and actions. Nine subcases
failed across the protocol signatures, wide rows, and the missing
index after Add. The
[archive](WarningResolutionArchive.md#third-increment-batches) records
the test command. Artifacts are in
`/tmp/atlantis-increment3-spawn-patterns.o1NTfP`.

All six focused tests passed after the change. All 44 Python standalone
tests and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build used Xcode 26.6 (17F113) and the
macOS 26.5 SDK. It removed eight warning sites. Atlantis warning lines
fell from 911 to 895 and the raw count fell from 1,672 to 1,656. The
comparison found no new source diagnostics. Use this capture as the
baseline for the next batch.

The first hosted run showed that the test had to select each tab before
locating its controls. After that correction, all 61 selected smoke
tests passed on Intel. The new hosted test added, edited, and removed
a row on each tab. The capture, test log, and result bundle are in
`smoke-final`.

## Third increment, Spawn removal sheet row index

The baseline is Spawn table batch commit `66ef54e`. The selected row
is boxed and read as `NSInteger`, and the callback releases its context
after using it. A detached editor skips opening the sheet.

The [standalone Spawn removal tests](../Tests/WarningResolution/test_spawn_removal_indexes.py)
run the production action and callback across an autorelease pool
boundary. The original code passed ordinary confirmation, cancellation,
and missing selection. It truncated both wide rows to row 2 and tried
to start a sheet in the detached case. The
[archive](WarningResolutionArchive.md#third-increment-batches) records
the test command. Artifacts are in
`/tmp/atlantis-increment3-spawn-removal.BZN1Ln`.

All three focused tests passed after the change. All 47 Python
standalone tests and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build used Xcode 26.6 (17F113) and the
macOS 26.5 SDK. It removed the row narrowing warning on both
architectures. Atlantis warning lines fell from 895 to 893 and the raw
count fell from 1,656 to 1,654. The comparison found no new source
diagnostics. Use this capture as the baseline for the next batch.

The hosted test target built successfully. All 62 selected smoke tests
passed on Intel. The new test pressed No and then Yes on the actual
Spawn removal sheet and verified that only confirmation removed the
selected spawn. The capture, test log, and result bundle are in
`smoke-current-user`.

## Third increment, Address Book outline data-source indexes

The baseline is Spawn removal batch commit `734abb6`. The Address Book
data source now matches AppKit's signed child count and index signatures
for top-level worlds and character rows. Child lookup validates the
full-width index against the relevant collection.

The [standalone Address Book tests](../Tests/WarningResolution/test_address_book_outline_indexes.py)
compile the production callbacks with synthetic world and character
collections. The baseline passed ordinary, empty, and missing cases.
Three subcases failed across the signatures, wide lookup, and wide
out-of-range lookup. The
[archive](WarningResolutionArchive.md#third-increment-batches) records
the test command. Artifacts are in
`/tmp/atlantis-increment3-address-book-outline.ETrX3P`.

All three focused tests passed after the change. All 50 Python
standalone tests and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build used Xcode 26.6 (17F113) and the
macOS 26.5 SDK. It removed four warning sites. Atlantis warning lines
fell from 893 to 885 and the raw count fell from 1,654 to 1,646.
The comparison found no new source diagnostics. Use this capture as
the baseline for the next batch.

The hosted test target built successfully. All 63 selected smoke tests
passed on Intel. The new test loaded the actual Address Book nib with
an empty collection, added a fixture world, and verified its character
row on expansion and collapse. The capture, test log, and result bundle
are in `smoke-current-user`.

## Third increment, Address Book selection and tab indexes

The baseline is Address Book data-source batch commit `adecaa0`. The
selection actions and outline reload keep full-width row indexes. A
selected editor tab is carried between records when the destination
contains the index. An unavailable tab leaves the destination editor's
selection intact.

The [standalone Address Book selection tests](../Tests/WarningResolution/test_address_book_selection_indexes.py)
compile the production methods with synthetic outline rows and tabs.
The baseline passed ordinary selection, missing outline selection, and
a missing row after reload. Six subcases failed across wide indexes and
tabs that could not be restored. The
[archive](WarningResolutionArchive.md#third-increment-batches) records
the test command. Artifacts are in
`/tmp/atlantis-increment3-address-book-selection.ZEPgep`.

All three focused tests passed after the change. All 53 Python
standalone tests and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build used Xcode 26.6 (17F113) and the
macOS 26.5 SDK. It removed five warning sites. Atlantis warning lines
fell from 885 to 875 and the raw count fell from 1,646 to 1,636.
The comparison found no new source diagnostics. Use this capture as
the baseline for the next batch.

The hosted test target built successfully. All 64 selected smoke tests
passed on Intel. The new test switched between a world and character
and verified restoration of a shared tab and preservation of the
destination selection when a source tab had no counterpart. The capture,
test log, and result bundle are in `smoke-current-user`.

## Third increment, Address Book add and focus row indexes

The baseline is Address Book selection batch commit `2b40fd4`.
Add World, Add Character, and Focus World now keep AppKit's signed row
index through selection. They leave the selection alone when the row
lookup returns `-1`.

The [standalone Address Book action tests](../Tests/WarningResolution/test_address_book_action_indexes.py)
compile the production actions with synthetic row lookups. The baseline
passed ordinary and missing rows. All four wide-row subcases truncated
the result. The [archive](WarningResolutionArchive.md#third-increment-batches)
records the command. Artifacts are in
`/tmp/atlantis-increment3-address-book-actions.R4ipKj`.

Both focused tests passed after the change. All 55 Python standalone
tests and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build used Xcode 26.6 (17F113) and the
macOS 26.5 SDK. It removed three warning sites. Atlantis warning lines
fell from 875 to 869 and the raw count fell from 1,636 to 1,630.
The comparison found no new source diagnostics. Use this capture as
the baseline for the next batch.

The hosted test target built successfully. All 65 selected smoke tests
passed on Intel. The new test verified that Add World, Add Character,
and Focus World each selected the intended record in a disposable
Address Book. The capture, test log, and result bundle are in
`smoke-current-user`.

## Third increment, Address Book column and tab lookup indexes

The baseline is Address Book add and focus batch commit `8f4b35a`.
The connection column lookup checks the array's `NSNotFound` before
converting the index for AppKit. The editor tab lookup keeps AppKit's
signed index and adds a tab when the lookup reports a missing item.

The [standalone Address Book lookup tests](../Tests/WarningResolution/test_address_book_lookup_indexes.py)
compile the production lookups with synthetic indexes. The baseline
passed ordinary lookups and added a tab in the missing-tab cases.
Three subcases failed across the missing column and wide column and tab
indexes. The [archive](WarningResolutionArchive.md#third-increment-batches)
records the command. Artifacts are in
`/tmp/atlantis-increment3-address-book-lookups.N5liwd`.

All four focused tests passed after the change. All 59 Python
standalone tests and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build used Xcode 26.6 (17F113) and the
macOS 26.5 SDK. It removed both warning sites. Atlantis warning lines
fell from 869 to 865 and the raw count fell from 1,630 to 1,626.
The comparison found no new source diagnostics. Use this capture as
the baseline for the next batch.

The hosted test target built successfully. All 66 selected smoke tests
passed on Intel. The new test verified the first connection column and
one selected editor tab after adding a character. The capture, test log,
and result bundle are in `smoke-current-user`.

## Third increment, Event Editor table data-source indexes

The baseline is Address Book lookup batch commit `b593707`. The Event
Editor uses AppKit's signed row count and row parameters. Both data
callbacks check the row against the collection count before converting
it to the collection's unsigned index type.

The [standalone Event Editor table tests](../Tests/WarningResolution/test_event_table_indexes.py)
compile the production callbacks. The baseline passed ordinary edits
and ignored an unrelated table. Five subcases failed across the runtime
signatures and invalid row lookups. Artifacts are in
`/tmp/atlantis-increment3-event-table.kWUVYs`.

All four focused tests passed after the change. All 63 Python standalone
tests and the numeric alias check passed. The fresh arm64 and x86_64
Debug build used Xcode 26.6 (17F113) and the macOS 26.5 SDK. It removed
three warning sites. Atlantis warning lines fell from 865 to 859, and
the raw count fell from 1,626 to 1,620. No new source diagnostics
appeared. Use this capture as the baseline for the next batch.

All 66 selected hosted smoke tests passed on Intel. The Event Editor
test verified an ordinary name edit and that a row above the 32-bit
range could not edit that event. The capture, test log, and result bundle
are in `smoke-current-user`.

## Third increment, Event Editor move indexes

The baseline is Event Editor table batch commit `c3ae6e1`. The move
actions validate the selected row before event lookup and keep the chain
position at full width until both source and destination fit the existing
signed move APIs. A synthetic probe of both original `BaseEvent` methods
showed that a source of `INT_MAX + 1` became an out-of-bounds array index
when moving up to `INT_MAX`. Lemuria uses the same source conversion in
its view implementation. See `DiscoveredBugs.md` in the Lemuria checkout.

The [standalone move tests](../Tests/WarningResolution/test_event_move_indexes.py)
compile both production editor actions. The original passed ordinary moves
and endpoints, and failed 14 subcases involving invalid rows, missing
items, or wide positions. All three focused tests, all 66 Python standalone
tests, and the numeric alias check passed after the change. Artifacts are
in `/tmp/atlantis-increment3-event-moves.qsBFPM`.

The fresh arm64 and x86_64 Debug build used Xcode 26.6 (17F113) and the
macOS 26.5 SDK. It removed six warning sites. Atlantis warning lines fell
from 859 to 847, and the raw count fell from 1,620 to 1,608. There were no
new source diagnostics. The hosted test target built for both architectures.
All 66 selected hosted smoke tests passed on Intel with a disposable
profile. The capture, test log, and result bundle are in `smoke-current-user`.

## Third increment, Event Editor Conditions tab indexes

The baseline is Event Editor move batch commit `909740a`. The original
code narrowed the missing-tab sentinel, preventing the Conditions tab
from returning after an event type that does not support conditions.
The three tab lookups now preserve `NSInteger`. Row selection also
updates the tab view style when removing or restoring the tab.

The [standalone tab test](../Tests/WarningResolution/test_event_tab_indexes.py)
failed on the baseline and passed after the fix. All 67 standalone
tests and the numeric alias check passed. The hosted regression reproduced
the failure on both event-type and row changes on the baseline.
The build log and test artifacts are in
`/tmp/atlantis-increment3-event-tabs.0aGwir`.

A fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed three warning sites. Atlantis warning lines fell
from 847 to 841 and the raw count fell from 1,608 to 1,602. No new source
diagnostics appeared. The hosted test target built for both architectures.
All 67 selected hosted smoke tests passed on Intel after the fix. The
runs are in `smoke-before` and `smoke-after`.

## Third increment, Event Editor table hit indexes

The baseline is Conditions tab batch commit `968d412`. Both table hit
actions now validate the full-width AppKit row and column before
looking up the column or event. Previously a missing column reached
the array as an unsigned out-of-bounds index and raised a range
exception. A wide index could also alias an ordinary cell.

The [standalone hit tests](../Tests/WarningResolution/test_event_hit_indexes.py)
compile the production actions with synthetic hit results. Valid clicks
preserved name editing, extra-field editing, and the enable toggle.
All 16 invalid-hit subcases failed on the baseline and passed after the
guard. All 69 standalone tests and the numeric alias check passed.
Artifacts are in `/tmp/atlantis-increment3-event-hits.01fmht`.

A fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed four warning sites. Atlantis warning lines fell
from 841 to 833 and the raw count fell from 1,602 to 1,594. There were
no new source diagnostics. The hosted test target built for both architectures.
All 67 selected hosted smoke tests passed on Intel. The capture, test log,
and result bundle are in `smoke-current-user`.

## Third increment, Event Editor whole-event move indexes

The baseline is Event Editor hit-testing commit `06df675`. Both
whole-event move actions check the selected AppKit row and the signed
destination before converting them for the collection. The original
could truncate a wide row to an ordinary row and reorder the wrong
event. The responder reset, table reload, and selection of the moved
event are preserved.

The [standalone reorder tests](../Tests/WarningResolution/test_event_reorder_indexes.py)
compile the production move actions. The baseline passed ordinary
moves, endpoints, and an absent event within the collection bounds.
Six invalid selection subcases failed. After the fix all three focused
tests, all 72 standalone tests, and the numeric alias check passed.
Artifacts are in `/tmp/atlantis-increment3-event-reorder.V3jNEY`.

A fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed two warning sites. Atlantis warning lines fell
from 833 to 829 and the raw count fell from 1,594 to 1,590. There were
no new source diagnostics. The hosted test target built for both architectures.
All 68 selected hosted smoke tests passed on Intel, including the new
reorder check. The capture, test log, and result bundle are in
`smoke-current-user`.

## Third increment, Event Editor chain removal indexes

The baseline is whole-event reorder batch commit `a3cc2b1`. The
condition and action removal paths check their selected row before
looking up the event. They recognize Lemuria's `UINT_MAX` sentinel and
validate the position against the model array before lookup. Removing
an action now invalidates the action chain. The original invalidated
the condition chain. Lemuria's position lookup and related relayout
issue are tracked in `DiscoveredBugs.md` in the Lemuria checkout.

The [standalone chain removal tests](../Tests/WarningResolution/test_event_chain_removal_indexes.py)
compile both production actions. The baseline failed nine subcases
covering row validation, ranges, and redraw of the action chain.
All three focused tests, all 75 standalone tests, and the numeric
alias check passed after the fix. Artifacts are in
`/tmp/atlantis-increment3-event-chain-removal.vIj4Xl`.

A fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed two warning sites. Atlantis warning lines fell
from 829 to 825 and the raw count fell from 1,590 to 1,586. No new source
diagnostics appeared. The hosted test target built for both architectures.
All 68 selected hosted smoke tests passed on Intel. The capture, test log,
and result bundle are in `smoke-current-user`.

## Third increment, Event Editor selected rows

The baseline is chain removal batch commit `ae0c0fb`. Refresh, condition
mode changes, additions, and event removal now validate the full-width
selected row before collection lookup. The condition mode callback
accepts the Any and All menu entries. A missing or invalid menu index
preserves the current setting. The separate object initialization
issue is recorded in [Discovered bugs](DiscoveredBugs.md).

The [standalone selected-row tests](../Tests/WarningResolution/test_event_selected_rows.py)
compile five production methods. The original passed ordinary operations
and failed 14 subcases involving row or menu validation. All three focused
tests, all 78 standalone tests, and the numeric alias check passed after
the changes. Artifacts are in `/tmp/atlantis-increment3-event-selected.5Gdy0T`.

A fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed five warning sites. Atlantis warning lines fell
from 825 to 815 and the raw count fell from 1,586 to 1,576. No new source
diagnostics appeared. The hosted tests built for both architectures and
all 68 selected tests passed on Intel. Results are in `smoke-current-user`.

## Third increment, Event Editor extra-data column indexes

The baseline is selected-row batch commit `7a7d79f`. The positioned
extra-data column method now preserves AppKit's full-width lookup and
bounds-checks both indexes before moving. The original treated AppKit's
`-1` missing-column result as a valid index.

The [standalone column tests](../Tests/WarningResolution/test_event_column_indexes.py)
compile the production method. The baseline passed normal positioning
and failed five subcases covering a wide source, a missing column, and
out-of-range positions. Both focused tests, all 80 standalone tests,
and the numeric alias check passed after the fix. Artifacts are in
`/tmp/atlantis-increment3-event-columns.GRIgLa`.

A fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed one warning site. Atlantis warning lines fell
from 815 to 813 and the raw count fell from 1,576 to 1,574. No new source
diagnostics appeared. The hosted test target built for both architectures
and all 68 selected tests passed on Intel. Results are in
`smoke-current-user`.

## Third increment, EventCollection counts and indexes

The baseline is extra-data column batch commit `d0c3e80`. The collection
returns an `NSInteger` count and uses `NSUInteger` for lookup and moves,
matching the two framework boundaries. The editor preserves the
`NSNotFound` sentinel and checks the destination against the collection
count before selecting a signed AppKit row.

The [standalone collection test](../Tests/WarningResolution/test_event_collection_indexes.py)
compiles the production collection and editor methods together. It failed
on the baseline and passed after the fix, verifying ordinary selection,
absent events, and wide counts, selections, lookups, and moves. The editor
fixtures use the widened method signatures. All 81 standalone tests and
the numeric alias check passed. Artifacts are in
`/tmp/atlantis-increment3-event-collection.Y7UlyN`.

A fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed three warning sites. Atlantis warning lines fell
from 813 to 807 and the raw count fell from 1,574 to 1,568. No new source
diagnostics appeared. The hosted tests built for both architectures. All
68 selected tests passed on Intel, including the absent-event selection
check and ordinary reordering. Results are in `smoke-current-user`.

## Third increment, BaseEvent move source indexes

The baseline is EventCollection batch commit `e4e4610`. Both BaseEvent
move methods keep the array's full-width source index and check the
missing sentinel before the exchange. Destinations retain the signed
move API. The Event Editor still guards both positions before updating
the model and the Lemuria view.

The [standalone move tests](../Tests/WarningResolution/test_base_event_move_indexes.py)
compile both production methods. Two wide-source subcases failed on
the original and passed after the fix. Ordinary moves, missing items,
invalid destinations, and unchanged positions passed. All 83 standalone
tests and the numeric alias check passed. Artifacts are in
`/tmp/atlantis-increment3-base-event.mdhEEp`.

A fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed two warning sites. Atlantis warning lines fell
from 807 to 803 and the raw count fell from 1,568 to 1,564. No new source
diagnostics appeared. The hosted test target built for both architectures.
All 68 selected hosted smoke tests passed on Intel. Results are in
`smoke-current-user`.

## Third increment, collected-conditions indexes

The baseline is BaseEvent move batch commit `9676ce1`. A missing or
out-of-range menu selection now preserves the existing Any or All
mode. The removal action recognizes Lemuria's missing-position
sentinel and checks the array bound before removing a subcondition.
The additional caller is recorded in Lemuria's `DiscoveredBugs.md`.

The [standalone collected-condition tests](../Tests/WarningResolution/test_collected_condition_indexes.py)
compile both production actions. The original passed ordinary choices
and removals and failed six subcases involving invalid modes or missing
and out-of-range positions. The three focused tests passed after the
fix. All 86 standalone tests and the numeric alias check passed.
Artifacts are in `/tmp/atlantis-increment3-collected-condition.3QgFgB`.

A fresh arm64 and x86_64 Debug build with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed one warning site. Atlantis warning lines fell
from 803 to 801 and the raw count fell from 1,564 to 1,562. No new source
diagnostics appeared. The hosted test target built for both architectures.
All 68 selected hosted smoke tests passed on Intel. Results are in
`smoke-current-user`.

## Third increment, Computer Idle reader and units

The baseline is collected-conditions batch commit `1856fb5`. The old
condition turned 600 actual seconds into 558 and could abort on a short
data payload. The separate helper skipped acquisition after a successful
IOKit match. The baseline probes are in
`/tmp/atlantis-computer-idle-review.hs5XtN`.

The condition now uses one reader, releases owned IOKit and Core Foundation
objects, and distinguishes a valid zero reading from failure. The archive
still stores seconds. Threshold comparisons use exact nanosecond-to-second
units and preserve fractional thresholds.

The [standalone idle tests](../Tests/WarningResolution/test_computer_idle_reader.py)
compile the actual reader and condition comparison with stubbed IOKit.
They cover acquisition and read failures, resource release, both data
representations, invalid lengths and numeric values, and readings one
nanosecond below and at whole and fractional thresholds. The four tests
passed. After-change artifacts are in
`/tmp/atlantis-increment3-computer-idle.gAtP2Z`. All 90 standalone tests
and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build used Xcode 26.6 (17F113) and the
macOS 26.5 SDK. It removed two narrowing sites and two deprecated
IOKit calls. Atlantis warning lines fell from 801 to 793 and the total
fell from 1,562 to 1,554. No new source diagnostics appeared. The hosted
test target built for both architectures and all 68 selected smoke tests
passed on Intel. Results are in `smoke-current-user`.

## Third increment, condition pattern menus

The baseline is Computer Idle batch commit `0919fb7`. The String Match
and Variable Match condition editors now check the full-width AppKit
menu index before replacing a pattern. A missing or out-of-range
selection preserves the existing pattern.

The [standalone pattern tests](../Tests/WarningResolution/test_condition_pattern_indexes.py)
compile both production callbacks. The original passed the four valid
choices and failed eight invalid-selection subcases. Both focused
tests passed after the change. Artifacts are in
`/tmp/atlantis-increment3-condition-patterns.I5lKJG`. All 92 standalone
tests and the numeric alias check passed.

The fresh arm64 and x86_64 Debug build used Xcode 26.6 (17F113) and the
macOS 26.5 SDK. It removed two warning sites. Atlantis warning lines fell
from 793 to 789 and the total fell from 1,554 to 1,550. No new source
diagnostics appeared. The hosted test target built for both architectures
and all 68 selected smoke tests passed on Intel. Results are in
`smoke-current-user`.

## Third increment, log export progress count

The log export progress count in `Log System/RDLogOpener.m` used a
32-bit unsigned local and a signed decimal label. The focused
`Tests/WarningResolution/test_log_export_count.py` probe failed on
`a671957` and passed after widening the count and using an unsigned
format. The probe covers both the label and progress maximum at zero,
42, 2³¹, and 2³² + 1.

The capture in `/tmp/atlantis-log-export.yMNDRA` has the fresh build,
warning comparison, and standalone logs. Xcode 26.6 (17F113) with
the macOS 26.5 SDK compiled arm64 and x86_64. The build removed one
Atlantis warning site on both architectures and added no source
diagnostics. The 1,538 lines comprise 777 Atlantis lines, 698 Lemuria
lines, 6 diagnostic echoes, 5 pathless warnings, and 52 sandbox-related
Xcode environment warnings. All 97 standalone checks and the numeric
alias check passed. All 68 hosted smoke tests passed on Intel in
`smoke-current-user`.

## Third increment, formatted-log wrapping

The `RDFormattedText` writer now measures margins in UTF-16 units and
wraps at composed-character boundaries. It preserves source characters
at hard wraps, omits the hyphen when needed to fit a whole grapheme,
and writes the remainder unwrapped when the prefix leaves no width.

The focused probe in `Tests/WarningResolution/test_formatted_log_wrap.py`
uses the production writer with an in-memory capture sink. Nine of its
eleven byte-for-byte cases failed on `fe59a1c`, and all eleven pass
after the fix. The capture is in `/tmp/atlantis-formatted-wrap.Zqmdyu`.
The universal Debug build with Xcode 26.6 (17F113) and the macOS 26.5
SDK removed the narrowing warning for arm64 and x86_64. The
comparison records 775 Atlantis warning lines and 1,536 total,
including 52 environment warnings, with no new source diagnostics.
All 98 standalone tests and the numeric alias check passed. All 68
hosted smoke tests passed on Intel in `smoke-current-user`.

## Third increment, log settings dialog responses

The formatted and HTML log settings dialogs narrowed AppKit modal
responses before checking for their own accept code 1. The focused
`Tests/WarningResolution/test_log_configuration_responses.py` probe
confirmed that both positive and negative wide responses with low
bits equal to 1 applied new settings. Both dialogs now compare the
full AppKit response. The probe fails on `6f2c8bd` and passes after
the fix.

The fresh universal Debug build removed two warning sites on both
arm64 and x86_64 with no new source diagnostics. It has 771 Atlantis
warning lines and 1,532 total, including 52 Xcode environment
warnings. All 99 standalone tests and the numeric alias check passed.
All 68 hosted smoke tests passed on Intel in `smoke-current-user`.

The fresh capture and the separate overwrite-alert probe are in
`/tmp/atlantis-log-modal.dnvcYz`. The overwrite and append paths need
review before batch 33. See the
[archive](WarningResolutionArchive.md#third-increment-batches).

## Third increment, log save-panel replacement and append

The legacy alert narrowed its response, and its filename-validation
callback deleted or moved existing data before the logger was ready.
The save panel now waits for the confirmed URL, then uses an explicit
full-width response. Create and Replace prepare a sibling file and
publish it atomically. Append uses an identity-checked descriptor
opened in append mode. Cooperative locks protect active Atlantis logs.
See the [archive](WarningResolutionArchive.md#third-increment-batches)
for the transaction and the original reproduction.

The capture is in `/tmp/atlantis-log-replace.yu2imC`. The focused
overwrite response check is
`Tests/WarningResolution/test_log_overwrite_response.py`. The hosted
tests in `Tests/AtlantisTests/ANSIColorTests.swift` exercise the
production logger against disposable files and compare their exact
bytes through preparation, failed and successful publication, and
append.

The fresh capture in `verified-build.log` used Xcode 26.6 (17F113)
and the macOS 26.5 SDK to build arm64 and x86_64. The comparison
removed 12 warning sites across both architectures and added no
source diagnostics. The capture has 747 Atlantis warning lines and
1,508 total, including 52 environment warnings. All 100 standalone
tests and the numeric alias check passed. In `smoke-final`, all 75
hosted tests passed on Intel. The earlier `smoke-current-user` run
passed the log tests and failed
`RDAtlantisSpawnTests.testCommittedInputAddsPrefixOnce`, which passed
on rerun.

### Follow-up on intermittent spawn input submission

In the first batch 33 smoke run, both immediate assertions in
`testCommittedInputAddsPrefixOnce` received `nil` from the fixture.
Both calls passed on rerun. The first run did not capture the AppKit
event or the input view's delegate, so the precipitating cause remains
unconfirmed.

The hosted `testEnterSubmissionDependsOnCurrentEventAndDelegate` test
controls those two inputs independently. With a delegate and no Shift
modifier, the view submits `radio hello`. With a delegate and Shift
set on an unrelated key event, it inserts a newline without submitting.
With no Shift and the delegate removed, it also inserts a newline
without submitting.

The diagnostic change in `Tests/AtlantisTests/RDAtlantisSpawnTests.swift`
records the current event type, modifier flags, and delegate type
immediately before each call in the original test and includes them in
assertion failures. If the test fails again, compare those values before
changing the input path. The diagnostic build compiled for arm64 and
x86_64, and all 76 hosted smoke tests passed on Intel, including the
original and controlled tests. Its test log, capture, and result bundle
are in `/tmp/atlantis-spawn-event.notJRy/smoke`.

## Post-profile warning baseline

Commit `9910494` adds optional Atlantis profile storage. Its fresh
universal Debug build succeeded with Xcode 26.6 (17F113) and the macOS
26.5 SDK. The raw warning counts match `ee9deed`: 2,182 total, 1,421
Atlantis-path, and 698 Lemuria-path. The source comparison flagged ten
edited lines whose existing diagnostics moved with them. Review of the
locations and messages found no new warning sites.

Artifacts are in `/tmp/atlantis-profile-warning-baseline.RpwQGe`, including
the build log, numbered warnings, source comparison, and a passing
synthetic fixture capture for the new build.

Run the automated application smoke suite from the current macOS user.
The [workplan](WarningResolutionWorkplan.md#automated-application-smoke-tests)
has the build and run commands. The runner uses the hosted Atlantis app
with a disposable bundle identifier and profile. The smoke gate covers
Atlantis functionality and excludes macOS settings and saved window
frames.

The current-user application baseline built the app at `9910494` and
passed all 57 selected hosted tests. The loopback world rendered the
split Truecolor prompt, sent the expected ASCII and UTF-8 bytes with
CRLF, and disconnected and reconnected. The runtime capture confirmed
the disposable storage path and preference suite.

Artifacts are in `/tmp/atlantis-application-smoke.4IpMgE/results`:

- `capture.json` records the revision, profile, toolchain, test selection,
  and result counts.
- `Smoke.xcresult` contains the hosted XCTest results.
- `test.log` includes startup and test execution details.

If the temporary artifacts are gone, use the workplan's smoke commands
to recreate them before beginning the first warning batch.

## Third increment, world editor Keepalive selection

The Keepalive change handler and final commit now share validation of
the native AppKit index. Both preserve an existing preference when no
valid row is selected. Restoration displays row 0 for invalid or
missing values. The focused probe at
`Tests/WarningResolution/test_world_keepalive_selection.py` failed on
`1969b9a` and passed after the fix. The capture is in
`/tmp/atlantis-keepalive-verified.RTIqtP`.

Xcode 26.6 (17F113) and the macOS 26.5 SDK built both architectures.
The fresh build removed both warning sites on arm64 and x86_64, with
743 Atlantis warning lines and 1,504 total. No source diagnostics
were added. All 101 standalone tests and the numeric alias check
passed. All 76 hosted smoke tests passed on Intel in
`smoke-current-user`, including the pending spawn input diagnostic
test in the working tree.

## Third increment, world editor Server Type selection

Both Server Type save paths now reject invalid native-width indexes
and preserve the stored world preference. The change handler sets
the MUD scrollback default only for a valid MUD selection without an
existing value. Restoration displays the existing row-0 default for
invalid or missing preferences. The focused probe at
`Tests/WarningResolution/test_world_server_type_selection.py` failed
on `cc48db6` and passed after the fix. The capture is in
`/tmp/atlantis-server-type-verified.dBCXN8`.

Xcode 26.6 (17F113) and the macOS 26.5 SDK built arm64 and
x86_64. The fresh comparison removed both warning sites on both
architectures with no new source diagnostics. It has 739 Atlantis
warning lines and 1,500 total. All 102 standalone tests and the
numeric alias check passed. All 76 hosted smoke tests passed on Intel
in `smoke-current-user`, including the pending spawn input diagnostic
test in the working tree.

## Third increment, world editor startup selection

The source baseline is `cdd43e7`. Both startup control actions and
the final save use native-width AppKit values. Invalid menu selections
preserve the mode, and a wide checkbox state can no longer alias On.
The focused probe at
`Tests/WarningResolution/test_world_autoconnect_selection.py` exercises
72 cases. Twenty-nine failed on the baseline and all passed after
the fix. See the [archive](WarningResolutionArchive.md#third-increment-batches)
for the command and preference mapping.

Xcode 26.6 (17F113) and the macOS 26.5 SDK built arm64 and x86_64.
The baseline app build has 1,446 raw warning lines, including 739
Atlantis lines. The revised hosted build has 1,465 raw warning
lines, including 727 Atlantis app lines and 30 test-target lines.
All six narrowing sites disappeared on both architectures. No new
Atlantis app source diagnostics appeared. Lemuria stayed at 698.
The logs and comparison are in `/tmp/atlantis-autoconnect.Hf1alI`.
All 103 standalone tests, the numeric alias check, and all 76
hosted smoke tests passed. Hosted execution used Intel and included
the pending spawn input diagnostics.

## Third increment, world editor SSL selection

At `3ec19ea`, final save narrowed the checkbox state to `int`.
The focused `Tests/WarningResolution/test_world_ssl_selection.py`
probe confirmed that a synthetic wide checkbox state enabled SSL
only through final save. Final save now shares the interactive
action for an enabled control and clears the override if disabled.
The same probe passed after the fix.

Universal Debug `build-for-testing` with Xcode 26.6 (17F113) and the
macOS 26.5 SDK removed the warning on both arm64 and x86_64. It
captured 755 Atlantis warning lines (725 in the app) and 1,463
total, with no new source diagnostics. All 104 standalone tests,
the numeric alias check, and all 76 Intel hosted smoke tests
passed. Logs and artifacts are in `/tmp/atlantis-ssl.5XkAYL`.

## Third increment, connected-world quit confirmation

At `e3b5fa6`, the termination delegate narrowed AppKit's response and
proceeded with quitting on unexpected responses. The focused
`Tests/WarningResolution/test_quit_confirmation.py` probe failed for
an abort, an alert error, and a wide response. All twelve cases pass
with the full-width result and exact legacy Quit response check.

Xcode 26.6 (17F113) and macOS SDK 26.5 built arm64 and x86_64. The
narrowing warning disappeared on both architectures. The existing
deprecation now names the legacy default response constant. The
hosted build captured 753 Atlantis warning lines (723 app lines)
and 1,461 total. All 105 standalone tests, the numeric alias check,
and all 76 Intel hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-quit.YI9r3t`.

## Third increment, startup version handling

At `8d2b650`, startup narrowed the stored version to `int`. The
focused test in `Tests/WarningResolution/test_startup_version.py`
uses disposable defaults and intercepts the reset. A synthetic
nonzero version of `4294967296` triggered the reset before the fix.
With the native-width value, all ten cases pass. Explicit zero and
missing versions still request a reset in standard defaults, and
named profiles still skip it. See the
[follow-up](DiscoveredBugs.md#investigate-the-zero-version-startup-preferences-reset)
for questions about old preference formats and prompting.

The fresh Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK
removed the warning on arm64 and x86_64, with no new source
diagnostics. It captured 751 Atlantis warning lines (721 app lines)
and 1,459 total. All 106 standalone tests, the numeric alias check,
and 76 Intel hosted smoke tests passed. Logs and test artifacts are
in `/tmp/atlantis-startup-version.kw1mMl`.

## Third increment, event class registry counts

At `1305f4e`, both registry count selectors returned a 32-bit value
from the backing array. The focused
`Tests/WarningResolution/test_registry_counts.py` probe compiles the
production methods against their headers. Both baseline methods
truncated a wide count to 1. The revised methods preserve zero,
ordinary counts, and the wide count at the declared native width.

The universal Xcode 26.6 (17F113) Debug build removed both warnings
on arm64 and x86_64. It captured 1,455 warning lines, including 747
Atlantis lines (717 in the app) after rejoining one split diagnostic.
All 107 standalone tests, the numeric alias check, and 76 Intel hosted
smoke tests passed. Artifacts are in `/tmp/atlantis-registry-counts.GYQR80`.

## Third increment, view-weight path splitting

At `b3ed18e`, the spawn substring start was narrowed to `int`.
The focused `Tests/WarningResolution/test_view_weight_range.py` probe
failed on a synthetic wide split. The revised method uses `NSUInteger`
for the range and passes every case, including the existing weight zero
when a live world or spawn configuration is missing. The saved
preference fallback is recorded for separate investigation.

The universal Xcode 26.6 (17F113) Debug build removed the warning on
arm64 and x86_64. It captured 745 Atlantis warning lines (715 app
lines) and 1,453 total, with no new source diagnostics after rejoining
the split baseline diagnostic. All 108 standalone tests, the numeric
alias check, and all 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-view-weight.dz9xC1`.

## Third increment, Dock badge count

At `8b64b19`, narrowing the active-view count hid the badge for
synthetic counts of 2³¹ and 2³² and displayed 1 for 2³² + 1. The
focused `Tests/WarningResolution/test_dock_badge_count.py` probe
now passes for exact decimal labels, zero, and the existing
visibility settings with native-width unsigned counts.

The universal Xcode 26.6 (17F113) Debug build removed the warning on
arm64 and x86_64. It captured 743 Atlantis warning lines (713 app
lines) and 1,451 total. No new source diagnostics appeared. All 109
standalone tests, the numeric alias check, and 76 Intel hosted smoke
tests passed. Artifacts are in `/tmp/atlantis-dock-badge.oci0RQ`.

## Third increment, text template expansion

The four range sites at `c340f8a` narrowed UTF-16 offsets in
`expandWithDataIn:`. The standalone probe exercises the production
method with a synthetic wide template, temporary variable lookups,
negative limits, and grapheme-aware truncation. The
[archive](WarningResolutionArchive.md#third-increment-batches) and
[scripting guide](JavaScriptScripting.md#template-expansion-length-limits)
record the resulting behavior. The Dock label cap was committed
separately at `1fe2018`.

Xcode 26.6 (17F113) and the macOS 26.5 SDK built both arm64 and x86_64.
The build removed eight architecture-specific warning lines, leaving
735 Atlantis lines (705 app lines) and 1,443 total. No new source
diagnostics appeared after accounting for shifted lines. All 110
standalone tests, the numeric alias check, and all 76 Intel hosted
smoke tests passed. Artifacts are in `/tmp/atlantis-expansion-batch.TlnNOo`.

## Third increment, string line counting

At `a65b35e`, a wide NSString length narrowed in the line-count loop
and could skip the scan altogether. The focused
`Tests/WarningResolution/test_string_line_count.py` probe verifies
the native-width result and synthetic iteration while preserving
line counts for empty, ordinary, CRLF, and multibyte text.

Xcode 26.6 (17F113) and the macOS 26.5 SDK built arm64 and x86_64.
The universal Debug build removed one narrowing site on both
architectures with no new source diagnostics. It captured 733 Atlantis
warning lines (703 app lines) and 1,441 total. All 111 standalone
tests, the numeric alias check, and all 76 Intel hosted smoke tests
passed. Artifacts are in `/tmp/atlantis-line-count-batch.lyeOiP`.

## Third increment, World Formatting codepage saves

At `324c476`, three save paths narrowed an AppKit item tag to 32 bits.
The original and revised code passed the same focused preference probe,
including UTF-16BE, explicit autodetect, missing selection, and
inherited defaults. The save conversion remains unsigned 32-bit and
the [restore defect and streaming decoder investigation](DiscoveredBugs.md#restore-saved-codepages-with-high-bit-ids)
are deferred.

The Xcode 26.6 (17F113) Debug build removed all three sites on arm64
and x86_64 with no new source diagnostics. It captured 727 Atlantis
warning lines (697 app lines) and 1,435 total. All 112 standalone
tests, the numeric alias check, and 76 Intel hosted smoke tests
passed. Artifacts are in `/tmp/atlantis-codepage-batch.0dhuTk`.

## Third increment, World Formatting linefeed saves

At `9d8209b`, the popup action and inherited-defaults toggle narrowed
their AppKit row indexes before persisting them. The focused
`Tests/WarningResolution/test_linefeed_saves.py` probe failed on the
baseline and passes with the full-width row validation. Both paths
preserve the prior preference for an invalid selection and remove the
override when using inherited defaults. Valid rows still store 0 for
LF and 1 for CRLF.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
both sites on arm64 and x86_64 with no new source diagnostics. It
captured 723 Atlantis warning lines (693 app, 30 test target), 698
Lemuria lines, and 1,431 total. All 113 standalone tests and the
numeric alias check passed.
All 76 hosted smoke tests passed on Intel, including the pending spawn
input diagnostics. Artifacts are in `/tmp/atlantis-linefeed-batch.BzRPjJ`.

## Third increment, MUSH Text Editor format tags

At `baf24e6`, format restoration, saves, and export narrowed the native
AppKit or defaults tag to `int`. The focused probe in
`Tests/WarningResolution/test_mush_format_tags.py` reproduced the wide
tag alias and passed after all three paths adopted `NSInteger`.
The four configured formats still produce the same export bytes.
The [ANSI function export and palette lookup issues](DiscoveredBugs.md#preserve-color-across-mush-ansi-function-export-runs)
have a separate reproduction and are deferred.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
all three sites on arm64 and x86_64 with no new source diagnostics.
It captured 717 Atlantis warning lines (687 app, 30 test target),
698 Lemuria lines, and 1,425 total. All 114 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-mush-tags.z4j1Fp`.

## Third increment, hotkey modifier dispatch

At `0c4c23a`, application event dispatch implicitly narrowed the
Carbon modifier mask. Both dispatchers accept an `int`, and the five
fixed bits fit within that type. The focused
`Tests/WarningResolution/test_application_modifier_mask.py` probe
asserted all 32 combinations with and without ignored flags before
and after the explicit conversion.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
the site on arm64 and x86_64 with no new source diagnostics after
rejoining a split diagnostic. It captured 715 Atlantis warning lines
(685 app, 30 test target), 698 Lemuria lines, and 1,423 total.
All 115 standalone tests, the numeric alias check, and 76 Intel
hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-app-modifiers.kpr6fw`.

## Third increment, toolbar icon picker response

At `4f38af9`, the toolbar icon picker narrowed the panel response to
`int` before checking for OK. The focused
`Tests/WarningResolution/test_toolbar_icon_response.py` probe showed
that synthetic positive and negative wide values could both update the
icon and remembered directory. Now only the exact AppKit OK response
does so.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
the site on arm64 and x86_64 with no new source diagnostics. The
existing legacy panel deprecation moved with the call. It captured
713 Atlantis warning lines (683 app, 30 test target), 698 Lemuria
lines, and 1,421 total. All 116 standalone tests, the numeric alias
check, and 76 Intel hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-toolbar-icon.t3lghq`.

## Third increment, alias and hotkey description counts

At `a97a772`, both event descriptions narrowed their action counts.
The focused `Tests/WarningResolution/test_event_description_counts.py`
probe failed for two synthetic wide counts and passed after widening
both locals. It also confirms the ordinary description branches and
exact punctuation.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
both sites on arm64 and x86_64 with no new source diagnostics.
It captured 709 Atlantis warning lines (679 app, 30 test target),
698 Lemuria lines, and 1,417 total. All 117 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-description-count.P5I7dx`.

## Third increment, stacked-command offsets and counts

At `9f4d272`, the parser narrowed its string length and accumulated
repeat counts with unchecked signed arithmetic. The focused
`Tests/WarningResolution/test_stacked_command_counts.py` probe fails
signed-overflow sanitization on that baseline. It passes with
native-width offsets and saturation at `INT_MAX`. The probe verifies
ordinary sends and exact count boundaries without issuing a large
number of commands. Practical send limits, partial execution, and
end-user documentation are [follow-up work](DiscoveredBugs.md#evaluate-stacked-command-send-limits-and-partial-execution).

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
the site on arm64 and x86_64 with no new source diagnostics.
It captured 707 Atlantis warning lines (677 app, 30 test target),
698 Lemuria lines, and 1,415 total. All 118 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-stacked-count.HXmjV5`.

For batch 52, preserve the intentional distinction between whole-input
equality for the match predicate and per-occurrence ranges for highlighting.
The [highlight matching guide](AtlantisPreferences.md#highlight-matching)
documents both contracts.

## Third increment, highlight match offsets

At `61187a1`, four range assignments narrowed the transient highlight
cursor. The focused `Tests/WarningResolution/test_pattern_cursor.py`
probe reproduced the lost cursor bits and passes with `NSUInteger`.
It also verifies the documented exact predicate and highlight ranges.
The wide regular-expression test supplies synthetic search ranges.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
all four sites on arm64 and x86_64 with no new source diagnostics.
It captured 699 Atlantis warning lines (669 app, 30 test target),
698 Lemuria lines, and 1,407 total. All 119 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-pattern-cursor.FcWhHQ`.

## Third increment, world collection counts

At `79af4f0`, `WorldCollection.count` narrowed the backing array's
count and a synthetic count of 2³² entered the default-world seeding
path. The `Tests/WarningResolution/test_world_collection_count.py`
probe passes after the method and declaration adopt `NSUInteger`.
The [archive validation follow-up](DiscoveredBugs.md#validate-world-archive-roots-before-startup-sorting)
records the separate loader reproduction.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
the site on arm64 and x86_64 with no new source diagnostics.
It captured 697 Atlantis warning lines (667 app, 30 test target),
698 Lemuria lines, and 1,405 total. All 120 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-world-count.QGIJS9`.

## Third increment, AML parser offsets

At `b792ed6`, three assignments narrowed the AML parser's cursor.
The `Tests/WarningResolution/test_aml_parser_cursor.py` probe verifies
valid decoded text and a synthetic tag endpoint beyond 2³². It
fails on the original cursor and passes with `NSUInteger`.
The [unterminated-tag exception](DiscoveredBugs.md#handle-unterminated-aml-tags-without-throwing)
and [status-text contract](DiscoveredBugs.md#clarify-whether-the-spawn-status-text-api-accepts-aml)
are separate follow-ups.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
all three sites on arm64 and x86_64 with no new source diagnostics.
It captured 691 Atlantis warning lines (661 app, 30 test target),
698 Lemuria lines, and 1,399 total. All 121 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-aml-cursor.yq2FVq`.

## Third increment, scripted line routing ranges

At `03e3407`, the routing bridge truncated the line length before
applying its two attributes. The focused
`Tests/WarningResolution/test_script_line_routing.py` probe exercises
both orders of mixed copy and move calls and a synthetic wide range.
Both attributes now span the entire line. The
[scripting guide](JavaScriptScripting.md#routing-one-line-to-multiple-spawns)
records how destinations accumulate and the last call controls the
original spawn.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
the site on arm64 and x86_64 with no new source diagnostics.
It captured 689 Atlantis warning lines (659 app, 30 test target),
698 Lemuria lines, and 1,397 total. All 122 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-script-line-routing.VLo94g`.

## Third increment, Grab and FugueEdit prefix lengths

At `e8a3724`, both edit paths narrowed their prefix lengths before
constructing Foundation ranges. The
`Tests/WarningResolution/test_edit_grab_ranges.py` probe verifies
native-width prefixes and preserves the ordinary range calculations.
The [newline and read-boundary follow-up](DiscoveredBugs.md#review-newline-and-read-boundaries-in-grab-and-fugueedit)
covers extraction on unterminated input.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
both sites on arm64 and x86_64 with no new source diagnostics.
It captured 685 Atlantis warning lines (655 app, 30 test target),
698 Lemuria lines, and 1,393 total. All 123 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-edit-grab-range.3Y5QW7`.

## Third increment, open-spawn counts

At `dbee7e8`, the world narrowed its open-spawn count before the log
opener could use it to select the scrollback export path. The
`Tests/WarningResolution/test_open_spawn_count.py` probe verifies that
the main spawn is included and synthetic wide counts retain their
value. The header and implementation now both return `NSUInteger`.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
the site on arm64 and x86_64 with no new source diagnostics.
It captured 683 Atlantis warning lines (653 app, 30 test target),
698 Lemuria lines, and 1,391 total. All 124 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-open-spawn-count.oslcdi`.

## Third increment, email link search ranges

At `8de3a76`, both the initial email-search length and the position
after each match narrowed before forming the search range. The
`Tests/WarningResolution/test_email_search_ranges.py` probe confirms
the native-width range values and preserves ordinary advancement.

The Xcode 26.6 (17F113) Debug build with the macOS 26.5 SDK removed
both sites on arm64 and x86_64 with no new source diagnostics.
It captured 679 Atlantis warning lines (649 app, 30 test target),
698 Lemuria lines, and 1,387 total. All 125 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed. Artifacts
are in `/tmp/atlantis-email-ranges.xCyBQk`.
