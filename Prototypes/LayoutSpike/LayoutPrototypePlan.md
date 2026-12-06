# Layout prototype plan

This plan describes a standalone prototype of a window and view layout
system to replace Lemuria's Nested View System. It covers the view
hierarchy, the three window grouping policies, the three display styles,
tabs, detaching and reattaching views, windows, activity, focus, and
persistence. A coding agent should follow the stages in order.

The prototype is a proof of concept. It answers one question: is it
feasible to replace what Lemuria provides with a Swift implementation
that uses SwiftUI and AppKit components, adds custom renderers and views
only where those fall short, and uses delegates and glue code to give
Atlantis the same management of spawns across tabs and windows? It also
finds what that takes. It is not production code. For
now, light mode, dark mode, and increased contrast are not a primary
concern for testing. The UI still uses semantic colors, so those modes
should work, but no stage waits on checking them.

The prototype is written entirely in Swift. Its UI uses native AppKit
and SwiftUI components and idiomatic platform patterns wherever they can
express the required behavior. See
[Implementation guidelines](#implementation-guidelines).

The prototype informs increments 4 and 5 of the
[Lemuria migration plan](../../Documentation/LemuriaMigrationPlan.md). It does not change the
Atlantis app.

## Resuming work

Read this section first when picking up the spike in a new session.

1. **Next step.** Every stage is done. Read the [Findings](#findings),
   which answer the question at the top of this plan, and their decisions
   and recommendation for the [Lemuria migration
   plan](../../Documentation/LemuriaMigrationPlan.md). Exact fidelity to Atlantis's placement
   and saved state is out of scope (see [Scope](#scope)). Since the
   stages, Atlantis finished its warning resolution effort and changed
   some of the call sites the port must handle. Read
   [Atlantis changes since the spike](#atlantis-changes-since-the-spike)
   before porting.
2. **Toolchain.** This machine's active developer directory is the
   Command Line Tools, where Swift Testing does not load. Prefix every
   `swift` command, or export it once:

   ```sh
   export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
   cd Prototypes/LayoutSpike
   ```

3. **Verification routine for each stage.**
   - Check warnings with a clean build: `rm -rf .build` and then
     `swift build --build-tests`. While the package is open in Xcode,
     Xcode's indexer writes to `.build/index-build`, so build in a fresh
     scratch directory instead:
     `swift build --build-tests --scratch-path /path/to/scratch/clean-build`.
   - Run `swift test` five to ten times. Confirm each run's summary line,
     `Test run with N tests in M suites passed`, because a run that stops
     partway can exit 0.
   - Check that tests can fail by introducing deliberate bugs one at a
     time. Confirm that every run executed the full test count, then
     restore the code and confirm it matches.
   - After the runs, check the test process's defaults for leaked state,
     and `~/Library/Preferences` for leaked suites:

     ```sh
     defaults read swiftpm-testing-helper | grep -cE 'NSWindow Frame|NSSplitView|NSOutlineView Items|test-|lemuria_main'
     find ~/Library/Preferences -maxdepth 1 -name 'LayoutSpikeTests*'
     ```

4. **Launching the app.** The user's own settings live in the
   `LayoutSpike` defaults domain. Back it up before launching and restore
   it afterward:

   ```sh
   defaults export LayoutSpike /path/to/scratch/LayoutSpike-backup.plist
   swift run LayoutSpike -openSampleViews YES -lemuria.window.behavior default
   defaults import LayoutSpike /path/to/scratch/LayoutSpike-backup.plist
   ```

   Launch arguments such as `-lemuria.display.style tabbed` override the
   saved preferences for one launch. To check windows from outside the
   app, `CGWindowListCopyWindowInfo` reports their bounds without extra
   permissions.
5. **Working with the user.**
   - Commit locally only. Do not push or open a pull request unless asked.
   - Commit each stage in two steps, code and then stage notes, as the
     instructions below describe. Check each notes entry against the
     instruction list before committing it.
   - Leave AI attribution out of commits, as [AGENTS.md](../../AGENTS.md)
     requires.
   - Report at the end of each stage: what was built, the findings, the
     departures, and the open items.
   - This is a proof of concept. Appearance checks are out of scope for
     now.

## Status as of 2026-11-30

| Stage | Status | Verification |
| --- | --- | --- |
| 0. Scaffold | Done | Clean `swift build --build-tests` with no warnings. `swift test` passed 16 tests. `swift run LayoutSpike` opened the control panel and the `lemuria_main` container window with no console output. |
| 1. Hierarchy model | Done | Clean `swift build --build-tests` with no warnings. `swift test` passed 56 tests. Three deliberate bugs were each caught. `LayoutModel` imports only Foundation. |
| 2. Window assignment and persistence | Done | Clean `swift build --build-tests` with no warnings. `swift test` passed 97 tests against temporary defaults suites, leaving none behind. Four of five deliberate bugs were caught, and the fifth was equivalent. |
| 3. Activity, focus, and close semantics | Done | Clean `swift build --build-tests` with no warnings. `swift test` passed 159 tests in five consecutive runs. Five deliberate bugs were each caught. The app launched with no console output. |
| 4. Windows and the source style | Done | Clean `swift build --build-tests` with no warnings. `swift test` passed 186 tests in 17 consecutive runs, leaving no autosave keys or suite files. Six deliberate bugs were each caught. Placement under all three policies is covered by hosted tests. The app launched with sample views and no console output. Appearance checks are out of scope for now. |
| 5. Outline and tabbed styles | Done | Clean `swift build --build-tests` with no warnings. `swift test` passed 204 tests in 9 consecutive complete runs after the last fix, checked by summary line, leaving no autosave keys or suite files. Six deliberate bugs were each caught. The app launched in each style with sample views and no console output. |
| 6. Detach and reattach | Done | Clean `swift build --build-tests` with no warnings. `swift test` ran 235 tests in each of 10 consecutive complete runs, checked by summary line, leaving no autosave keys or suite files. 8 runs passed. The other 2 failed only the pre-existing traffic test, which also failed 1 of 10 runs before this stage. Six deliberate bugs were each caught. The manual drag, cancel, placeholder, and keyboard menu checks passed. The VoiceOver checks were deferred by decision. |
| 7. Relaunch and legacy defaults | Done | Clean `swift build --build-tests` with no warnings. `swift test` passed 267 tests in each of 10 consecutive complete runs, checked by summary line, leaving no autosave keys or suite files. 11 deliberate bugs were each caught. The relaunch round trip passes under each policy. A manual import of this machine's Atlantis export placed the sample views in `lemuria_main` at Lemuria's saved frame. Comparing against Atlantis's own windows was dropped by decision on 2026-11-30. |
| 8. Objective-C bridge | Done | Clean `swift build --build-tests` with no warnings. `swift test` passed 286 tests in each of 10 consecutive complete runs, checked by summary line, leaving no autosave keys or suite files. 14 deliberate bugs were each caught. An Objective-C client drives the Swift implementation through Lemuria-shaped protocols, and an Objective-C view subclass keeps its instance and state through moves, drags, style switches, and collapsing the view list. |
| 9. Native window tabbing experiment | Done | Clean `swift build --build-tests` with no warnings. `swift test` passed 296 tests in each of 10 consecutive complete runs, checked by summary line, leaving no autosave keys or suite files. Six deliberate bugs were each caught. Tab group changes made in code map back to the store. `-nativeTabbing YES` showed native tabs with activity counts in the running app. Dragging tabs into another window and out of a window worked, confirmed manually by the user. |
| 10. Findings | Done | The [Findings](#findings) section answers the question at the top of this plan, from the stage notes. No code changed. |

The agent updates this table at the end of each stage.

On 2026-12-05, after the stages, the stand-in client gained the two
Atlantis call sites that the warning work changed, each with a bridge
test. See
[Atlantis changes since the spike](#atlantis-changes-since-the-spike).
A clean build had no warnings, and five full runs each passed 298 tests
in 44 suites, against 296 before. Breaking either call site failed its
test.

## Findings

Compiled in stage 10 on 2026-11-30 from the [stage notes](#stage-notes).

### Answer

**Scope of this answer.** The spike covers Lemuria's Nested View
System: the view hierarchy, windows, the three display styles, tabs,
dragging views between windows, activity, focus, and saving layout. It
also replaces RBSplitView in the sidebar. It does not cover Lemuria's
other areas:

- **Text Handling**, `RDTextView`, `RDScrollView`, and `RDLayoutManager`,
  the spawn output view. Decided on 2026-11-30: it will be replaced by a
  significantly redesigned version that reuses at most Lemuria's API
  shape, not its architecture.
- **The Chained List System**, `RDChainedListView` and its items, used by
  the Event Editor. Decided on 2026-11-30: it will also be redesigned,
  reusing at most the API shape.
- **RBSplitView in the spawn**, the split between output and input.
  Expected to be a straightforward change to `NSSplitView`. Not tried.

Within that scope: yes. Replacing Lemuria with a Swift implementation
built on AppKit and SwiftUI is feasible. Native components cover most of the work. A few
custom views fill the gaps, and delegates and glue code give Atlantis the
same management of spawns across tabs and windows through the
Objective-C API shape it uses today.

The evidence:

- **The behavior.** Every rule in the [behavior
  specification](#behavior-specification) is implemented and tested
  except W4, which is implemented but cannot be told apart in hosted
  tests. 296 tests pass in repeated full runs, and each stage's tests
  caught deliberate bugs. Lemuria's hierarchy, placeholders, window
  policies, remembered windows, activity, focus, closing, three display
  styles, and relaunch all work. Fourteen rules change Lemuria's
  behavior on purpose, and every change is listed below.
- **Tearing off, docking, and rearranging.** Rows and tabs drag to
  another window, to the desktop for a new window, and back, through
  `NSDraggingSession`. Escape cancels, and every move is also in the
  menus. With native window tabbing, AppKit's own tab drags work too,
  confirmed by hand.
- **The framework.** The UI is native AppKit: window controllers,
  `NSSplitViewController` with a sidebar item, a view-based source-list
  `NSOutlineView`, `NSToolbar`, `NSMenu`, and sheets. SwiftUI draws the tab
  strip and the control panel. The model imports only Foundation.
- **The glue.** A display controller protocol, a coordinator that
  applies the model's events in a fixed order, a drag controller, and one
  pattern for saving layout state. An Objective-C client that does not
  import Swift drives the implementation through Lemuria's selectors.
  Every manager call and notification Atlantis uses carries over
  unchanged, except the calls that reach Lemuria's window and display
  classes. Those move to two manager methods.
- **Spawn content.** An Objective-C `NSView` subclass kept its instance
  and state through moves, drags, every style, and collapsing the view
  list: its text, selections, unsent input, scroll position at the same
  size, and keyboard focus.
- **Size.** About 4,960 lines of Swift, 3,490 without comments and
  blank lines: 2,040 for the model, 2,570 for the window layer including
  the native tabbing experiment, and 350 for the bridge. Lemuria's nested
  view system is 5,140 lines of Objective-C, and it depends on
  RBSplitView (3,170) and PSMTabBarControl (7,420), which the Swift
  version does not need.

What remains unproven:

- **Atlantis itself.** Nothing was changed in Atlantis. A real
  `RDAtlantisSpawn`, with its output view, input view, split view, and
  tooltips, was not moved between windows, and Atlantis's source files
  that use Lemuria's window class were not changed. There were 11 at the
  end of the stages and 13 after the warning work. The stand-ins show
  the shapes work, not that every call site ports cleanly.
- **Scale.** Performance with many views and heavy traffic was not
  measured. Lookups scan every window.
- **Accessibility and appearance.** VoiceOver, full keyboard access, dark
  mode, and increased contrast were deferred by decision. The tests check
  accessibility labels and values, not what VoiceOver speaks.
- **Exact compatibility with saved state,** which is out of scope by
  decision. Lemuria's preferences and remembered windows are read under
  their own keys, and frames, sidebar widths, and expansion are imported
  on a best-effort basis.

### Behavior rules

Each rule's tests cite its ID in their names. Status uses the stage notes'
terms: confirmed means Lemuria's behavior is reproduced, and changed means
an intended difference.

| Rules | Status | Tests |
| --- | --- | --- |
| H1, H4 | Changed: empty paths and duplicate paths are refused. | `ViewPathTests`, `HierarchyTests`, `BridgeAPITests` |
| H2, H3, H5, H8 | Confirmed. Placeholders appear, are replaced, and collapse as in Lemuria. | `HierarchyTests`, `DetachTests` |
| H6 | Confirmed, with Lemuria's case-sensitive `compare(_:)`, so `chat10` sorts before `chat2`. | `SortingTests` |
| H7 | Confirmed: case-insensitive across windows, case-sensitive within one. See the open questions. | `LookupTests`, `BridgeAPITests` |
| A1, A2, A4, A5, A7 | Confirmed, in the model and in real windows, and across a relaunch. | `StoreAssignmentTests`, `WindowAssignmentTests`, `RelaunchTests` |
| A3, A6, A8 | Changed. See intended differences. | `StoreAssignmentTests`, `WindowAssignmentTests` |
| W1, W2 | Changed. See intended differences. | `TitleAndNavigationTests`, `ContainerWindowTests`, `RelaunchTests` |
| W3, W5, W6 | Confirmed. | `ContainerWindowTests`, `CloseTests`, `WindowCoordinatorTests` |
| W4 | Implemented, not verified, because no test window is ever key. | None |
| V1, V2, V5, V7 | Confirmed. V5 also holds for an Objective-C view subclass. | `CloseTests`, `FocusTests`, `WindowCoordinatorTests`, `BridgeContentTests` |
| V3, V4, V6 | Changed. See intended differences. | `FocusTests`, `TitleAndNavigationTests`, `BridgeAPITests` |
| Y1 to Y5 | Confirmed. | `ActivityTests`, `DisplayStyleTests`, `BridgeAPITests` |
| D1, D2, D4 | Confirmed. D1's width, collapse, and expansion are saved by the prototype itself. | `WindowCoordinatorTests`, `DisplayStyleTests`, `SynchronousPersistenceTests` |
| D3 | Confirmed, with one tab strip throughout. Also confirmed with native window tabbing. | `DisplayStyleTests`, `NativeTabbingTests` |
| G1 to G3, G5, G6, G9 | Confirmed. G9 is an addition. | `DetachTests`, `CloseTests` |
| G4, G7, G8 | Changed. See intended differences. | `DetachTests` |

Found wrong: none of the specified behaviors turned out wrong in
Lemuria's source or the tests. One rule was corrected from source: D1's
width comes from RBSplitView's saved state, which Lemuria applies after
the outline width (stage 7). A3's intended difference was extended in
stage 7, so a scattered window keeps its saved view-list state.

### Intended differences

All should ship. None changes what Atlantis's users rely on, and several
fix Lemuria defects.

| Rule | Difference | Ship |
| --- | --- | --- |
| H1 | Refuses empty paths and empty components. | Yes. Atlantis never creates them. |
| H4 | Refuses a second view with an open path, where Lemuria merged it and closed it. | Yes. Atlantis never does this on purpose. |
| A3 | Collapses a scattered window's view list only when the window is new and has no saved state, not every time a view resolves to it. | Yes. |
| A6 | Never creates a window while working out the remembered windows, and works them out after the move. | Yes. The timing difference in Atlantis was not checked, and only matters if a parent later moves elsewhere. |
| A8 | Ties for the most-populated window go to the earliest window, where Lemuria's order was unspecified. | Yes. |
| W1 | The title always follows the window's selection, and shows no `(null)`. | Yes. |
| W2 | The default 800×600 rect includes the title bar and toolbar, so new windows show less content than Lemuria's. | Optional. Adding the chrome to the default rect would match Lemuria. |
| V3 | The previous view is told it lost focus, where Lemuria told the new view. A closed view is not told. | Yes. |
| V4 | A selection in a background window does not take focus. | Yes. |
| V6 | Next and Previous View skip placeholders when they wrap. | Yes. |
| D3 | One tab strip in every case, where Lemuria switched to a plain tab view after a display change. | Yes. |
| G4 | A dropped window's title bar lands under the pointer, and Move to New Window offsets 24 points. | Yes. |
| G7, G8 | Nothing moves until a drop completes, and Escape cancels a drag, where Lemuria moved the view at once and on cancel. | Yes. |

### Where native components were not enough

| Need | What was built | Would a later macOS remove it? |
| --- | --- | --- |
| Tabs with close buttons, counts, and drag-out (D3) | A SwiftUI tab strip, with an AppKit view over each tab to start drags. `NSTabView` and `NSTabViewController` have none of the three, and SwiftUI's `onDrag` does not report where a drag ended. | No change in `NSTabViewController`. Native window tabbing already covers it (stage 9), with one window per view. |
| Activity lights and badges in sidebar rows (Y4) | A light button and a capsule badge in a standard `NSTableCellView`, from SF Symbols and system colors. | A SwiftUI `List` sidebar has `.badge(_:)`, but it was not tried, and it would change the sidebar's drag and expansion code. |
| A window that accepts dropped views (G3) | `ContainerWindow`, a small `NSWindow` subclass that adopts `NSDraggingDestination`, which `NSWindow` does not declare. | No. |
| Telling Escape from a drop outside every window (G8) | The drag controller reads the event that ended the drag, because AppKit reports both with the same empty operation. | No. |
| Saving frames, sidebar widths, and expansion | The `LayoutStatePersisting` pattern saves synchronously. AppKit's frame, split view, and outline autosave saved after windows closed, restored against early sizes, and leaked state into tests. | No. The autosave behavior is long-standing. |
| Lemuria's window resize when the view list collapses (D1) | The window resizes around the native sidebar collapse, which keeps the window's size. | No. Kept by decision, so the output keeps its width. |
| Native window tabbing's changes | Key-value observing of tab groups and a deferred reconcile, because AppKit posts no notification. Reordering is undone after the fact. | No. |

### Objective-C API shape

From stage 8's inventory:

- **Unchanged:** `+manager`, `addView:`, `removeView:`,
  `viewRequestedClose:`, `selectView:`, `selectNextActiveView`,
  `currentFocusedView`, `viewByPath:`, `viewByUid:`,
  `view:hasActivity:`, `hasActivitySelf:`, `activeViews`,
  `currentWindowUID`, the delegate's `weightForView:` and
  `nestedWindowToolbar:`, the `RDNestedViewDescriptor` methods Atlantis
  implements, and the three `RDLemuria…` notifications in Lemuria's
  order. The Swift class is `RDNestedViewManager` to the runtime, and the
  generated header declares Lemuria's selectors.
- **Changed:** `windowForUID:` and `renameWindow:withTitle:` use
  `NSWindow`. `-windowUIDForWindow:` and `-displayForWindow:` replace
  `[window isKindOfClass:[RDNestedViewWindow class]]` and `[window
  displayView]`, whose six display methods move to the returned object.
  The descriptor's tree methods become optional, because the model owns
  the tree. `NS_SWIFT_UI_ACTOR` on the protocols lets main-actor Swift
  adopt them without `@preconcurrency`.
- **Dropped:** `isLeopard`, the display class methods, and eleven
  methods Atlantis never calls.
- **What Atlantis would still change:** the 13 source files and three
  tests that use `RDNestedViewWindow`, `WindowingPreferences.swift`'s
  mapping from style to display class, and `EventEditor.m`'s `isLeopard`
  check. At the end of the stages there were 11 source files and one
  test. See [Atlantis changes since the spike](#atlantis-changes-since-the-spike).
  Scripting, events, toolbars, and `RDAtlantisSpawn` otherwise call
  kept selectors.

### Atlantis changes since the spike

Atlantis's [warning resolution](../../Documentation/WarningResolutionWorkplan.md)
finished on 2026-12-05 on the `warning-resolution` branch. It did not
change Lemuria, the `RDNestedViewDescriptor` methods, or
`RDAtlantisSpawn`'s interface. It did change some of the Atlantis call
sites that reach Lemuria. The [Lemuria migration plan's
summary](../../Documentation/LemuriaMigrationPlan.md#warning-resolution-status) covers
all of them. These affect this spike's port. The spike's API and
persisted defaults differ from Lemuria's on purpose, so each item is
work on Atlantis's side.

- **Files that use `RDNestedViewWindow`.** 13 source files and three
  tests, against 11 and one when the stages ended. The warning work
  added `Log System/RDLogOpener.m`, `Toolbar System/ToolbarSearch.m`
  and `Toolbar System/ToolbarSearchController.m`, and the toolbar tests
  in `RDAtlantisSpawnTests.swift`. Separately, `c783e6b` moved
  `Action-ToggleSpawnList.m`'s logic into `RDAtlantisMainController`'s
  `toggleSpawnListInWindow:` and added `SpawnListSidebarTests.swift`.
- **A window's own selected view.** Toolbar Search and Clear, and the log
  opener, now use the window's `displayView` and its `selectedView`
  instead of `currentFocusedView`, so each window acts on its own spawn.
  See [Toolbar Search can act on a different
  window](../../Documentation/DiscoveredBugs.md#toolbar-search-can-act-on-a-different-window)
  and [batch 125](../../Documentation/WarningResolutionArchive.md#batch-125-log-save-dialog-nib-ownership). The
  stand-in client's `selectedSpawnInWindow:` ports this through
  `displayForWindow:`, and a bridge test checks it.
- **Per-window rename sheets.** Since
  [batch 127](../../Documentation/WarningResolutionArchive.md#batch-127-per-window-rename-window-sheets), each
  window has its own Rename Window sheet, which renames only while
  `windowForUID:` still returns that window. The stand-in client's
  `renameWindow:to:` ports the check, and a bridge test covers a window
  that closes first. The sheet also reads its initial title straight
  from `lemuria.windowName.<uid>` in the standard defaults. The spike
  keeps titles in its own store, so the port must get the title from
  the manager instead.
- **Toolbar items released on close.** Since
  [batch 112](../../Documentation/WarningResolutionArchive.md#batch-112-toolbar-nib-loading), the Search and World
  Status items release a window's item on `NSWindowWillCloseNotification`,
  keyed by the window's ID. In the spike, `WindowCoordinator` drops a
  window's controller before closing it, so `windowUIDForWindow:`
  returns nil during that notification. Decided on 2026-12-05 to keep the
  spike as it is and record the item: the port must key or release these
  items another way.
- **World Notepads.** Since
  [batch 128](../../Documentation/WarningResolutionArchive.md#batch-128-save-and-close-world-notepads), closing a
  world saves its notepad and removes the notepad's view with
  `removeView:`, wherever it is placed. That is the same call as the
  stand-in client's `removeSpawnWithUID:`.
- **Lemuria's preferences.** With the profile directory added in
  `fdd5a2d`, Atlantis's own settings can live in a profile, but the
  `lemuria.*` keys stay in the application domain, where Lemuria reads
  them. See [Atlantis profiles](../../Documentation/AtlantisProfiles.md). The one-time
  read of Lemuria's keys must use the application domain.
- **macOS version.** The hosted test target moved to macOS 14.0 in
  [batch 184](../../Documentation/WarningResolutionArchive.md#batch-184-hosted-test-deployment-target). The app and
  the project stay at 13.5, and raising them is tracked in
  [#67](https://github.com/jimcheng256/Atlantis/issues/67). This
  package's `platforms` is still macOS 13.
- **Hosted tests to keep passing.** These Atlantis tests now cover seam
  behavior the port must keep:
  `testToolbarSearchCreatesSeparateItemsForRequestingWindows`,
  `testToolbarSearchAndClearOnlyAffectTheirOwnWindow`,
  `testClosedWindowReleasesSearchAndWorldStatusViews`,
  `testOpenLogRequiresTheActiveWorldsKeyWindow`,
  `testRenameSheetsKeepIndependentDraftsAndEndWithTheirWindow` and
  `testWorldCloseSavesAndRemovesItsNotepadInEitherPlacement`.

### Open questions

- **H7 case handling.** Lookup across windows ignores case, and lookup
  within a window does not, so paths that differ only by case are
  separate views, and the cross-window lookup returns the one added
  first. The spike keeps both, as Lemuria does. Making one rule
  everywhere is a product decision about how scripts and users type
  paths.
- **A8 tie-break.** The earliest window wins. Lemuria's was effectively
  random, so any fixed rule is an improvement. Confirm that the earliest
  window is the right one.
- **H6 sorting.** `chat10` sorts before `chat2`, as in Lemuria. A natural
  sort would be a deliberate change.
- **A6 timing.** Whether Atlantis stores a remembered window for each
  moved child was not checked. The spike's behavior reopens views in the
  same windows either way.
- **Closing a tab's subtree.** Lemuria removes tabs one at a time and may
  end on a different tab than the spike's nearest remaining tab. Not
  observed in Atlantis.
- **Window update order.** The coordinator updates windows in an
  unspecified order, so a moved view sometimes passes through no window
  on the way. Production code should use a fixed order.
- **Display preferences.** Small icons and the traffic icon apply at the
  next reload, not at once.
- **Sidebar arrow keys.** One arrow press moves focus into the selected
  view's input, as in Lemuria, so the keyboard cannot walk the rows.

### Decisions for you

- **The minimum macOS version.** Decided on 2026-11-30: macOS 14, for
  compatibility. It removes the frictions the spike hit at macOS 13:
  `@Observable`, `NSViewController.loadViewIfNeeded()`, and SwiftUI's
  `.selection` shape style were unavailable, and Swift Testing built the
  tests for macOS 14 while the package targeted 13. Atlantis's hosted
  test target moved to 14.0 on 2026-12-05, and raising the app and the
  project is tracked in
  [#67](https://github.com/jimcheng256/Atlantis/issues/67). Advancing it further
  is acceptable when that avoids development complications, such as
  APIs the redesigned output view needs. macOS 26 is the last release
  for Intel Macs, so a baseline above it cannot be built and tested on
  an Intel development Mac.
- **The tabbed style.** Keep the custom tab strip, or use native window
  tabbing. Native tabbing gives AppKit's tab drags, merging, overview,
  and accessibility, and content never changes windows. It costs a second
  window system beside the container windows that the source and outline
  styles need, flat tabs only, order that can only be restored after a
  user reorders, and care around AppKit's tab internals, which raised
  exceptions twice in the spike. Recommendation: keep the custom strip for
  increment 5, so all three styles share one window system, and revisit
  native tabbing afterward, as the migration plan already suggests.
- **Collapsing the view list.** Decided on 2026-11-30: keep Lemuria's
  window resize, so the main output keeps its width. The native
  collapse, which keeps the window's size, would widen the content on
  every toggle. That would reflow the output buffer, which may be long,
  and resend NAWS when it was negotiated: a change in columns in
  `SpawnController.updateScreenDimensions` posts
  `RDAtlantisMainScreenDidChangeNotification`, and `RDTelnetFilter`
  resends NAWS.
- **W2's default window.** Keep the full-size 800×600 frame, or add the
  chrome so new windows show Lemuria's content area.

### Recommendation for increments 4 and 5

- **Combine increments 4 and 5.** The spike's model and window layer were
  designed together, and the model's events drive the displays directly.
  Adapting Lemuria's display views to the new model first, as increment 4
  allows, would mean writing glue for code that increment 5 deletes.
- **Correct the migration plan.** It says to build the tabbed style with
  `NSTabViewController`, which cannot do what D3 needs, and to use frame
  autosave names, which proved unreliable. Use the spike's tab strip or
  native tabbing, and the `LayoutStatePersisting` pattern with a one-time
  read of Lemuria's keys.
- **Move into Atlantis:**
  - All of `LayoutModel`, as a Swift module or as sources in the app
    target. It imports only Foundation.
  - From `LayoutUI`: `WindowCoordinator`, `ContainerWindowController`,
    the display controllers and their cells, the tab strip, `ContentHost`,
    `DragController`, `MoveMenu`, `LayoutCommands`, `ConfirmationText`,
    and `LayoutPersistence`.
  - `LayoutBridge`'s `NestedViewManager`, with the protocols moved from
    `AtlantisStandIn` into Atlantis, either as Objective-C headers with
    `NS_SWIFT_UI_ACTOR` or as `@objc` Swift protocols.
  - `LegacyLayoutImport`'s key handling, as a one-time read of Atlantis's
    own defaults rather than an import from a file.
  - The hosted tests, adapted to Atlantis's test target.
- **Leave behind:** the control panel, `SpikeSession`, the mock content,
  the mock toolbar, the stand-in spawn and client, and, unless the
  tabbed-style decision picks it, `NativeTabbingCoordinator`.
- **Before or during the port:** see the [port checklist](#port-checklist).

### Port checklist

Work to plan for if the port goes ahead. None of it blocks the decision to
port. Record what the accessibility and appearance checks find, and fix
it in the port rather than in the spike.

**Decide first**

- [ ] The tabbed style: the custom tab strip or native window tabbing.
- [x] Collapsing the view list: keep Lemuria's window resize, decided on
  2026-11-30.
- [x] The minimum macOS version: macOS 14, decided on 2026-11-30, and
  open to advancing further to avoid development complications.
- [ ] W2's default window: the full-size 800×600 frame or Lemuria's
  content area.
- [ ] H7 case handling and the A8 tie-break, from the open questions.
- [ ] What happens to a second view whose path is already open. Lemuria
  merges it into the first and calls its `close`, which disconnects a
  world's main view. The spike refuses it (H4), and through the bridge
  the descriptor is neither shown nor closed, and the caller is not told.
  Close it, report the refusal, or give it its own window.
- [x] Update the [Lemuria migration plan](../../Documentation/LemuriaMigrationPlan.md):
  combine increments 4 and 5, and replace `NSTabViewController` and
  frame autosave names. Done on 2026-12-05.

**Engineering**

- [ ] Make the coordinator update windows in a fixed order, so a moved
  view always reparents the same way.
- [ ] Raise the deployment target to macOS 14: the app target and
  project settings in `Atlantis.xcodeproj`, the macOS 13.5 lines in
  `AGENTS.md` and the README's setup notes, the spike package's
  `platforms`, and Lemuria's project while it is still built. Tracked
  in [#67](https://github.com/jimcheng256/Atlantis/issues/67). The test
  target moved to 14.0 in batch 184.
- [ ] Give every world instance a unique base path, chosen in one place
  when the instance is created. Atlantis builds base paths in five
  places, and only the address book's second copy, the World menu's
  double connect, and the script bridge add a number such as
  "Avalon (2)". Auto-connect and auto-open at launch
  (`WorldCollection.m`) and shortcut files
  (`RDAtlantisMainController.m`) use the plain name, so two worlds with
  the same name and character can open at the same path. Read from
  source, not run: their main views then share a path and a window,
  Lemuria closes the second, and its removal also drops the first from
  the connected-worlds registry, which is keyed by lowercased path.
- [ ] Make the World menu match an open world by its UUID, as the script
  bridge does, not by name. It now reuses any open world with the same
  name, so choosing a second world named "Avalon" focuses or reconnects
  the first, even when they point at different servers. The address book
  does the same when the open world is not connected.
- [ ] Wire `RDAtlantisSpawn` and `WorldNotesView` to the kept protocols.
  Move a real spawn between windows and switch styles, and check its
  output, input, split view, scroll position, and tooltips. Keep the
  notepad's save and `removeView:` when its world closes.
- [ ] Keep a spawn's output at the end through resizes, such as style
  switches and collapsing the view list, which shift its scroll position
  by a few points.
- [ ] Consider keeping the output's size in the other cases that change
  it, as the collapse decision does: switching between the sidebar
  styles and the tabbed style changes its width, and hiding the tab bar
  changes its height. Both reflow the output and can resend NAWS, as
  they do in Lemuria.
- [ ] Replace `RDNestedViewWindow` uses in Atlantis's 13 source files and
  three tests, the display classes in `WindowingPreferences.swift`, and
  `EventEditor.m`'s `isLeopard` check. Port the window-scoped lookups in
  Toolbar Search and the log opener to `displayForWindow:`.
- [ ] Release the Search and World Status toolbar items when a window
  closes without asking the manager for the closing window's ID, which
  it no longer knows during `NSWindowWillCloseNotification`.
- [ ] Have the Rename Window sheet get its initial title from the
  manager, not from `lemuria.windowName.<uid>` in the standard defaults.
- [ ] Read Lemuria's preferences, remembered windows, frames, sidebar
  widths, and expansion once, from Atlantis's own defaults. Use the
  application domain, which holds the `lemuria.*` keys even when Atlantis
  runs with a profile directory.
- [ ] Apply the small icons and traffic icon preferences at once, as
  Lemuria does for small icons.
- [ ] Cover W4 with a test, by giving the coordinator an injected check
  for whether any window is key, as it already takes `activate`.
- [ ] Measure with many views and heavy traffic, including lookups,
  which scan every window.

**Tests**

- [ ] Keep the practices the spike needed: temporary defaults suites,
  checking each run's summary line, no nested event loops, and waiting
  with deadlines.
- [ ] Keep Atlantis's hosted seam tests passing, listed in
  [Atlantis changes since the spike](#atlantis-changes-since-the-spike).
- [ ] Clean up each test's own windows only. `CoordinatorFixture` still
  closes every fixture's windows after each test.
- [ ] Look into main-actor tasks waiting tens of seconds to resume in
  the full parallel suite (stage 7).

**VoiceOver**

Run with VoiceOver on, with sample views and traffic, in the source,
outline, and tabbed styles:

```sh
swift run LayoutSpike -openSampleViews YES -startTraffic 5
```

- [ ] Sidebar rows read the view's name, "folder" for a placeholder,
  expanded or collapsed, and the count as "3 unseen lines". A
  placeholder is reported as unavailable.
- [ ] A count change is spoken, or at least read the next time the row
  is reached. A collapsed row reads its total, and an expanded row its
  own count (Y4).
- [ ] The outline style's light reads "Unseen activity" or "Unseen
  activity in views below", and its close button, which appears on
  hover, can be reached.
- [ ] Move to New Window and Move to Window from the View menu and the
  row's context menu (VO-Shift-M) announce the result, and focus lands in
  the moved view.
- [ ] Each tab and its close button can be reached. The selected tab is
  announced, and closing a tab leaves focus somewhere sensible.
- [ ] Selecting a row moves keyboard focus into the view's input, as in
  Lemuria. Rows can still be read with VO-Shift-Down and VO-Up and
  VO-Down. Decide whether plain arrow keys should walk the rows instead.
- [ ] With `-nativeTabbing YES`, if that style is chosen: tabs and their
  counts are read.

**Full keyboard access**

With Keyboard navigation on in System Settings:

- [ ] Tab reaches the sidebar, the tab strip, each tab's close button,
  and the toolbar items, each with a visible focus ring. Space activates
  them.
- [ ] Closing a view is possible without the hover button, at least
  with Close View (Command-W).

**Appearance**

Check each style in each of these:

- [ ] Light and dark mode.
- [ ] Increase contrast.
- [ ] Reduce transparency, which affects the tab strip's `.bar` material
  and the sidebar's background.
- [ ] A non-blue accent color and highlight color.

In each, check that:

- [ ] Badges and their text are readable, including on a selected row.
- [ ] The red and yellow lights can be told apart. They also carry text
  values, so color is not the only cue.
- [ ] The selected tab stands out, and tab close buttons and counts have
  enough contrast.
- [ ] Placeholder rows look dimmed.
- [ ] With native tabbing, counts are readable on unselected tabs.

## Scope

In scope:

- A Foundation-only model of the view hierarchy, windows, assignment,
  activity, focus, and persistence.
- An AppKit window layer with the source, outline, and tabbed display
  styles, live style switching, and drag between windows.
- A control panel that drives the model the way Atlantis would.

Out of scope:

- World connections, MUD protocols, output filtering, and scripting.
- Styled spawn input and output. Each view's content is a mock described
  below.
- The Event Editor and the chained list.
- Objective-C interop with Atlantis itself. Stage 8 proves the API shape
  against Objective-C stand-ins for Atlantis's callers and views, inside
  the package. Before stage 8, do not add `@objc` names.
- Localization and final visual design.
- Testing in light mode, dark mode, and increased contrast. Use semantic
  colors as the guidelines say, but do not block a stage on checking
  them.
- Exact fidelity to Atlantis's window placement, sizing, and saved-state
  format. Decided on 2026-11-30: close enough is enough. The spike must
  reproduce Lemuria's essential view management, show the UI framework
  can carry it, and support tearing off, docking, and rearranging views.
  The stage 7 import of Lemuria's keys is best effort.

## Project layout

Build the prototype as a Swift package in `Prototypes/LayoutSpike/`. It is
intentionally not referenced by `Atlantis.xcodeproj` and does not link
Lemuria. Open it in Xcode with `Package.swift`, or build it from the
command line.

```text
Prototypes/LayoutSpike/
  Package.swift
  Sources/
    LayoutModel/      Foundation only, no AppKit or SwiftUI imports
    LayoutUI/         AppKit window, display, and drag layer
    LayoutSpike/      Executable: app delegate, menus, control panel, mocks
    AtlantisStandIn/  Objective-C stand-ins for Atlantis (stage 8)
    LayoutBridge/     The Objective-C bridge, shaped like Lemuria (stage 8)
  Tests/
    LayoutModelTests/
    LayoutUITests/
  README.md           How to build, run, and test the prototype
  LayoutPrototypePlan.md  This plan, its stage notes, and the findings
```

Package settings:

- `swift-tools-version` 6.0 or later, with `platforms: [.macOS(.v13)]`
  and the Swift 6 language mode, so strict concurrency checking is on.
- All sources are Swift, except stage 8's Objective-C target, which
  stands in for Atlantis. `@objc` names appear only in stage 8's bridge
  target.
- Mark UI types `@MainActor`. Keep model types `Sendable` value types
  where practical, with a `@MainActor` store that owns mutable state.
- The executable sets up `NSApplication` in code with an
  `NSApplicationDelegate`, uses the regular activation policy, and builds
  a standard main menu in code. It needs no Info.plist or bundle.

Commands:

```sh
cd Prototypes/LayoutSpike
swift build
swift test
swift run LayoutSpike
```

Swift Testing does not load under the Command Line Tools. Use full Xcode:
select it with `xcode-select`, set `DEVELOPER_DIR` for the commands above,
or open the package in Xcode. The package README records the toolchain
that worked.

## Mock content

Each real view's content is a `MockContentViewController`:

- An `NSSplitViewController` with an output `NSTextView` above an input
  `NSTextView`. Both are plain and unstyled, in scroll views created with
  `NSTextView.scrollableTextView()`, and use Auto Layout.
- The output is read-only. Pressing Return in the input appends
  `> <text>` to the output and clears the input.
- `appendOutput(_:)` appends a line and scrolls to the end.
- Focusing the view makes the input the first responder.
- The controller creates its view once. The window layer must reparent
  this same `NSView` instance and never recreate it.

## Control panel

The executable opens a SwiftUI control panel in its own window. It is not
a container window, so making it key clears the focused view, as Lemuria
does for non-container windows. The panel provides:

- Add a world, with optional character, which creates a top-level view.
  Add a spawn under any path, such as `Avalon:chat` or
  `Avalon:chat:ooc`.
- For each real view: set the weight, toggle whether it is live, send a
  line of output, select it, and request a close.
- Start and stop random traffic. A timer sends output to random views at
  a configurable rate.
- Preferences: display style, grouping policy, dragging, small icons,
  traffic icon, and skipping close confirmation.
- An inspector that shows each window's tree, the selected and focused
  view, activity counts, remembered mappings, and the count of active
  views that Atlantis would show as a Dock badge.
- An event log of model events.
- **Simulate relaunch**, which closes every window without closing the
  views' sessions, then adds the same views again in their original
  order.
- **Reset defaults**, which clears the prototype's defaults suite.

Build the panel from standard SwiftUI controls: a `NavigationSplitView`
or `Form` with `Section`, `Picker`, `Toggle`, `Stepper`, `TextField`, and
`Button`, a `List` with `OutlineGroup` for each window's tree, and a
`Table` for the event log. Bind it to a `@MainActor` `ObservableObject`
adapter over the store, because `@Observable` requires macOS 14.

The prototype uses its own defaults suite, `LayoutSpike`. Lemuria's key
names are used where the plan names them. The prototype's own `layout.*`
keys hold the frames, sidebar widths, view-list collapse, and expansion
state, as described in D1, W2, and
[Persisting layout state](#persisting-layout-state). Tests use a temporary
suite for each test case.

## Behavior specification

These rules describe Lemuria's current behavior unless marked as an
intended difference. Tests cite rule IDs. When source inspection is
uncertain, the rule says what to verify.

### Hierarchy

- **H1.** A view path is a colon-separated list of names. The first
  component is the world. Atlantis uses the world's display name or the
  world and character name. Children are spawns and other views, such as
  `Avalon:Notepad` or `Avalon:chat`. Deeper levels are allowed. Lemuria
  does not validate paths. Intended difference: the prototype rejects
  empty paths and empty components.
- **H2.** Each window holds its own forest of nodes. When a view arrives
  in a window that lacks its ancestors, the window creates placeholder
  nodes for them. A placeholder is a folder with a generated UID, the
  last path component as its name, and a weight from the weight
  provider. It cannot be selected and appears disabled.
- **H3.** When a real view arrives for a path that holds a placeholder,
  the real view replaces the placeholder and adopts its children.
- **H4.** Lemuria merges a second real view with the same path into the
  first one and closes the second. Atlantis never does this on purpose.
  Intended difference: the model rejects a duplicate real path and
  emits an error event.
- **H5.** Removing a view removes and closes its subtree. Placeholders
  left with no children are removed, repeating up the tree.
- **H6.** Siblings and top-level nodes sort by weight, highest first,
  then by name in ascending order. Lemuria's name comparison is
  case-sensitive. A weight provider supplies weights. Atlantis returns
  the spawn's configured weight, or `atlantis.mainview.weight` for a
  world, and 0 by default. Changing a weight re-sorts.
- **H7.** Finding a real view by path across all windows is
  case-insensitive. Finding a node by path within a window's tree is
  case-sensitive. Preserve both, and list the difference in the
  findings. Paths that differ only by case are separate views, and the
  case-insensitive lookup returns the one added first.
- **H8.** A view's UID is stable and separate from its path.

### Window assignment

The policy is stored in `lemuria.window.behavior`. Its values are
`default`, shown as automatic, `contained`, and `scattered`. The
default is `default`.

- **A1.** A real view's remembered mapping, `lemuria.viewWindow.<path>`,
  wins under every policy.
- **A2.** `contained` places the view in the window `lemuria_main`.
- **A3.** `scattered` places the view in the window `window:<viewUID>`.
  A window created this way starts with its view list collapsed. Lemuria
  collapses the view list each time it resolves a scattered view's
  window. Intended difference: the prototype collapses it only when it
  creates the window and has no saved view-list state, so a list the user
  expanded stays expanded after a relaunch.
- **A4.** `default` walks up the view's ancestors, nearest first. For
  each ancestor, if a real view with that path is open, use its window.
  Otherwise, if the ancestor path has a remembered mapping, use that
  window. If no ancestor resolves, use the open window with the most
  nodes, counting nested nodes and placeholders. If no window is open,
  use `lemuria_main`.
- **A5.** If the resolved window is not open, create it with that ID.
- **A6.** After a move places view V in window W, for V and each real
  descendant D, compute the window the policy would choose for D while
  ignoring D's own mapping. If it is W, delete D's mapping. Otherwise
  store W. Intended difference: this calculation must not create
  windows. In scattered mode, Lemuria's calculation can create one. The
  prototype computes the policy after the move, leaving D's own subtree
  out of the open views and window counts, so the answer is where D
  would open if it were reopened now. Lemuria computes it partway
  through the move. See the stage 2 notes.
- **A7.** A window created by a drop gets a new unique ID with the
  prefix `lemuria_window:`. The ID persists and is reused when the
  remembered mappings name it after relaunch.
- **A8.** Lemuria breaks ties for the most-populated window in
  dictionary order, which is unspecified. Intended difference: the
  earliest created window wins.

### Windows

- **W1.** The window title is `<name> - <view>` when the selected view
  is top level, and `<name> - <world> (<view>)` when it is nested.
  `<name>` is the custom name in `lemuria.windowName.<windowID>`, or the
  app name if there is none. A Rename Window command sets the custom
  name. Lemuria updates the title only when a view gains focus, and
  formats a missing selection as `(null)`. Intended difference: the
  title always reflects the window's selection, and is just `<name>`
  without one.
- **W2.** Each window's frame persists by window ID. The default content
  rect is 800 by 600 at (200, 300). Lemuria writes
  `lemuria.windowPos.{x,y}.<id>` and
  `lemuria.windowSize.{width,height}.<id>`, and also sets the frame
  autosave name to the window ID. The prototype saves the frame
  descriptor synchronously in `layout.windowFrame.<id>` whenever the
  window moves or resizes, and at teardown, rather than using AppKit's
  frame autosave. Container windows use `.fullSizeContentView`,
  so the 800 by 600 rect includes the title bar and toolbar, and the area
  below them is shorter than Lemuria's. When a window has no saved frame,
  it opens at Lemuria's saved frame instead and saves that as its own.
  Lemuria's position is the frame's origin, and its size is the area below
  the title bar and toolbar, so the frame adds the window's chrome. As in
  Lemuria, the position and the size each apply only when both of their
  values are nonzero.
- **W3.** Each window gets a toolbar from a toolbar provider, with the
  window ID as its identifier and autosaved configuration. The mock
  toolbar has Toggle View List, Previous View, Next View, Close View, and
  Rename Window items.
- **W4.** A new window becomes key only if no window is key. Otherwise
  it is ordered front.
- **W5.** A window with no nodes left closes itself. The exceptions are
  a window that is the source of a drag in progress and a window that is
  already closing. Because the prototype changes nothing until a drop
  completes (G7), a drag source never empties mid-drag, and a closing
  window's views close in one command, so neither exception arises.
- **W6.** When the user closes a window that contains a live top-level
  view, a sheet asks "Do you really want to close this window?" with
  "Closing a window will close all the views within it." Confirming
  closes every view in the window. Without live views the window closes
  immediately.

### Views and focus

- **V1.** A close request closes the view at once when
  `lemuria.askViewClose` is true or the view is not live. Despite its
  name, a true value skips confirmation. Otherwise a sheet asks "Do you
  really want to close this view?" with the view's close information
  string. Atlantis does not expose this preference in its UI.
- **V2.** Selecting a view selects it in its window, makes the window
  key, and focuses the view.
- **V3.** Focusing a view sends unfocus to the previous view and focus
  to the new one, clears the new view's activity, updates the window
  title, validates the toolbar, and posts a selection-changed event.
  When the key window changes, Lemuria sends the unfocus to the new view
  instead of the previous one. Intended difference: the previous view is
  unfocused. A view that closed is not told it lost focus.
- **V4.** When a container window becomes key, its selected view gains
  focus. When another window becomes key, or the app resigns active, no
  view has focus. When the app becomes active, the key container
  window's selected view gains focus. Lemuria also focuses any view whose
  display selects it, even in a window that is not key. Intended
  difference: focus is always the key container window's selection while
  the app is active, so a selection in a background window does not take
  focus.
- **V5.** A view's content `NSView` instance stays the same across
  moves, style switches, and selection changes.
- **V6.** Next and Previous View follow the window's display order and
  wrap. In the source and outline styles, the order is the visible rows,
  skipping placeholders, so children of collapsed rows are skipped. In
  the tabbed style, it is tab order. Lemuria's source style wraps to the
  first row even when it is a placeholder, and then selects nothing.
  Intended difference: wrapping skips placeholders too.
- **V7.** Select Next Active View selects the view whose activity began
  earliest.

### Activity

- **Y1.** Output counts as activity only when the view is not focused or
  the app is inactive. Each counted event increments the view's count.
  Output on the focused view while the app is active clears any activity
  the view has.
- **Y2.** A view's first counted activity emits a has-activity event,
  and clearing it emits a no-activity event. Atlantis's Dock badge is
  the number of views with activity.
- **Y3.** A view has activity if it or any descendant has activity. Its
  total count is its own count plus its descendants' counts.
- **Y4.** The source style shows the view's own count when its row is
  expanded and the total when collapsed. The outline style shows a red
  light for the view's own activity and a yellow light for a collapsed
  row whose descendants have activity. Hovering the light shows a close
  button, and clicking it requests a close. The tabbed style shows the
  view's own count on its tab.
- **Y5.** Closing a view clears its activity.

### Display styles

The style is stored in `lemuria.display.style`. Its values are `source`,
`tabbed`, and `outline`. The default is `source`.

- **D1. Source style.**
  - A sidebar and a content area. The sidebar width and collapse state
    persist per window. The default width is 200. Lemuria stores the
    width in `lemuria.outlineView.width.<windowID>`, where 0 means
    collapsed. The prototype saves the width in
    `layout.sidebarWidth.<windowID>` whenever the divider moves, and the
    collapse state in `layout.viewListCollapsed.<windowID>` through the
    store. It restores the width once the window has its final frame,
    because a width restored against a smaller size can be undone by later
    layout. Lemuria also restores RBSplitView's autosave,
    `RBSplitView V <windowID>`, after the outline width, so that state wins:
    its first width, negative when the list is collapsed, raised to
    Lemuria's minimum of 120. The import reads it, then falls back to the
    outline width, where a width below 120 means the default.
  - Top-level rows are larger than nested rows: 32 and 16 points with
    matching icons in Lemuria. With `lemuria.display.smallicons` set,
    every row is small. The prototype may use the system's source-list
    row sizes instead of exact point values.
  - A row's expansion state persists per window and is reapplied as
    views arrive. Lemuria stores it in
    `lemuria.itemExpanded.<windowID>.<path>`. The prototype saves the
    expanded paths in `layout.expandedPaths.<windowID>` as rows expand and
    collapse, keeping paths of rows that are not open, and expands saved
    rows whenever the outline reloads. The import maps Lemuria's keys whose
    value is true. The window ID and the path can both contain periods, so
    a key is matched to the longest window ID that another key in the
    export names. Selecting a nested view expands its ancestors.
  - If the selection disappears, select the last selected view, or else
    the first real view. Lemuria's last selected view is the one being
    removed, so in practice this selects the first real view.
  - Collapsing the view list shrinks the window by the sidebar width,
    and expanding it grows the window, with a minimum sidebar width of
    25 points. Use the native sidebar collapse of `NSSplitViewItem` and
    adjust the window frame around it, because native collapse does not
    resize the window. Record in the findings whether the native
    behavior, which keeps the window size, would be acceptable instead.
  - A key press in the sidebar that the sidebar does not handle moves
    focus to the selected view and is sent there.
- **D2. Outline style.** The same as the source style, but every row is
  small. It adds the activity lights from Y4. With
  `lemuria.display.trafficIcon` set, it shows a small view icon in the
  name column. Draw the lights and the hover close button with SF
  Symbols and system colors rather than Lemuria's images.
- **D3. Tabbed style.**
  - One tab per real view, in tree order. Placeholders have no tab.
  - Each tab has a close button that requests a close, and shows the
    count from Y4.
  - Tabs can be dragged out. Tabs cannot be reordered, because order
    follows weight.
  - Closing the selected tab selects the previous tab, or the next tab
    when it was first.
  - Collapsing the view list hides the tab bar.
  - Intended difference: Lemuria starts with the PSMTabBarControl style
    but switches to a plain `NSTabView` after a display sync, such as a
    small-icons change. The prototype uses one tab strip throughout.
- **D4.** Changing the style rebuilds every window's display and keeps
  its tree, selection, expansion state, and content views. The window
  keeps its frame, and the view list keeps its collapse state without
  resizing the window. The source and outline styles save the sidebar's
  width and expansion under the same keys, so they carry over. The old
  display finishes its layout state first: it saves, then stops saving,
  so its teardown layout cannot overwrite the new display's.

### Detach and reattach

- **G1.** A drag can start from any sidebar or outline row, including a
  placeholder, or from a tab. The dragged node's whole subtree moves.
- **G2.** Setting `lemuria.dragging.disabled` turns off dragging.
- **G3.** Dropping on any container window moves the subtree there,
  selects the dragged view, and makes that window key. If the target
  holds placeholders for the same paths, H3 applies. The move command
  asks for the target to become key, so menu moves do the same.
- **G4.** Dropping anywhere else creates a new window at the drop point
  with the source window's content size. Lemuria puts the new content
  rect's origin, its bottom-left corner, at the drag image's end point.
  Intended difference: the prototype puts the window's top-left corner
  at the pointer, so the title bar lands under it. Move to New Window
  places the window 24 points down and right of its source.
- **G5.** Dropping on the source window changes nothing.
- **G6.** If the move leaves the source window empty, the source window
  closes after the drop.
- **G7.** Intended difference: Lemuria removes the view from its source
  window when the drag starts and uses `sleep(1)` for same-window drops.
  The prototype leaves the source unchanged until the drop completes.
- **G8.** Intended difference: canceling a drag, including with Escape,
  changes nothing. Lemuria's end-of-drag handler ignores the drag
  operation and looks up the window at the end point. A canceled drag
  therefore moves the view into the window under the pointer, or into a
  new window there. AppKit reports a canceled drag and a drop outside
  every destination with the same empty operation, so the prototype
  treats the drag as canceled when the event that ended it was Escape.
- **G9.** Addition for keyboard and accessibility use: the view menu and
  the sidebar context menu have Move to New Window and a Move to Window
  submenu that lists the other windows by title. These commands use the
  same model operation as a drop.

## Architecture

### LayoutModel

- `ViewPath` is a value type. It has components, a parent, ancestors
  nearest first, case-sensitive equality, and a case-insensitive lookup
  key.
- `ViewID` and `WindowID` are string-backed identifiers.
- `ViewRecord` describes a real view: its ID, path, weight, and live
  state. Its name is the last path component, as Atlantis names spawns
  and the notepad. The UI layer keys content by view ID, so there is no
  separate content token. The model never holds AppKit objects.
- `Node` is either a real view or a placeholder, with sorted children.
- `WindowState` holds a window's ID, forest, selected view, last
  selected view, view-list collapse state, and expanded paths. The store
  keeps the windows' creation order.
- `LayoutStore` is `@MainActor` and owns every window, the view
  registry, activity counts and order, the focused view, and whether the
  app is active. All mutations go through commands:
  - add view, remove view, request close, and confirm close
  - move a subtree to a window, or to a new window. The UI layer sets
    a new window's frame
  - select, focus, record activity, and set app active
  - request window close and confirm window close, rename window
  - set style, set policy, set weight, and set live state
  - next view, previous view, and select next active view
- Each command returns and publishes `LayoutEvent` values, such as
  window created, node inserted, node removed, selection changed,
  activity changed, confirmation needed, title changed, and error. The
  UI layer applies these events. Tests assert on them.
- `WindowAssignment` is a pure function from a view path, the
  `LayoutStore` state, preferences, and remembered mappings to an
  existing or new window ID. It implements A1 through A8 and has no side
  effects.
- `LayoutDefaults` wraps an injected `UserDefaults` and reads and writes
  the Lemuria key names used in this plan.
- `LegacyLayoutImport` reads an export of Atlantis's defaults and writes
  Lemuria's layout state to a `LayoutDefaults`. It copies preferences,
  remembered mappings, names, and frames under Lemuria's keys, and maps
  sidebar widths, collapse, and expanded rows to `layout.*` keys.
- The host supplies placeholder weights as a main-actor closure from a
  path to a weight, passed to the store's initializer. The spike's
  control panel supplies it, as Atlantis's main controller would. The
  `ToolbarProviding` protocol returns an `NSToolbar`, so it lives in
  `LayoutUI`.

### LayoutUI

- `WindowCoordinator` observes the store's events. It creates and closes
  one `ContainerWindowController` per `WindowState`. The host supplies
  each view's content controller by view ID and keeps it for the life of
  the view. Each batch of events is applied in a fixed order: create
  windows, reload their view lists, apply collapse and selection changes,
  set titles, close emptied windows, show new windows, then activate and
  focus. Content therefore moves into its new window before an emptied
  window closes.
- `ContainerWindowController` is an `NSWindowController` that owns the
  `NSWindow`, its `NSToolbar`, its saved frame, and its close
  confirmation sheet. Without a saved frame, it opens at Lemuria's (W2). It is the window's delegate and sends focus,
  close, and key-window changes to the store. Its content view
  controller is the style's display controller.
- `DisplayController` is a protocol that each style's `NSViewController`
  implements. It reloads from `WindowState`, applies selection, refreshes
  activity, reports display order for V6, collapses and expands the view
  list, and persists its layout with the `LayoutStatePersisting` pattern.
  A `DisplayContext` gives
  it activity counts, icon preferences, and the select, close, and key
  forwarding actions. `DisplayFactory` makes the display for a style.
- `SidebarDisplayController` serves the source and outline styles in two
  modes. Its outline reloads in full after structural events, reusing an
  item object per view ID so expansion survives. Positions come from
  `WindowState`, not from the events.
- `TabbedDisplayController` puts a SwiftUI tab strip above the content
  host.
- `ContentHost` is an `NSViewController` that shows the selected view's
  content controller. It swaps child view controllers with
  `addChild(_:)` and `removeFromParent()` and reparents their existing
  views. Content that adopts `FocusableContent` takes keyboard focus
  when its view gains focus (V3).
- The source and outline styles use an `NSSplitViewController` whose
  first item is `NSSplitViewItem(sidebarWithViewController:)`. The
  sidebar is a view-based `NSOutlineView` with `style = .sourceList`,
  using `NSTableCellView` rows. A row's content may be SwiftUI in an
  `NSHostingView`.
- The tabbed style puts a tab strip above the `ContentHost`. The tab
  strip is custom, because `NSTabViewController` and `NSTabView` have no
  close buttons, badges, or drag out. Build it in SwiftUI or from
  standard AppKit controls, as described in the guidelines.
- `DragController` owns the drag rules. Rows use the outline view's
  native drag source methods. Tabs start an `NSDraggingSession` from an
  AppKit view over each tab's label. Both write an `NSPasteboardItem`
  with a custom `UTType` that carries the view ID. Container windows are
  a small `NSWindow` subclass that adopts `NSDraggingDestination` and
  records an accepted drop. A drop that ends outside a container window
  is detected in `draggingSession(_:endedAt:operation:)`. Every outcome
  goes through the coordinator's `move(_:_:)`, which the Move to Window
  commands also use, after the session has ended.

### LayoutBridge

- `NestedViewManager`, named `RDNestedViewManager` in the Objective-C
  runtime, adopts the Objective-C `RDNestedViewManaging` protocol over a
  store and a coordinator. `+manager` returns the instance the host sets.
- A descriptor's `viewUID` is its `ViewID`. Its `view` is hosted by a
  `DescriptorContent` view controller, so the same `NSView` instance
  moves between windows.
- The manager turns store events into descriptor calls and Lemuria's
  notifications: `viewWasUnfocused` before the coordinator focuses the
  next view, `viewWasFocused` through `FocusableContent`, activity
  notifications, then `RDLemuriaViewSelectionDidChange`, and `close` as
  each view leaves.
- `WindowDisplay` answers what Atlantis asked of a window's Lemuria
  display, through `-displayForWindow:`.
- `AtlantisStandIn` declares the protocols in Objective-C and holds the
  stand-in spawn and client. It does not import Swift.

### Native tabbing experiment

`NativeTabbingCoordinator` in `LayoutUI` replaces `WindowCoordinator`
when the app launches with `-nativeTabbing YES`. Each real view has its
own `NSWindow`, and each store window is a native tab group. It mirrors
the store into the groups, and maps tab selection, moved and merged tabs,
reordering, and tab close buttons back to the store. See the stage 9
notes.

## Implementation guidelines

### Swift

- Write idiomatic Swift. Use value types, enums with associated values,
  protocols, and `Result` or typed errors. Prefer exhaustive `switch`
  statements to booleans and stringly typed states.
- Do not force unwrap or force cast outside tests. Model invalid input
  as errors or events.
- Deliver store events synchronously on the main actor, so tests are
  deterministic. Use Combine or a simple observer list for
  subscribers, not unstructured `Task` hops.
- Keep types small and focused. A style's view controller should not
  know about other styles.
- Write model tests with Swift Testing (`import Testing`). Hosted UI
  tests may use XCTest when they need `XCTestExpectation` or the run
  loop. Record the choice in the package README.

### AppKit

Use these components unless a stage records a reason not to.

| Need | Native component |
| --- | --- |
| Windows | `NSWindowController`, `NSWindow` with `.fullSizeContentView`, `frameDescriptor` and `setFrame(from:)` |
| Sidebar and content | `NSSplitViewController`, `NSSplitViewItem(sidebarWithViewController:)` |
| View list | View-based `NSOutlineView` with `.sourceList` style, `NSTableCellView` |
| Layout state | The `LayoutStatePersisting` pattern, not AppKit's autosave. See [Persisting layout state](#persisting-layout-state) |
| Toolbar | `NSToolbar` with an `NSToolbarDelegate` and autosaved configuration, plus `.sidebarTrackingSeparator` in the sidebar styles. Toggle View List is a custom responder-chain command rather than `.toggleSidebar`, because the tabbed style has no sidebar. The sidebar styles implement it with the split view's native collapse. |
| Commands | Responder-chain actions, `NSMenuItemValidation`, `NSUserInterfaceValidations` |
| Window menu | `NSApp.windowsMenu` |
| Confirmations | `NSAlert.beginSheetModal(for:completionHandler:)` |
| Drag and drop | `NSOutlineView` drag source methods, `NSDraggingSession`, `NSDraggingSource`, `NSDraggingDestination`, `UTType` |
| Window at a point | `NSWindow.windowNumber(at:belowWindowWithWindowNumber:)` |
| Content switching | Child view controllers |
| Icons and indicators | `NSImage(systemSymbolName:accessibilityDescription:)` with system colors |
| Layout | Auto Layout and stack views |

Avoid these Lemuria techniques:

- Cell-based tables, `NSCell` subclasses, and `willDisplayCell` drawing.
- Manual frame layout and autoresizing masks for new views.
- `lockFocus` image drawing and custom gradients.
- Hard-coded colors and fonts. Use semantic system colors and text
  styles so light mode, dark mode, accent colors, and increased contrast
  work.
- Private selectors, method swizzling, and nested event-tracking loops
  in `mouseDown(with:)`.
- `sleep` and `perform(_:with:afterDelay:)` to work around ordering.

### SwiftUI

- Use SwiftUI for the control panel and, where it fits, for sidebar row
  content and the tab strip. Host it with `NSHostingController` or
  `NSHostingView`.
- Keep windows, split views, the outline view, toolbars, and drag
  sessions in AppKit. On macOS 13, SwiftUI cannot express this
  window-level drag and placement behavior.
- Bind views to `ObservableObject` adapters on the main actor. Do not
  let SwiftUI views mutate the store directly. They send commands.
- Use standard controls and modifiers: `Button`, `Label`, `.badge(_:)`
  in lists, `.help(_:)` for tooltips, and `.contextMenu`.

### Persisting layout state

Layout state that should survive a window closing or a relaunch, such as
frames, sidebar widths, collapse state, and expanded rows, follows one
pattern. It is defined by `LayoutStatePersisting` in
`Sources/LayoutUI/LayoutPersistence.swift`, and every new view controller
with such state adopts it.

- Do not use AppKit's autosave for layout state:
  `setFrameAutosaveName(_:)`, `NSSplitView.autosaveName`, or
  `NSOutlineView.autosaveExpandedItems`. These save on a later run-loop
  pass, even after a window closes, and restore against whatever size the
  view has when the name is set. Stages 4 and 5 found deferred saves
  overwriting newer state and leaking into the standard defaults.
- Store the state through `LayoutDefaults`, under `layout.*` keys, so it
  goes to an injected store: the app's suite, or a test's in-memory or
  temporary one.
- Save synchronously as soon as the state changes, from a delegate method
  or notification that AppKit sends synchronously, such as
  `windowDidMove(_:)`, `splitViewDidResizeSubviews(_:)`, or
  `outlineViewItemDidExpand(_:)`.
- Restore in `restoreLayoutState()`, once the window has its final frame.
  Do not save until the restore is done, because earlier layout passes
  report default sizes.
- Call `finishLayoutState()` before the window closes or the controller is
  replaced. It saves one last time and then stops saving, because
  teardown resizes views, and a save during teardown records the
  teardown layout instead of the user's.
- Test each controller's state with a round trip, a teardown immediately
  after a change with no run-loop pass, and a check that no AppKit
  autosave keys reach the standard defaults.

The host's toolbar configuration still uses `NSToolbar` autosave, because
the host owns the toolbar and it saves only when the user customizes it.

### Custom components

The tab strip and the outline style's activity column are the only
expected custom components. For each one:

- Compose it from standard controls, symbols, and system materials.
- Support keyboard focus, full keyboard access, and VoiceOver labels,
  including for activity counts.
- Support light and dark mode and accent colors.
- Record in the findings why a native component was not enough.

### Accessibility

- Give every control and indicator an accessibility label. Report
  activity counts as values, not only colors.
- Make every drag action available from menus as well (G9).
- Test the source and tabbed styles with VoiceOver and full keyboard
  access in stage 6. Deferred by decision on 2026-11-30. See the stage 6
  notes.

## Stages

Each stage ends with:

- `swift build` and `swift test` passing without warnings in the Swift 6
  language mode. Check warnings with a clean build, because an
  incremental build reports them only for recompiled files.
- A review of the stage's changes, with the problems it finds fixed.
- Two local commits, in this order:
  1. The stage's code and tests, with any plan text the stage changes and
     the status table updated. Use the `feat`, `fix`, or `test` type.
  2. The stage's entry in [Stage notes](#stage-notes), using the `docs`
     type. The entry cites the first commit's hash.

  Keep both commits scoped to `Prototypes/LayoutSpike/` and this
  document.

### 0. Scaffold

Create the package, the three targets, the two test targets, and the
README. The executable shows the control panel and one empty container
window with the mock toolbar, a standard main menu with App, File, Edit,
View, and Window menus, and `NSApp.windowsMenu` set. Add
`MockContentViewController` with a test that its view instance is
created once.

Exit: the app launches with `swift run LayoutSpike`, and an empty test
in each target passes.

### 1. Hierarchy model

Implement `ViewPath`, `Node`, `WindowState`, the view registry, and the
hierarchy commands for a single window. Cover H1 through H8 with
table-driven tests, including:

- A child arriving before its parent, then the parent arriving.
- Three levels of placeholders that collapse after the leaf is removed.
- Sorting with equal weights, mixed case names, and a weight change.
- A duplicate real path.
- Case-insensitive lookup across windows and case-sensitive lookup within
  a window.

Exit: the hierarchy tests pass without any AppKit import in
`LayoutModel`.

### 2. Window assignment and persistence

Implement `WindowAssignment`, `LayoutDefaults`, multiple windows,
and the remembered-mapping update from A6. Cover A1 through A8 under all
three policies, including:

- A remembered mapping beating each policy.
- An ancestor open in one window and remembered in another.
- No open ancestor, with a tie for the most-populated window.
- Scattered window IDs and their initially collapsed view lists.
- Mapping updates for a moved subtree, with and without a match to the
  policy result.
- A test that assignment creates no windows.

Exit: the assignment tests pass against a temporary defaults suite.

### 3. Activity, focus, and close semantics

Implement V1 through V7, Y1 through Y3, Y5, W1, W5, and W6 in the
model. Represent sheets as confirmation-needed events and confirm
commands. Cover:

- Activity on the focused view while the app is active and inactive.
- Rolled-up counts and has-activity and no-activity event order.
- Selecting the next active view.
- Focus changes when the key window changes and the app's active state
  changes.
- Close confirmation with each combination of the live state and
  `lemuria.askViewClose`.
- Window close confirmation with live and non-live top-level views.
- Title text for top-level and nested selections, with and without a
  custom name.

Build the control panel's Views, Traffic, Preferences, Inspector, and
Event Log sections against the live store. Stage 4's manual checks
depend on them.

Exit: the model tests pass, and the control panel inspector shows
activity and focus from the live store.

### 4. Windows and the source style

Implement `WindowCoordinator`, `ContainerWindowController`, `ContentHost`,
and the source style from D1. Implement W2 through W4, toolbar actions,
and the sheets from V1 and W6. Add hosted tests that create real
windows and check:

- Content view identity across selection changes, using V5.
- Sidebar width and row expansion persistence.
- Collapsing and expanding the view list, including the window width
  change, through both the toolbar's toggle sidebar item and the menu.
- The title after each focus change.
- An empty window closing itself.
- Menu item validation for Previous View, Next View, and Close View with
  and without a selected view.

Manual check: add worlds and spawns from the control panel under each
policy and confirm where they open. Appearance checks are out of scope
for now.

Exit: hosted tests pass, and the manual check matches A1 through A4.

### 5. Outline and tabbed styles

Implement D2, D3, the display parts of Y4, and live style switching
from D4. Add hosted tests for:

- Tab order and placeholder exclusion.
- Selection after closing the first, middle, and last tab.
- Next and Previous View in each style, including skipped rows under a
  collapsed parent.
- Badge and light state for own and descendant activity, including
  their accessibility values.
- Switching styles with three windows open, keeping the tree, the
  selection, expansion state, and content view instances.

Exit: hosted tests pass in every style, and the findings say why the
tab strip and the activity column could not use native components.

### 6. Detach and reattach

Implement `DragController` and G1 through G9 in the UI. Stage 2 built
the model's `moveSubtree(_:to:)` command, including the A6 mapping
updates, and its model tests. Drag and menu paths both call that
command. The UI places a window created by a drop at the drop point
(G4). Add hosted tests that call the move command directly for:

- Moving a child to another window, which creates a placeholder parent
  there.
- Moving the parent after that, which replaces the placeholder (H3).
- Moving to a new window, and an emptied source window closing.
- Moving to the source window, which changes nothing.
- Moving with dragging disabled, which the UI refuses and the command
  still allows.

Manual checklist, recorded in the findings:

- Drag a row and a tab to another window, to the desktop, and back to
  the source window.
- Cancel a drag with Escape.
- Drag the only view out of a window.
- Use the Move to Window menu with only the keyboard.
- Move views and read activity counts with VoiceOver and full keyboard
  access in the source and tabbed styles.
- If Lemuria's cancel behavior can be observed in Atlantis, record it
  for G8.

Exit: the hosted tests pass, and the manual checklist is complete.

### 7. Relaunch and legacy defaults

Use Simulate Relaunch to check that views return to the same windows,
frames, sidebar widths, expansion states, and custom titles. Add an
import command that reads a plist of Lemuria keys exported from
Atlantis's defaults domain. Read it only, and never write to Atlantis's
domain. Map the legacy sidebar width, collapse, and expansion keys to the
prototype's `layout.*` keys. Keep the legacy frame keys, which a window
converts to its own frame when it opens, because the conversion needs the
window's chrome. Add tests that seed each kind of legacy key and confirm
the restored frame, width, and expansion.

Exit: a relaunch round trip test passes for each policy, and a manual
import of a real Atlantis export places views as Atlantis does.

### 8. Objective-C bridge

Prove two things the earlier stages could not, because they used only
Swift and plain mock content:

- A view's content keeps its `NSView` instances and their subclasses'
  state as it moves between windows.
- Lemuria's Objective-C API shape, as Atlantis uses it, works over the
  Swift implementation.

The spawn stand-in stays minimal. It does not need styled output, a real
split view, or scrollback beyond what proves the state survives.

1. **Inventory.** List the Lemuria classes, protocols, selectors, and
   notifications that Atlantis calls or implements, from Atlantis's
   sources and Lemuria's headers. Read both only. For each, record
   whether the bridge keeps it, changes it, or drops it, and why.
   Include `RDNestedViewManager`'s calls such as `viewByPath:`,
   `currentFocusedView`, and `selectView:`, and the
   `RDNestedViewDescriptor` protocol that `RDAtlantisSpawn` adopts.
2. **Objective-C target.** Add an Objective-C target that stands in for
   Atlantis. It declares, in Objective-C headers:
   - A descriptor protocol shaped like `RDNestedViewDescriptor`.
   - A manager protocol with the inventoried selectors that the bridge
     keeps.
   - A view-descriptor class, as `RDAtlantisSpawn` is, whose content is
     an `NSView` subclass with its own state: for example, an instance
     token, a counter of lines received, an `NSTextView` with text, a
     selection, and a scroll position, and an input field with unsent
     text. It records `viewWillMoveToWindow:` and
     `viewDidMoveToWindow` calls.
   - A client class that drives the manager only through those
     protocols, as Atlantis's call sites do.

   The Objective-C target does not import Swift. The client receives
   the manager as an object conforming to the manager protocol, as
   Atlantis would receive one from the Swift module's generated header.
   Record whether SwiftPM can instead give Objective-C the generated
   header, and how an Xcode app target would differ.
3. **Swift bridge.** Add a Swift target that depends on the model, the
   window layer, and the Objective-C target. Its `@objc` manager class
   conforms to the manager protocol, adapts descriptor objects to
   `ViewRecord` values and content, and forwards the store's changes to
   descriptors and observers through the selectors or notifications the
   inventory keeps. Keep `LayoutModel` free of `@objc`.
4. **Hosted tests.** Drive everything from the Objective-C client:
   - Add descriptors, find them with `viewByPath:` with H7's case rules,
     select and focus them, read `currentFocusedView`, close them, and
     receive the callbacks Atlantis relies on.
   - Move a view between windows through the move command and through
     the drag path's end, switch display styles, collapse and expand the
     view list. After each, the content view is the same instance, its
     subclass state is unchanged, its text, selection, and unsent input
     are kept, its scroll position is kept when its size is, and its
     input has keyboard focus. A relaunch is not repeated here: in the
     app, quitting ends the views' sessions, and stage 7 covers what
     carries over.
   - Record the order of window-move callbacks, and whether the view
     passes through no window during a move.

Exit: the hosted tests pass, the inventory is in the stage notes, and
the notes say which parts of the API shape carry over unchanged.

### 9. Native window tabbing experiment

This stage is optional and time-boxed. Behind a launch argument, try
the tabbed style with native window tabbing, where each view is its own
`NSWindow` and a model window maps to a tab group. Find out whether:

- Tab group changes from native drag, merge, and Move Tab to New Window
  can be observed reliably and mapped back to the model.
- `NSWindowTab.accessoryView` can show activity counts.
- Placeholders, the view hierarchy, and the remembered mappings still
  work.

Exit: a written result in the findings, with no requirement to keep the
code.

### 10. Findings

Compile a findings section from the [stage notes](#stage-notes) and add it
to this document. Open it with a direct answer to the question at the top
of this plan, with the evidence for it and what remains unproven. Then
cover:

- The behavior rules that were confirmed, changed, or found wrong, with
  test names.
- Every intended difference and whether it should ship.
- Each place a native component was not enough, what was built instead,
  and whether a later macOS version would remove the need.
- Open questions, including H7 case handling and the A8 tie-break.
- The Objective-C API shape from stage 8: what maps directly onto
  Lemuria's selectors, what changed, and what Atlantis's scripting,
  events, toolbars, and `RDAtlantisSpawn` would still need.
- A recommendation for increments 4 and 5 of the
  [Lemuria migration plan](../../Documentation/LemuriaMigrationPlan.md), including what code
  can move into Atlantis.

## Instructions for the coding agent

- Work on the `lemuria-spike` branch. Do not modify the Atlantis app
  target, its tests, or the Lemuria checkout.
- Write all code in Swift, in the Swift 6 language mode, except stage
  8's Objective-C stand-ins for Atlantis.
- Keep `LayoutModel` free of AppKit and SwiftUI imports.
- Follow the [implementation guidelines](#implementation-guidelines).
  Before building a custom control or using a lower-level API, check for
  a native component that does the job. If you build one anyway, record
  why in the findings.
- Write the model tests for each stage before the implementation, and
  cite rule IDs in test names or comments.
- Use a temporary `UserDefaults` suite in each test, and remove it when
  the test ends. Name the suite with an absolute path in the temporary
  directory, as `TemporaryDefaults` does. The preferences daemon writes
  an emptied domain to disk seconds later, even after the test process
  exits, so a suite in `~/Library/Preferences` always leaves a file
  behind.
- Persist layout state in new view controllers with the
  [`LayoutStatePersisting` pattern](#persisting-layout-state). Do not use
  AppKit's autosave for it.
- Give hosted tests in-memory or temporary `LayoutDefaults`, so layout
  state never reaches the standard defaults. Only the host's toolbar
  configuration still autosaves there, so remove it by window ID.
- Close a test's windows with a Swift Testing scoping trait, as
  `WindowCleanup` does, not in a deinit. Swift Testing can release suite
  instances late or off the main thread. Wait for deferred AppKit work
  with a deadline, not a fixed delay.
- Check a test run's summary line, not only its exit status. A run that
  stops partway can exit 0.
- Avoid nested event loops in tests, such as `performClick(_:)`. They can
  run other tests' main-actor work in the middle of the current test.
  Send the control's action instead.
- Do not reproduce Lemuria defects. Implement the intended differences
  as written. If another Lemuria behavior looks wrong, record it in the
  findings and ask before changing it.
- Before starting a stage, read the [stage notes](#stage-notes) from
  earlier stages, especially their open items.
- At the end of each stage, add an entry to the stage notes. Record
  anything a later session would otherwise have to rediscover:
  - Toolchain or environment problems and their workarounds.
  - AppKit or SwiftUI behavior that was surprising, undocumented, or
    verified by experiment, and how it was verified.
  - Problems found in review and how they were fixed.
  - Departures from this plan and their reasons. Also update the plan
    text that the departure affects.
  - Lemuria behaviors confirmed, contradicted, or still uncertain, by
    rule ID.
  - Open items for later stages.

  Keep entries factual and brief. Say whether each finding was verified,
  and how. Do not repeat what the code comments or the package README
  already explain. Link to them instead.
- Commit each stage in two steps. First commit the code, tests, plan
  text changes, and status table. Then write the stage notes entry,
  citing that commit's hash, and commit it separately. If a later fix
  changes the stage's code, commit the fix first, then update the entry
  with the fix's hash. Do not amend a code commit after its hash appears
  in the notes.
- Follow the repository's commit conventions in [AGENTS.md](../../AGENTS.md).
  Stop and report when a stage's exit criteria cannot be met.

## Stage notes

Each stage adds an entry here, in its own commit after the stage's code
commit. Each entry cites that code commit's hash, so a finding can be
traced to the code it describes. Later stages read these notes before
they start, and stage 10 compiles its findings from them.

### Stage 0: Scaffold (2026-11-29)

Commit `ff57679`.

**Toolchain**

- `swift test` under the Command Line Tools fails with
  `no such module 'Testing'`, even though they ship `Testing.framework`.
  With `DEVELOPER_DIR` set to Xcode 26.6 (Swift 6.3.3), Swift Testing
  works. Verified with a throwaway package before writing the prototype.
  See the [package README](README.md).
- Test targets can `@testable import` the `LayoutSpike` executable, and
  tests can create windows after touching `NSApplication.shared`, without
  running the app's event loop. Verified by the stage 0 tests.
- Swift Testing reported its target platform as macOS 14.0 for the test
  run, although the package targets macOS 13. Tests could therefore
  compile against macOS 14 APIs that the app cannot use. Observed in the
  test output; not investigated further.
- Strict concurrency: `UserDefaults` is not `Sendable`, so the shared
  defaults are main-actor isolated. Stored closures that touch main-actor
  state need `@MainActor` in their type.

**AppKit behavior**

- AppKit inserts Enter Full Screen into the View menu at run time. A
  manual `toggleFullScreen(_:)` item showed up twice. Verified with a
  probe app that printed its menus after launch. A test keeps the item
  out.
- The executable has no bundle identifier, so its standard defaults
  domain is `LayoutSpike`. Frames and toolbar configurations appear there.
  Verified with `defaults read LayoutSpike` after a launch.
- The `NSWindow Frame` string leaves out the title bar and toolbar. The
  window measured 800×666 on screen and was saved as 800×600, and a
  relaunch restored identical bounds. Verified with
  `CGWindowListCopyWindowInfo`.
  For stage 7: by source inspection, Lemuria saves the content view's
  size in `lemuria.windowSize.*` and the frame's origin in
  `lemuria.windowPos.*`. Convert between them when importing.
- Setting `contentViewController` resizes the window to the view
  controller's view, so the container window sets its frame afterward. The
  instance method `frameRect(forContentRect:)` includes the toolbar.
  Verified by printing the frame after each setup step.
- `NSToolbar` creates its items as soon as it is attached to a window,
  even one that has never been shown. Verified by the toolbar tests.
- To check a launch from outside the app, `CGWindowListCopyWindowInfo`
  returns window bounds without extra permissions. Window titles need the
  Screen Recording permission.

**Fixed in review**

- Removed the manual Enter Full Screen item.
- `SpikeDefaults.reset` accepted a `UserDefaults` argument but always
  cleared the `LayoutSpike` domain. The control panel now receives a
  reset action.
- `PlainTextViewController` returned a placeholder text view until its
  view loaded. The scroll view and text view are now created in `init`.
- The empty-state view's frame used the window's screen origin.
- Removed an unused window delegate from the container window.
- Restored the control panel's Minimize button, which had been removed
  without a reason.

**Departures from the plan**

- The toolbar provider protocol lives in `LayoutUI`, because it returns
  an `NSToolbar`. The architecture section is updated.
- Toggle View List is a custom responder-chain command, not
  `.toggleSidebar`, because the tabbed style has no sidebar. The
  guidelines table is updated.
- Command-W is Close View and Shift-Command-W is Close Window, as in
  Terminal and Safari.
- Container windows set `tabbingMode = .disallowed`, and the app turns
  off `NSWindow.allowsAutomaticWindowTabbing`. Stage 9 must turn both
  back on behind its launch argument.
- UI tests use Swift Testing too, because no test has needed XCTest yet.
- `MockContentViewController.viewLoadCount` exists only so tests can
  check V5.

**Lemuria behaviors**

- W2's default rect and W3's toolbar identifier, the window ID, are
  implemented and tested. No other rules are exercised yet.

**Open items**

- Closing the only container window leaves no way to reopen it, and the
  control panel keeps listing it. Window lifecycle arrives in stage 4.
- Command-W does nothing while the control panel is key, because nothing
  handles `closeView(_:)`. Revisit with the close semantics in stages 3
  and 4.
- Atlantis's Window menu has an Unseen Activity item, Select Next Active
  View (V7). Add it to the menus in stage 3.
- Reset Defaults clears the domain, but AppKit saves the frames of open
  windows again when they move.
- The local `LayoutSpike` domain still holds frames from the stage 0
  verification launches.

### Stage 1: Hierarchy model (2026-11-29)

Commit `0f3fce9`.

**Toolchain**

- No new problems. Stage 0's Xcode requirement still applies.

**Process**

- The implementation was written before its tests, contrary to the
  instructions. To compensate, three deliberate bugs were introduced one
  at a time: reversed weight order, no placeholder collapse, and no H3
  replacement. The tests caught each one, failing 15, 3, and 3 tests.
- The first attempt at the H3 bug used `case … where false`, which makes
  the `switch` non-exhaustive. The build failed, and the run reported
  zero failing tests. When checking that tests can fail, confirm that the
  tests ran.

**Platform behavior**

- `String.compare(_:)`, which matches `NSString compare:`, sorts
  uppercase before lowercase (`Apple`, `Banana`, `apple`, `banana`) and
  compares digits as characters, so `chat10` sorts before `chat2`.
  Verified by the sorting tests, including one that sorts with
  Foundation directly.
- Strict concurrency, verified by compiler diagnostics while building:
  - Static constants of a `@MainActor` class are main-actor isolated
    unless marked `nonisolated`.
  - Main-actor closures are `Sendable`, so they cannot capture a mutable
    local variable.
  - A closure literal that calls a main-actor closure can be passed to a
    nonisolated, synchronous, non-escaping parameter from main-actor
    code.

**Fixed in review**

- Observers were stored in a dictionary, so the delivery order with
  several observers was unspecified. They are now called in registration
  order, and a test covers it.
- A sorting test named for insertion-order ties actually checked paths
  that differ only by case. Siblings always have distinct names, so the
  insertion-order tie-break only matters for distinct strings that
  `compare(_:)` reports as equal.

**Departures from the plan**

- No separate name or content token. Names come from paths, as H1 below
  explains, and the UI layer keys content by view ID. The architecture
  section is updated.
- Placeholder weights come from a main-actor closure passed to the store,
  not a `WeightProvider` protocol. The architecture section is updated.
- The store, not `WindowState`, keeps the windows' creation order. The
  architecture section is updated.
- Refused commands are delivered to observers as well as returned, so
  the event log can show them.
- Placeholder IDs use the reserved prefix `LayoutModel.placeholder:`.
- The control panel's sections are labeled for stage 3, not stages 1 and
  2. No earlier stage builds them, and stage 3's text now says so.

**Lemuria behaviors**

Each item gives its status and how it was established. "Source" means
reading Lemuria or Atlantis code. "Tests" means the stage 1 tests, which
cite the rule IDs.

- **H1 confirmed, with an intended difference.** Atlantis names each view
  after the last path component. `RDAtlantisSpawn` takes the last
  component of its path, and the notepad's path ends in `Notepad`, its
  name. Lemuria's lookup within a window compares path components with
  view names, so deriving names from paths is equivalent for Atlantis.
  Source. The prototype also rejects empty paths and components, and the
  rule text now says so. Tests.
- **H2 confirmed, with a default to watch.** Without a delegate, Lemuria
  gives placeholders weight 1. Atlantis's delegate answers 0 for anything
  it has no weight for. The store defaults to 1, so the spike's host
  closure should answer as Atlantis does. Source and tests.
- **H3 confirmed.** Lemuria's `addSubviewsOf:toView:` merges matching
  children recursively, and the store does the same. Source and tests.
- **H4 intended difference implemented.** Only exact duplicates are
  rejected. Tests.
- **H5 confirmed, with different event granularity.** Lemuria removes a
  subtree's views from the collection one at a time, children first,
  updating the display after each. The store removes the subtree at once,
  then emits `viewClosed` for each real view, children first, and one
  `nodeRemoved` for the subtree's root. Lemuria's placeholder collapse
  sweeps the whole forest, not just the removed view's ancestors, and the
  store does the same. Source and tests.
- **H6 confirmed.** The order matches Lemuria's comparison, as described
  under Platform behavior. A natural sort such as
  `localizedStandardCompare(_:)` would be a deliberate change. Tests.
- **H7 confirmed.** Case variants are separate nodes within a window.
  Lemuria's `viewByPath:` scans its views in the order they were added,
  so the first one added wins the case-insensitive lookup, as in the
  store. The rule text now says so. Source and tests.
- **H8 confirmed.** IDs survive placeholder replacement and weight
  changes. Tests.
- Nothing is contradicted or uncertain.

**Later changes**

- `73cf176`: the store now reports a duplicate path before a duplicate
  ID, because hosts such as Atlantis derive IDs from paths. Adding the
  same view twice is now a duplicate path. See the stage 3 notes.

**Open items**

- `nodeInserted` names only the inserted subtree's root, and events
  carry no position. The UI is expected to read positions and children
  from `WindowState`, which is updated before observers run. Stage 4
  should confirm this is enough for `NSOutlineView` updates.
- `removeView` closes immediately. Close requests and confirmation
  arrive in stage 3.
- A window's state remains after its last view is removed. W5 arrives in
  stage 3.
- Lookups scan every window and the registry. This is fine for dozens of
  views and has not been measured.

### Stage 2: Window assignment and persistence (2026-11-29)

Commit `0c0fac9`.

**Toolchain**

- No new problems. Stage 0's Xcode requirement still applies.

**Process**

- The tests were written first this time. They failed to compile before
  the implementation existed, then all passed on the first run.
- Five deliberate bugs were introduced one at a time, and every run
  executed all 97 tests. Four were caught:
  - Checking a remembered ancestor before an open one failed the A4
    nearest-ancestor cases.
  - Breaking ties toward the latest window failed the A8 test and the
    placeholder-sibling test.
  - Counting the moved view's own subtree in A6 failed three tests.
  - Never collapsing a new scattered window failed the A3 test.
- The fifth bug, counting empty windows as open, is equivalent to the
  real code. The most-populated search only replaces its candidate with
  a window that has strictly more nodes, starting from zero, so an empty
  window never wins. The explicit filter stays, because it keeps empty
  windows out of the snapshot.
- One test expectation was wrong while written: placeholders default to
  weight 1 (H2), so `*Avalon` sorts above `Brigadoon`. The code was
  right.

**Platform behavior**

- `UserDefaults.removePersistentDomain(forName:)` clears a suite's values
  but leaves an empty plist in `~/Library/Preferences`. The first runs
  left 178 empty suite files. `TemporaryDefaults` now deletes the file
  too, and a full run leaves no files or domains behind. Verified with
  `plutil` and `defaults domains`. The 178 empty files were deleted
  after checking that each was empty. The plan's instruction for test
  defaults now says to delete the file.
- Stage 0's UI tests leave no autosave keys in the test process's
  `swiftpm-testing-helper` domain. Verified with `defaults read`.
- A `@MainActor` protocol can be satisfied by `UserDefaults`, whose
  methods are nonisolated, with no warnings. Verified by the compiler.

**Fixed in review**

- Temporary suites left empty plists, as above.
- `moveSubtree(_:to:)` did not document that moving to a window ID that
  is not open creates that window.

**Departures from the plan**

- The model's move command, `moveSubtree(_:to:)`, is built here rather
  than in stage 6, because stage 2's A6 tests need moved subtrees. Stage
  6 keeps the drag and menu UI and the drop point frame. The stage 6 and
  architecture text are updated.
- `LayoutDefaults` reads through a small `KeyValueStoring` protocol.
  `UserDefaults` conforms, and an in-memory store is the default, so
  stores in tests that do not need persistence need no suite.
- Assignment ignores windows with no nodes, as if W5 had closed them.
  This settles stage 1's open item for assignment. W5 itself is still
  stage 3.
- `addView(_:to:)` bypasses assignment and emits no `viewPlaced` event.
  `addView(_:)` assigns.
- New events: `viewPlaced` with the assignment reason,
  `subtreeMoved`, and `rememberedWindowChanged`.
- A3 and A6 intended differences, described in their updated rule
  text.

**Lemuria behaviors**

"Source" means reading Lemuria's `RDNestedViewManager.m`. "Tests" means
the stage 2 tests, which cite the rule IDs.

- **A1 confirmed.** `addView:` reads `lemuria.viewWindow.<viewPath>`
  before any policy, for real views only, with the path's exact case.
  Source and tests.
- **A2 confirmed.** Source and tests.
- **A3 confirmed, with an intended difference.** Lemuria's
  `windowForView:` collapses the scattered window's view list on every
  call, including for existing windows. The prototype collapses it only
  on creation. Source and tests. Lemuria also over-releases the
  scattered window name there (`[windowName autorelease]` on an
  autoreleased string). This is a memory bug and not replicated. Source.
- **A4 confirmed.** The open-ancestor check uses `viewByPath:`, which
  ignores case and skips placeholders. The remembered-ancestor key keeps
  the view's own case. Source and tests. As a result, a placeholder
  ancestor does not attract its siblings: with `Avalon:chat` open under a
  placeholder `Avalon`, a new `Avalon:ooc` goes to the most-populated
  window. Tests. When an ancestor is open but its view is in no window,
  Lemuria skips that ancestor's mapping and continues up. Every open
  view has a window in the store, so this cannot occur. Source.
- **A5 confirmed.** Tests.
- **A6 confirmed, with differences.** No window is created, as intended.
  Tests. Lemuria computes the policy during the drop, after drag start
  removed the moved views from the source window and before they are
  inserted into the target. A moved child then finds its parent open but
  in no window, so Lemuria likely stores an explicit mapping for each
  moved descendant. The prototype computes after the move, so a child
  follows its parent and its mapping is cleared. Both reopen the child in
  the same window. They differ if the parent later moves elsewhere.
  Source only, so uncertain. The prototype also leaves the moved view's
  own subtree out of the counts. Placeholders that the move created in
  the target still count, which only matters when no ancestor resolves.
- **A7 confirmed.** A new store with the same defaults reopens a moved
  view in its `lemuria_window:` window. Tests.
- **A8 intended difference implemented.** Tests.

**Later changes**

- `73cf176`: the Platform behavior item above is wrong. Deleting the
  plist does not stop it from coming back. The check ran two seconds
  after the run, before the preferences daemon's deferred write landed.
  Test suites now live in the temporary directory. See the stage 3
  notes.

**Open items**

- Stage 4 and 6 UI: a moved placeholder that merges into the target's
  matching node disappears without its own insert event. The source's
  `nodeRemoved` event covers it.
- Stage 6: check A6's timing difference in Atlantis. Drag a world with
  children into a new window, then read its `lemuria.viewWindow.*` keys.
- Stage 3: the control panel's placeholder weight closure should answer
  0 for unknown paths, as Atlantis does.
- Stage 7: preferences and remembered mappings already use Lemuria's
  keys, so only frames, sidebar widths, and expansion state need
  importing.

### Stage 3: Activity, focus, and close semantics (2026-11-29)

Commit `73cf176`.

**Toolchain**

- No new problems. Stage 0's Xcode requirement still applies.

**Process**

- The model tests were written first and failed to compile before the
  implementation existed. The app-side tests were written with their
  code.
- Eleven earlier tests compared exact event lists and failed once the
  store added derived events and W5. Each failure was read before its
  test changed. Ten were the new events or a window closing when it
  emptied. The eleventh, a scattered move, now asserts directly that A6
  creates no window. Test helpers `structural` and `derived` split the
  events.
- Five deliberate bugs were each caught, with all 159 tests running each
  time: focus ignoring app activation, focused output counting, no W5,
  tabs preferring the next tab, and close requests ignoring
  `lemuria.askViewClose`.

**Platform behavior**

- The preferences daemon writes an emptied suite to disk a few seconds
  after `removePersistentDomain(forName:)`, even after the test process
  exits. Leaked files appeared in one burst 2 to 4 seconds after each
  run ended, in multiples of 29. `synchronize()` did not prevent it.
  Verified by comparing file modification times with run end times
  across runs.
- `UserDefaults(suiteName:)` accepts an absolute path. Values read back,
  a second instance with the same name sees them, removal works, and
  the file is written to that path rather than `~/Library/Preferences`.
  Verified with a probe program, then with three full runs that left
  nothing in `~/Library/Preferences`.
- Swift Testing interleaves main-actor tests on the main thread. A test
  that waited a fixed 400 ms for a main-actor task to send traffic saw
  none in 2 of 4 runs, because other tests kept the main actor busy.
  Waiting for the first line with a deadline passed five runs in a row.
- A window's autosaved frame overrides `setContentSize(_:)` in its
  initializer. The control panel opened at its stage 0 size, widened to
  its new minimum. Observed at launch.
- `NSApp.sendAction(_:to:from:)` reaches an action method on a window
  controller. Verified by the Command-W test.

**Fixed in review**

- Removing a window's last view reported a selection change to `nil`
  just before the window closed. The fallback now skips windows that
  emptied.
- The store reported an ID clash when a path was reopened, because the
  panel, like Atlantis, derives IDs from paths. It now reports the
  duplicate path first.
- The flaky traffic test and the leaked suite files, as above.

**Departures from the plan**

- The store settles derived state after every command: W5, selection,
  titles, and focus. Focus is computed from the key window, its
  selection, and app activation, rather than set by display events.
- The store reads the display style to choose a fallback selection,
  because D1 and D3 differ.
- `selectView(_:)` asks for its window to become key (V2). Next and
  Previous View do not, because they act within a window.
- Confirmation wording lives in `LayoutUI` as `ConfirmationText`, so the
  control panel now and the window sheets in stage 4 share it. The host
  supplies a real view's explanation, as Lemuria's `closeInfoString`
  did. The spike uses Atlantis's wording for world views.
- The control panel confirms with SwiftUI alerts until stage 4 adds
  window sheets.
- The panel's view IDs are `spike:<path>`.
- Simulate Relaunch stays in stage 7, where the plan uses it.
- The rule text for W1, W5, V3, V4, V6, Y1, and D1 is updated for the
  intended differences, as is the test defaults instruction.

**Lemuria behaviors**

"Source" means reading `RDNestedViewManager.m` and the display classes.
"Tests" means the stage 3 tests, which cite the rule IDs.

- **V1 confirmed.** `viewRequestedClose:` skips the sheet when
  `lemuria.askViewClose` is set or the view is not live. A spawn is
  live if it or a descendant is connected. A placeholder is live through
  its children. Source and tests.
- **V2 confirmed.** `selectView:` selects in the display and calls
  `makeKeyAndOrderFront:`. Source and tests.
- **V3 confirmed, with an intended difference.** On a key window change,
  `windowBecameKey:` sets the current view before calling
  `viewReceivedFocus:`, so the unfocus reaches the new view. Source.
- **V4 confirmed, with an intended difference.** Display selection
  callbacks focus the view even in a window that is not key. Source.
- **V6 confirmed, with an intended difference.** The source style's
  `nextView` can wrap to a placeholder row. Source.
- **V7 confirmed.** `selectNextActiveView` takes the first entry of the
  active view array, which grows as activity begins. Source and tests.
- **W1 confirmed, with an intended difference.** Source and tests.
- **W5 confirmed.** Its exceptions cannot arise in the prototype. Source.
- **W6 confirmed.** `windowShouldClose:` asks when any top-level view is
  live, and closing the window closes every view in it. Source and
  tests.
- **Y1 confirmed.** Output on the focused view while the app is active
  takes the clearing branch of `view:hasActivity:`. Source and tests.
- **Y2 confirmed.** Lemuria updates the display before posting the
  has-activity notification, matching the event order. Source and
  tests.
- **Y3 confirmed.** Counts recurse through each node's subviews,
  including placeholders. Source and tests.
- **Y5 confirmed.** `removeView:` clears activity before closing. Source
  and tests.
- **D1 and D3 selection fallback confirmed.** The tab bar selects the
  previous tab, or the second when the first closes. The source style's
  fallback is the first real view. Source and tests.
- **Uncertain:** when a tab's subtree closes, Lemuria removes its tabs
  one at a time, children first, and each removal can move the
  selection. Its final selection may differ from the store's nearest
  tab outside the subtree. Source only.

**Open items**

- Stage 4: replace the app's fixed `lemuria_main` container window with
  windows that follow the store. Route the close button through
  `requestCloseWindow(_:)` with a sheet using `ConfirmationText`. Act on
  `keyWindowRequested`, set titles from `titleChanged`, and validate the
  toolbar when focus changes (V3).
- Stage 5: pass the outline's visible rows to Next and Previous View
  (V6).
- Stage 6: still check A6's timing in Atlantis.
- Stage 7: build Simulate Relaunch.
- The event log publishes on every store event, so random traffic
  refreshes the panel at the traffic rate. Fine for the spike. Not
  measured.
- `defaults delete LayoutSpike` resets the control panel's saved size.

### Stage 4: Windows and the source style (2026-11-29)

Commit `eb8e329`.

**Toolchain**

- `NSViewController.loadViewIfNeeded()` requires macOS 14. Accessing
  `view` loads it on macOS 13. Found by reading availability before the
  first build.
- `isolated deinit` compiles at this deployment target with Swift 6.3 and
  runs on the class's actor, but it is scheduled rather than run at
  release. It is not suitable for test cleanup. Swift Testing's
  `TestScoping` traits are. Verified by the crash and repeated runs
  described below.

**Process**

- The model test for the new view-list command was written first. The
  window layer's hosted tests were written with their code, because
  three AppKit behaviors had to be probed before the design settled.
- Six deliberate bugs were each caught by the test aimed at them: no
  window resize, no split view autosave, no expansion reapply, the close
  button closing without asking, Close View always enabled, and no
  ancestor expansion.
- Repeating the suite found three flaky tests and two leaks that a single
  run did not show. After the fixes, 17 consecutive full runs passed with
  no leaked state.

**Platform behavior**

- `NSOutlineView.autosaveExpandedItems` restores expansion when the data
  first loads, but not for rows added later. Turning the property off and
  on again reapplies the saved state to rows now present, and keeps saved
  paths that are absent. Verified with a probe and the expansion test.
- `NSSplitView` autosave:
  - It saves on a later run-loop pass, including after its window closes.
    Verified by keys reappearing after test cleanup.
  - It restores as soon as `autosaveName` is set, against the split
    view's size at that moment. Later layout, such as minimum thickness or
    reframing the window, can undo the restore. Verified with a probe
    matrix. The display now starts autosaving after its window is framed,
    and the D1 rule text says so.
  - `autosaveName` defaults to an empty string, not `nil`. Found when a
    `== nil` guard never fired in a probe.
- A sidebar item's arranged subview is wider than its view controller's
  view, 260 against 252 in a probe, and collapsing it moves the divider's
  width by a point. Resizing the window by the content's measured change
  keeps the content's width exact. Verified by the toggle test.
- AppKit adds no sidebar item to the View menu for a sidebar split view
  controller, so the custom Toggle View List does not appear twice.
  Verified with a probe that printed its menus.
- `.sidebarTrackingSeparator` in the toolbar logs nothing. Verified at
  launch.
- With `.fullSizeContentView`, the 800 by 600 default rect includes the
  title bar and toolbar. Observed at launch. The W2 rule text now says
  so.
- Swift Testing can release a suite instance off the main thread. A
  fixture whose deinit used `MainActor.assumeIsolated` trapped with
  `SIGILL`. Found in the crash report.

**Fixed in review**

- The fixture crash, as above. Cleanup now runs in a `WindowCleanup`
  scoping trait.
- The first version of that trait also scheduled a cleanup task, which
  could close the next test's windows. It now cleans up before returning
  on every path.
- Split view saves landed after cleanup and leaked keys. Cleanup clears
  autosave names before closing windows, then lets pending saves land
  before removing keys.
- A placement test passed only when an earlier run had leaked expansion
  state. It now expands the row it checks.
- The collapse resize measured the sidebar's view instead of its
  container, and was 7 points off.
- The sidebar width test waited a fixed time for the deferred save. It
  now waits with a deadline.
- The coordinator deferred a store update with `DispatchQueue` and
  `MainActor.assumeIsolated`. It uses a main-actor `Task`.
- The agent instructions now describe the cleanup approach.

**Departures from the plan**

- The source style reloads its whole outline after structural events,
  rather than inserting and removing rows. Stable item objects keep
  expansion. This answers stage 1's open item: events say when to
  reload, and positions come from `WindowState`. It also settles stage
  2's open item about a merged placeholder whose ID disappears.
- The store gained `setViewListCollapsed(_:in:)`. When a window's
  autosave restores a collapsed sidebar, the coordinator reports it to
  the store after the current batch of events.
- The sidebar's minimum width is 120 points, above Lemuria's 25-point
  floor for expanding.
- Collapsing the view list emulates Lemuria's window resize, as D1 asks.
- Key forwarding treats symbols such as `+` and `$` as text, because C's
  `ispunct` includes them. Return is forwarded, because `isspace`
  includes it.
- Container windows confirm closes with sheets. The control panel still
  uses alerts for its own requests.
- Open Sample Views, and the `-openSampleViews YES` launch argument, open
  two worlds with spawns for manual checks.
- The source style's activity badges wait for stage 5, which builds the
  display parts of Y4.

**Lemuria behaviors**

"Tests" means the stage 4 hosted tests, which cite rule IDs. "Probe"
means a throwaway program.

- **A1 through A4 confirmed in real windows.** Views open in container
  windows as each policy says. Tests.
- **W2 confirmed, with a difference.** The frame autosaves by window ID,
  and the default rect includes the title bar. Tests and launch.
- **W3 confirmed.** Tests from stage 0.
- **W4 implemented, not verified.** A new window becomes key only when no
  window is key, but no test window is ever key, so the tests cannot
  distinguish the cases.
- **W5 confirmed in the UI.** Tests.
- **W6 confirmed in the UI.** The close button asks with a sheet for a
  live top-level view and closes at once otherwise. Tests.
- **V1 confirmed in the UI.** Close View asks with a sheet, and Cancel
  keeps the view. Tests.
- **V2 confirmed.** Tests, with a spy for window activation.
- **V3 confirmed for content focus.** Toolbar validation on focus is
  implemented but not tested.
- **V5 confirmed.** The same content view is shown after reselection and
  after a move to another window. Tests.
- **V6 confirmed.** Next and Previous View skip the children of collapsed
  rows. Tests.
- **D1 confirmed:** sidebar width and collapse persistence, expansion
  persistence including rows that arrive later, ancestor expansion on
  selection, unselectable placeholders, and the collapse resize. Tests.
  The key classification is tested, but forwarding a key into the
  content is not tested end to end. Row sizes need the visual check.

**Later changes**

- `497de19`: the prototype no longer uses AppKit's autosave for layout
  state. The split view and outline autosave behavior described above is
  still accurate, but the prototype now saves that state itself,
  synchronously. See Synchronous layout persistence below.

**Open items**

- Deferred by decision on 2026-11-29: checking the source style in light
  mode, dark mode, and increased contrast. The prototype is a proof of
  concept, and appearance testing is out of scope for now. To check later,
  run `swift run LayoutSpike -openSampleViews YES` and switch appearance
  and contrast in System Settings.
- Stage 10: decide whether the native collapse, which keeps the window's
  size, is acceptable instead of Lemuria's resize. The emulation works,
  but the native behavior is simpler and standard on macOS.
- Stage 5: activity badges in the source style, the outline style's
  lights, and the tab strip. `DisplayController` is ready for them.
- Not covered by tests: W4, the rename sheet, end-to-end key forwarding,
  and toolbar validation on focus.
- Every new window opens at Lemuria's default frame, so new windows stack
  exactly. Lemuria does the same. Cascading would be a deliberate change.
- Resolved here: stage 0's window that could not be reopened, stage 1's
  question about insert events, stage 2's vanishing merged placeholder,
  and stage 3's window wiring items.

### Stage 5: Outline and tabbed styles (2026-11-29)

Commit `36abd75`.

**Toolchain**

- Swift Testing cannot expand `#require` inside another `#require`. The
  build fails with "recursive expansion of macro". Unwrap in two steps.
- SwiftUI's `.selection` shape style needs macOS 14. A semantic AppKit
  color through `Color(nsColor:)` works on macOS 13.

**Process**

- The model test for the style command was written in the same edit as
  the implementation and never failed first. The hosted tests were
  written after their code.
- Six deliberate bugs were each caught by the test aimed at them:
  ignoring expansion in the source badge, yellow for expanded rows, tabs
  for placeholders, losing the frame on a style switch, dropping the
  collapse state, and no activity refresh.
- Repeated full runs found a truncated run and a leak, neither of which
  a single suite showed.

**Platform behavior**

- A `swift test` run can stop partway and still exit 0. Full runs ended
  after 63 to 151 of 235 results, with no summary line. Skipping suites,
  then single tests, isolated a test that called `performClick(_:)` on
  the outline's light. Sending the button's action instead gave four
  complete runs out of four. The likely cause is the nested event loop
  that `performClick(_:)` runs, which can run other tests' main-actor
  work. Not proven. The agent instructions now say to check the summary
  line and to avoid nested event loops.
- Full runs leaked 474 autosave keys over 10 runs: split view frames,
  outline expansion, and window frames. No suite leaked on its own. The
  replaced displays and the windows tests closed themselves still had
  deferred saves, which landed after cleanup in a busy full run. Cleanup
  now turns off every autosave the fixture created, and 9 complete runs
  after the fix left no keys.
- `NSOutlineView.reloadData(forRowIndexes:columnIndexes:)` refreshes
  badges and lights without changing selection or expansion. Verified by
  the badge and light tests.
- Setting a window's `contentViewController` resizes the window to the
  view, so a style switch restores the frame. Verified by the switch
  test.
- Values passed as launch arguments, such as
  `-lemuria.display.style tabbed`, reach the app's defaults suite.
  Verified at launch.

**Native components**

The exit criterion asks why two parts are custom.

- **Tab strip.** `NSTabView` and `NSTabViewController` offer tabs, but no
  per-tab close button, count, or drag-out. Native window tabbing has
  close buttons and drag-out, but each tab is a window, which stage 9
  evaluates. The strip is SwiftUI built from `Button`, `Text`, `Image`,
  and the `.bar` material. Each tab is a button with its name as the
  label, its count as the value, and the selected trait. Its close button
  is labeled "Close" and the view's name.
- **Activity column.** `NSOutlineView` has no status light that turns
  into a close button on hover. The light is a borderless `NSButton` with
  SF Symbols, system colors, and a tracking area, inside a standard
  `NSTableCellView`. AppKit also has no badge view for view-based source
  lists, so the count is a small view that draws a capsule with semantic
  colors. SwiftUI's `.badge(_:)` works only in a SwiftUI `List`, so a
  SwiftUI sidebar would remove the need for the badge.

**Fixed in review**

- The old display's autosave could still save after a style switch and
  overwrite the new display's restored layout. The old display now stops
  autosaving first. This is a fix to the app, not only the tests.
- The control panel's Preferences footer still promised the styles for
  stage 5.
- The status table first claimed 15 consecutive runs. It counted
  deliberate-bug runs and runs from before the leak fix, and now says 9.

**Departures from the plan**

- The source and outline styles share one `SidebarDisplayController`
  and its autosave names. The D4 rule text is updated.
- The outline's light sits at the start of the row, where Lemuria's
  activity column was. With no activity it shows nothing, but hovering
  still shows the close button, as in Lemuria.
- The tab strip scrolls horizontally when tabs overflow. Lemuria had no
  overflow menu either.
- Changing the small icons or traffic icon preference applies at the next
  reload, not at once. Lemuria rebuilt its displays when small icons
  changed. See open items.

**Lemuria behaviors**

"Source" means reading `RDNestedSourceView.m`, `RDNestedOutlineView.m`,
and `RDNestedTabBarView.m`. "Tests" means the stage 5 tests, which cite
the rule IDs.

- **D2 confirmed.** Small rows, the lights, the hover close button, and
  icons only with `lemuria.display.trafficIcon`. Source and tests.
- **D3 confirmed.** Tabs in tree order without placeholders, a close
  button that requests a close, counts, the selection after closing the
  first, middle, and last tab, and collapse hiding the bar without
  resizing the window. Source and tests. Dragging tabs out waits for
  stage 6.
- **D4 confirmed.** Tests, with three windows switched through all three
  styles.
- **Y4 confirmed.** The source cell shows the own count when expanded and
  the total when collapsed. The outline shows red for own activity and
  yellow for a collapsed row with active descendants, with red taking
  precedence. Tabs show the own count. Source and tests.
- **V6 confirmed in every style.** Tests.

**Later changes**

- `497de19`: layout state is saved synchronously instead of through
  AppKit's autosave, which removes the leak described above at its
  source. A divider moved just before a style switch now carries over,
  which resolves the last open item below.

**Open items**

- Make the small icons and traffic icon preferences apply at once, as
  Lemuria does for small icons. The control panel writes them, but only
  the store reaches the coordinator, so this needs a store command or a
  display-options event.
- Stage 6: drag rows and tabs out of windows. `DisplayContext` can carry
  the drag actions.
- Not tested: keyboard focus and full keyboard access in the tab strip.
  Stage 6's VoiceOver and keyboard checklist covers them.
- Stopping the old display's autosave on a style switch drops a divider
  move made within the save delay just before the switch.

### Synchronous layout persistence (2026-11-29)

Commit `497de19`. Done between stages 5 and 6, at the user's request,
after AppKit's deferred autosave caused problems in stages 4 and 5.

**What changed**

- The prototype no longer uses AppKit's autosave for layout state.
  `LayoutStatePersisting` defines the replacement: restore once the
  window has its final frame, save synchronously through `LayoutDefaults`
  as the state changes, and finish before the window closes or the
  controller is replaced. Finishing saves once more and then stops
  saving. The plan's Persisting layout state section makes this the
  pattern for new view controllers.
- Container windows and the control panel save their frame descriptors.
  The sidebar saves its width as the divider moves. The outline saves
  expanded paths as rows expand and collapse. The store saves each
  window's view-list collapse state, which also retired a deferred
  `Task` in the coordinator.

**Verification**

- 10 consecutive complete runs of 212 tests, checked by summary line,
  left no AppKit frame, split view, or outline keys, and no window ID
  keys, in the test process's standard defaults.
- A test runs a full window lifecycle, waits half a second for deferred
  work, and finds no AppKit autosave keys. Others check that a teardown
  right after a change saves it with no run-loop pass, and that a
  divider moved just before a style switch carries over.
- Four deliberate bugs were each caught: finishing without stopping,
  not saving a divider move, shrinking a window reopened collapsed, and
  turning AppKit's frame autosave back on.
- The app, launched with sample views, wrote only the toolbar's
  configuration and `layout.*` keys, and nothing to the console.

**Findings**

- Teardown itself saved the wrong state. When a style switch swapped the
  old display out of its window, its split view re-laid out and reported
  a resize, and the save-on-change handler wrote the teardown width over
  the user's. Traced with temporary logging. `finishLayoutState()`, which
  stops saving after the final save, fixed it. A first guess, running the
  window's layout pass before restoring, was not needed, and was removed
  after three complete runs passed without it.
- In a Swift Testing `#expect`, comparing an optional `Double` with a
  `CGFloat` failed even though both printed as 275. Convert explicitly.
- A window reopened at a saved frame keeps its size when its view list
  restores collapsed. A new window at the default frame still shrinks
  around the sidebar, as Lemuria's do (A3).
- Ending the app with a signal skips teardown, but the change-time saves
  have already recorded everything. Verified at launch.

**Departures from the plan**

- AppKit's frame, split view, and outline autosave are replaced, as
  above. The W2, D1, and D4 rule text, the implementation guidelines,
  the architecture, the agent instructions, and the stage 4 and stage 7
  text are updated. Stage 7 now maps Lemuria's legacy keys to the
  `layout.*` keys.

**Open items**

- The user's existing `LayoutSpike` domain holds frames and sidebar
  sizes under AppKit's keys, which are no longer read. Those sizes reset
  to the defaults once. No migration is planned for this proof of
  concept.
- The host's toolbar still autosaves its configuration in the standard
  defaults, because the host owns the toolbar.

### Stage 6: Detach and reattach (2026-11-30)

Commit `0785862`.

**Toolchain**

- `NSDraggingInfo`'s members are main-actor isolated, but the protocol
  is not, so a test fake needs a `@preconcurrency` conformance. Found
  by compiler diagnostics.
- `UTType(exportedAs:)` works without a bundle or Info.plist for a type
  used only within the app. The app launched with sample views and
  logged nothing. Verified at launch.

**Process**

- The model tests for G3's key window request were written first and
  failed before the change. The hosted tests were written after their
  code.
- Six deliberate bugs were each caught, with all 235 tests running
  each time: ignoring a cancel, ignoring the dragging preference,
  ignoring the drop point, no key window request, not recording a
  window's drop, and the context menu acting on the wrong row.
- In 10 consecutive complete runs of the finished code, 8 passed. The
  other 2 failed only "Traffic sends lines to open views until
  stopped", which saw no line in its 10-second wait. The code from
  before this stage failed the same test in 1 of 10 runs, so the flake
  predates this stage. See open items.

**Platform behavior**

- `NSWindow` does not declare `NSDraggingDestination` in its headers.
  `ContainerWindow`, a small subclass, adopts it and forwards to its
  controller. Real drags onto container windows were confirmed
  manually.
- AppKit reports a drag canceled with Escape and a drop outside every
  destination with the same empty operation. When the session ends,
  `NSApp.currentEvent` is the Escape key-down for a cancel, so
  `DragController` treats that as a cancel (G8). Confirmed manually:
  Escape changed nothing, and drops on the desktop opened windows.
- An outline row that cannot be selected can still start a drag, so
  placeholder rows drag (G1). Confirmed manually.
- `NSMenu` holds its delegate weakly. A submenu filler created inline is
  released at once and the menu stays empty. Found when two menu tests
  failed. The View menu's filler lives in the app delegate, and the
  sidebar's in the sidebar controller.
- A drop or drag end can empty and close the window whose row or tab
  started the drag. The move therefore runs in a main-actor `Task`
  after AppKit has finished the session, rather than inside AppKit's
  callback. Reasoned from AppKit's unretained `self` in callbacks, not
  observed as a crash.

**Fixed in review**

- A doc comment on `moveSubtree(_:to:)` ran past the line length.
- Two validation cases with the same rule were merged.

**Departures from the plan**

- The model's move command now requests the target window as key
  (G3), so menu moves activate the target too. The G3 rule text says
  so.
- A dropped window's top-left corner is at the pointer. Lemuria puts the
  content's bottom-left corner at the drag image's end point. Move to
  New Window offsets the new window 24 points from its source. The G4
  rule text says so.
- A new window takes the source window's frame size, which gives the
  same content size because container windows share their chrome.
- Clicks and drags on a tab's label go to an AppKit view over it, which
  starts the `NSDraggingSession`, because SwiftUI's `onDrag` does not
  report where or how a drag ended. Keyboard and VoiceOver presses still
  reach the tab's SwiftUI button. The view accepts first mouse, so a tab
  in a background window selects on the first click.
- Moves wait for the drag session to end, as above. The architecture
  text describes it.
- Tabs have no context menu. The View menu's move commands act on the
  selected tab.

**Lemuria behaviors**

"Source" means reading `RDNestedViewManager.m` and
`RDNestedSourceView.m`. "Tests" means the stage 6 tests, which cite the
rule IDs. "Manual" means the checklist run on 2026-11-30.

- **G1 confirmed.** Rows, placeholder rows, and tabs drag their
  subtrees. Tests and manual.
- **G2 confirmed.** Rows, tabs, and windows refuse drags when dragging is
  off, and the move command still works. Tests.
- **G3 confirmed.** Lemuria's end-of-drag handler adds the view to the
  window under the end point, selects it, and makes the window key.
  Source, tests, and manual.
- **G4 confirmed, with a difference.** Placement differs as described
  above. Source, tests, and manual.
- **G5 confirmed.** A drop on the source window changes nothing. Lemuria
  removes the view at drag start and sleeps one second before adding it
  back. Source, tests, and manual.
- **G6 confirmed.** Tests and manual.
- **G7 intended difference implemented.** Nothing moves until the
  session ends. Tests.
- **G8 characterized from source.** Lemuria's handler ignores the drag
  operation, so Escape still moves the view to the window under the
  pointer, or to a new window there. Not observed in Atlantis. The
  prototype's cancel changes nothing. Tests and manual.
- **G9 implemented.** The View menu and the sidebar's context menu have
  Move to New Window and Move to Window. Tests, and manual with the
  keyboard.
- **V3, D1 finding.** Arrow keys in the sidebar select the next row, and
  selecting focuses the view, which moves keyboard focus into its input.
  One arrow press therefore leaves the sidebar, so neither the keyboard
  nor VoiceOver can walk the rows with plain arrows. Lemuria behaves the
  same: its `outlineViewSelectionDidChange:` selects the view, and
  Atlantis's spawn makes its input the first responder when focused.
  Source and manual. Recorded for stage 10, not changed, by decision on
  2026-11-30. VoiceOver can still read the rows with VO-Shift-Down and
  VO-Up and VO-Down.

**Open items**

- Deferred by decision on 2026-11-30: the VoiceOver and full keyboard
  access checks in the source and tabbed styles, including reading
  activity counts. The tests confirm the accessibility values are set,
  but not that VoiceOver speaks a sidebar row's value.
- Stage 10: the sidebar arrow-key finding above.
- Still open from stage 2: check A6's timing in Atlantis. Drag a world
  with a spawn into a new window, then run
  `defaults read net.riverdark.Atlantis | grep lemuria.viewWindow`.
- The traffic test flake, which predates this stage. When it fails, the
  traffic task sends nothing for 10 seconds while other tests keep
  running. Not investigated.
- With the control panel key, the View menu's Move to Window submenu
  shows "No Other Windows", because no container window handles the
  command.

### Stage 7: Relaunch and legacy defaults (2026-11-30)

Commit `25b820f`.

**Toolchain**

- With the package open in Xcode, `rm -rf .build` fails because Xcode's
  indexer keeps writing to `.build/index-build`. A build with
  `--scratch-path` in a fresh directory is clean. The resume
  instructions say so.
- Xcode's MCP tools can list and run the package's tests when
  `Package.swift` is open in Xcode. This stage still used `swift test`
  for the counted runs.

**Process**

- The import's model tests were written before the importer. The A3
  model test was written first and failed before its fix. The hosted
  tests were written after their code.
- 11 deliberate bugs were each caught, with every test running each
  time: ignoring the split view state, not raising a narrow width,
  matching the shortest window ID, using Lemuria's content size as the
  frame, Lemuria's frame winning over the window's own, not saving the
  converted frame, the scattered collapse ignoring saved state,
  relaunching in reverse order, dropping content during a relaunch,
  stopping traffic without cancelling it, and not counting a traffic
  line. Three were missed at first and caught after tests were added:
  the shortest window ID, the content size as the frame, and the unsaved
  frame.
- 10 consecutive complete runs of 267 tests passed, after the traffic
  test change below.

**Platform behavior**

- With `.fullSizeContentView`, `NSWindow.frameRect(forContentRect:)`
  returns the rect unchanged, with or without a toolbar, while
  `contentLayoutRect` excludes the title bar and toolbar. Verified with
  a probe app: an 800×600 rect gave an 800×600 frame and a
  `contentLayoutRect` 568 points high without a toolbar and 534 with
  one. This contradicts the stage 0 note that the method includes the
  toolbar. The legacy frame adds `frame.height -
  contentLayoutRect.height` instead.
- In the full parallel suite, a main-actor task can wait tens of seconds
  to resume. Logging the traffic task showed its first 50 ms sleep
  resuming after 0.45 seconds, and its cancelled sleep resuming 27
  seconds later, at the end of the run. That explains the traffic test
  flake recorded in stage 6, which failed 5 of 10 runs once this
  stage's tests were added. The test now checks one traffic line and
  the task's cancellation directly, without waiting. The cause of the
  delay was not found.

**Fixed in review**

- The import cleared `RBSplitView V` keys from the spike's domain, which
  nothing writes there. Removed.
- A test helper's unused result warned. Marked discardable.

**Departures from the plan**

- Lemuria's frame keys are kept under their own names rather than
  mapped to `layout.windowFrame`, because converting them needs the
  window's chrome. A window with no saved frame converts and saves them
  when it opens. The W2 and stage 7 text say so.
- The import also maps view-list collapse, from RBSplitView's state,
  and copies preferences, remembered mappings, and window names, so an
  import places views as Atlantis would.
- Importing replaces every `lemuria.*` and `layout.*` key in the
  `LayoutSpike` domain, then relaunches. The control panel's and
  toolbars' own state is kept.
- A3: a scattered window starts collapsed only when it has no saved
  view-list state. Before, every relaunch collapsed it again, ignoring
  D1's saved state. The A3 text says so.
- The relaunch reuses the store, closing every window and reopening the
  views, rather than creating a new store. The registry's order and the
  saved defaults are all that carry over. Activity, focus, and selection
  start over.

**Lemuria behaviors**

"Source" means reading `RDNestedViewManager.m`, `RDNestedSourceView.m`,
and `RBSplitView.m`. "Export" means `defaults export
net.riverdark.Atlantis` on this machine, read only.

- **W2 characterized.** `newWindowWithName:contentRect:` uses the saved
  size only when both values are nonzero, and the position likewise.
  The size is the content view's, below the title bar and toolbar, and
  the position is the frame's origin. Source. The export had 467 saved
  sizes but only 7 positions. The spike applies a size without a
  position at the default origin, as Lemuria does.
- **W2 checked against the export.** `lemuria_main` was saved at
  (272, 164) with a 1251×859 content size. Adding 66 points of chrome
  puts the window's top at y = 1089, exactly the top of this screen's
  visible frame, so the chrome rule matches what Atlantis drew. In the
  spike, the imported window measured 1251×925 at (272, 164) with
  `CGWindowListCopyWindowInfo`.
- **D1 characterized.** Lemuria sizes the list from
  `lemuria.outlineView.width`, then restores RBSplitView's autosave,
  then calls `adjustSubviews`, which raises the width to the minimum of
  120. A negative width means collapsed. The `_rdViewCollapsed` flag set
  from a zero outline width is never read. Source. In the export, the
  two widths matched where both were set.
- **D1 expansion.** Window IDs contain periods and colons, such as
  `lemuria_window:817750946.643086.1` and
  `window:Atlantis.spawn:Lost Souls:OOC`. Only true values are imported.
  Export and tests.
- **A3.** Scattered window IDs use Atlantis's view UID,
  `Atlantis.spawn:<path>` (`RDAtlantisSpawn.viewUID()`). The spike's IDs
  are `spike:<path>`, so imported scattered windows' state does not
  match the spike's scattered windows. Not changed.

**Open items**

- Dropped by decision on 2026-11-30, because exact fidelity to
  Atlantis's placement and saved state is out of scope: comparing an
  import with Atlantis's own windows, and matching Atlantis's
  `Atlantis.spawn:<path>` view IDs so scattered windows import.
- Still open from stage 2: check A6's timing in Atlantis.
- Stage 10: the main-actor delay in the parallel suite, which other
  hosted tests that wait on tasks could also hit.
- Still open from stage 6: the VoiceOver checks, the sidebar arrow-key
  finding, and the control panel's empty Move to Window submenu.

### Stage 8: Objective-C bridge (2026-11-30)

Commit `d0e91a6`.

**Inventory**

From Atlantis's sources and Lemuria's headers, read only. Counts are
call sites of `[[RDNestedViewManager manager] …]` in Atlantis's `.m`
files.

| Lemuria API | Atlantis use | Bridge |
| --- | --- | --- |
| `+manager` | Every call site | Kept. Returns the instance the host sets at launch, rather than creating one. |
| `currentFocusedView` | 17 | Kept. |
| `viewByPath:` | 21 | Kept, ignoring case across windows (H7). |
| `selectView:` | 10, one through `performSelector:afterDelay:` | Kept. |
| `addView:`, `removeView:`, `viewRequestedClose:` | 1 each, plus `removeView:` in world teardown | Kept. A duplicate path is refused (H4), where Lemuria added it anyway. |
| `viewByUid:` | 1 | Kept. |
| `view:hasActivity:` | 2, always `YES` | Kept. `NO` is ignored, because focus clears activity. |
| `hasActivitySelf:`, `activeViews`, `selectNextActiveView` | 1 each | Kept. |
| `currentWindowUID` | 1 | Kept: the main window's ID, or the new window's during its toolbar request. |
| `setDelegate:`, delegate `weightForView:` and `nestedWindowToolbar:` | Main controller | Kept. The delegate is a protocol now, where Lemuria declared it as an `@interface`, and is held weakly. |
| `windowForUID:` | 2, toolbar items | Changed: returns `NSWindow`. |
| `renameWindow:withTitle:` | Rename panel | Changed: takes `NSWindow`. |
| `[window isKindOfClass:[RDNestedViewWindow class]]`, `[window windowUID]` | Main controller, application, event state, four event actions, two toolbar items, rename panel | Changed: `-windowUIDForWindow:`, which answers `nil` for other windows. |
| `[window displayView]`: `selectedView`, `nextView`, `previousView`, `isViewListCollapsed`, `expandViewList`, `collapseViewList` | Application keys, Toggle Spawn List, event state, Atlantis tests | Changed: the same methods on `-displayForWindow:`'s object. |
| `[[display collection] realViewsFlattened]` | Command-digit | Changed: `realViewsFlattened` on the display object. |
| `RDLemuriaHasNewActivityNotification`, `RDLemuriaHasNoActivityNotification`, `RDLemuriaViewSelectionDidChange` | Main controller, two toolbar items | Kept, with the view as the object, in Lemuria's order. |
| `RDNestedViewDescriptor` | `RDAtlantisSpawn` (Swift), `WorldNotesView` | Kept. The tree methods, `isFolder`, `subviewDescriptors`, `addSubview:`, `removeSubview:`, and `sortSubviews`, are optional and never called, because the store owns the tree. The protocol now adopts `NSObject`. |
| `isLeopard` | `EventEditor.m` | Dropped. Always true on supported systems. |
| `setDisplayClass:`, `syncDisplayClass`, display classes | `WindowingPreferences.swift` maps the style to a class | Dropped. The style preference drives the store. |
| `isTiger`, `updateAllViews`, `uidCounter`, `placeholderView:inWindow:`, `beginDraggingView:onEvent:`, `isDragging`, `removeWindow:`, `hasActivity:`, `activityCount:`, `activityCountSelf:`, `viewReceivedFocus:` | None | Dropped. |

So every manager call and notification Atlantis uses carries over
unchanged, except the four that reach Lemuria's window and display
classes, which move to two manager methods with the same answers.

**Toolchain**

- An Objective-C target in SwiftPM needs no settings. It compiles with
  ARC, which `SpikeSpawn.m` checks with `#error`.
- SwiftPM generates `LayoutBridge-Swift.h` in the build folder. It
  declares `@interface RDNestedViewManager : NSObject
  <RDNestedViewManaging>` with Lemuria's selectors and the `manager`
  class property. An Xcode app target like Atlantis imports its own
  generated header. In the package, the Objective-C target cannot
  import it, because the bridge depends on that target, so the client
  receives the manager as a protocol object. Verified by reading the
  header.
- With `NS_SWIFT_UI_ACTOR` on the Objective-C protocols, the
  `@MainActor` Swift class conforms without `@preconcurrency`, which
  `RDAtlantisSpawn` needs today. Swift's imported names matched the
  bridge's methods with no `@objc(…)` renames except the class and
  `+manager`. Verified by compiling.
- Swift 6.3.3 crashed in SIL generation on `responds(to:)` called on a
  class held as `AnyObject` inside `#expect`. The test uses
  `class_getClassMethod` instead.

**Process**

- The adjacent-view model test and the style-switch focus test were
  written before their code. The first failed before the fix. The
  bridge and its tests were written together.
- 14 deliberate bugs were each caught, with every test running each
  time: no unfocus call, no activity-cleared notification, the
  selection notification first, no close call, a case-sensitive
  `viewByPath:`, no current window during the toolbar request, a
  duplicate replacing the open descriptor, live state not read before a
  close, no focus call, Next View ignoring the visible order, no refocus
  after a style switch, the adjacent-view query reversed, the client
  logging other managers' spawns, and no `+manager`. The client bug is
  caught only because other tests post notifications in parallel.
- 10 consecutive complete runs of 286 tests passed.

**Platform behavior**

- The descriptor's own `NSView` stayed the same instance, with its
  subclass state, text, selections, and unsent input, through Move to
  New Window, a move back, a drag that ended over another window, every
  style, and collapsing and expanding the view list. Verified by hosted
  tests with an Objective-C `NSView` subclass.
- The scroll position was kept exactly through moves, where the size
  does not change. A style switch moved it by up to 42 points and a
  collapse by 1 point, even at the same final size, because the content
  is laid out at other sizes on the way. Keeping output at the end
  through a resize is the content's job, as `SpawnController` already
  watches its output's frame. Measured in a probe test.
- `NSTextView` lays out text lazily, so a document's height grows after
  the first measurement. Measurements force layout with
  `ensureLayout(for:)`. Found when the height grew from 2816 to 3063
  points at the same width.
- A style switch takes the view out of its window and adds it to the
  new display: `will:nil`, `did:nil`, `will:window`, `did:window`. A move
  does the same, or reparents straight into the new window, depending
  on which window the coordinator updates first. It iterates a `Set`,
  so the order varies between runs. Observed in test runs.
- Lemuria's notifications go through the default center, so every
  manager in a process sees them. Atlantis has one manager. The stand-in
  client logs only its own spawns, because parallel tests have several.

**Fixed in review**

- A style switch left the window's first responder on the window or the
  sidebar, so the focused view lost keyboard focus. The coordinator now
  focuses the focused view's content after rebuilding displays. Found by
  the bridge's state test, with a coordinator test added.

**Departures from the plan**

- The bridge does not repeat Simulate Relaunch. Quitting ends the
  views' sessions in the app, and stage 7 covers what carries over. The
  stage 8 text says so.
- `ToolbarProviding` returns an optional toolbar, because Lemuria's
  delegate method may return `nil`.

**Lemuria behaviors**

- **V3 order.** Lemuria's `viewReceivedFocus:` tells the old view it
  lost focus, then the new view it gained it, clears the new view's
  activity, and posts the selection change. The bridge does the same.
  Source and tests.
- **V1, H5 close order.** Lemuria's `removeView:` removes subviews first,
  then the view from its display, which reselects, then calls `close`.
  So the replacement view gains focus before the closed view hears
  `close`. The bridge matches. Unlike Lemuria, the closed view is not
  told it lost focus, as decided in stage 3. Source and tests.
- **Spawn focus.** `RDAtlantisSpawn.viewWasFocused` does nothing while
  the app is inactive. Hosted tests run inactive, so the stand-in always
  takes focus. Source.

**Open items**

- Stage 10: make the coordinator update windows in a fixed order, so a
  move reparents a view the same way every time.
- Stage 10: Atlantis would replace `RDNestedViewWindow` uses in 11
  source files and one test, and drop Lemuria's display classes from
  `WindowingPreferences.swift`. Its other call sites match the kept
  protocols. Counted by searching Atlantis's sources.
- Still open from stage 7: the main-actor delay in the parallel suite.
- Still open from stage 6: the VoiceOver checks, the sidebar arrow-key
  finding, and the control panel's empty Move to Window submenu.
- Still open from stage 2: check A6's timing in Atlantis.

### Stage 9: Native window tabbing experiment (2026-11-30)

Commit `79f342c`.

**Result**

Native window tabbing can serve as the tabbed style. Each view keeps its
own window, so its content never moves, and AppKit provides tab close
buttons, dragging tabs between windows, Move Tab to New Window, Merge
All Windows, and the tab overview. The store stays the source of truth,
and the adapter is about 300 lines. Two limits remain: tabs are flat, as
in the custom tabbed style, and the order can only be enforced after the
user changes it. The user confirmed on 2026-11-30 that dragging a tab
into another window and out of a window works in the running app.

The three questions:

- **Tab group changes can be observed and mapped back.** AppKit posts no
  public notification, but key-value observing reports each window's
  `tabGroup` and each group's `windows` and `selectedWindow` for Move
  Tab to New Window, Merge All Windows, `addTabbedWindow(_:ordered:)`,
  `removeWindow(_:)`, `insertWindow(_:at:)`, and selection. Verified by
  probe tests and the hosted tests, which make each change in code.
  Dragging a tab with the mouse into another window and out of a window
  worked in the running app. Confirmed manually by the user on
  2026-11-30.
- **`NSWindowTab.accessoryView` shows activity counts.** In the running
  app, each tab showed its count beside its title. In hosted tests the
  accessory is placed in a stack view that is not in any window, so only
  the running app shows it. Verified by capturing the tab window.
- **Placeholders, the hierarchy, and remembered mappings still work** in
  the store, which is unchanged. Placeholders have no tab and the tabs
  are flat, in tree order, as in the custom tabbed style. A world's tab
  moved out takes its spawns' tabs along, because the store moves the
  subtree, and a tab moved out is remembered in its new window (A6, A7).
  Verified by hosted tests.

**Toolchain**

- A block sent to the main queue does not run during a test's nested
  run-loop spin, because the test itself runs as a main-queue job. The
  adapter schedules its reconcile with `RunLoop.main.perform`, which runs
  in nested spins too. Found when the reconcile ran only after a test's
  wait had timed out.
- `WindowCleanup` closed every live fixture's windows after each test,
  including tests still running in parallel. The bridge and native
  fixtures now record `Test.current?.id`, which is set while a suite
  instance is created, and clean up only their own test's windows.
  `CoordinatorFixture` still cleans up every fixture. Found when the
  native tests failed together in some full runs, with their windows
  gone.

**Process**

- The adapter and its tests were written together, after probe tests
  of the tab API.
- Six deliberate bugs were each caught, with every test running each
  time: ignoring the group a store window owned, not restoring tab
  order, ignoring tab selection, counting only a view's own activity,
  not requesting a close, and not moving tabs merged into another group.
  The first was missed at first, because Move Tab to New Window leaves a
  one-against-one tie, and caught after a test moved two tabs out.
- 10 consecutive complete runs of 296 tests passed.

**Platform behavior**

- With automatic tabbing on, which it is outside the app's own setting,
  a `.preferred` window ordered front joins any group with its tabbing
  identifier. Each store window's first window opens with tabbing
  disallowed, then switches to `.preferred`. Verified by hosted tests,
  where store windows otherwise ran together.
- Tabs can only move between windows that share a tabbing identifier,
  and Merge All Windows takes every window in the app with it. The
  adapter uses one identifier for all view windows. Tests use one each,
  because a merge took other tests' windows and crashed in AppKit.
- `moveTabToNewWindow(_:)` leaves the remaining tabs in the original
  group object, and the moved tab gets a new one. The adapter keeps the
  group each store window owned, and that group keeps the store window.
- AppKit gives every window in a tab group the same frame. Verified by
  probe.
- AppKit raised internal exceptions in `NSWindowStackController` twice:
  when Merge All Windows met windows that were closing, and when the
  adapter changed tab groups from an observer while AppKit closed a tab.
  The adapter stops observing before it closes windows, and reconciles
  after AppKit finishes a change. Found from the crash stacks.
- AppKit lets the user reorder tabs, and has no way to prevent it. The
  adapter puts the store's order back after a change.

**Departures from the plan**

- The experiment's tab close button shows no confirmation sheet, so a
  live view stays open. The container windows' sheet would carry over.
- The experiment does not save frames. Frames would be saved per store
  window, because the group shares one.
- `-startTraffic` was added to show counts in a capture.

**Open items**

- Resolved on 2026-11-30: dragging tabs with the mouse, confirmed by the
  user.
- Stage 10: decide between native tabbing and the custom tab strip for
  the tabbed style. Native tabbing does not help the source and outline
  styles, which need the sidebar.
- Stage 10: `CoordinatorFixture` still cleans up every fixture after
  each test.
- Still open from stage 8: update windows in a fixed order.
- Still open from stage 7: the main-actor delay in the parallel suite.
- Still open from stage 6: the VoiceOver checks, the sidebar arrow-key
  finding, and the control panel's empty Move to Window submenu.
- Still open from stage 2: check A6's timing in Atlantis.

### Stage 10: Findings (2026-11-30)

Commit `2a2f6ec`.

**Process**

- The [Findings](#findings) were compiled from every stage notes entry,
  the behavior specification, the migration plan's increments 4 and 5,
  and a scan that maps each rule ID to the tests that cite it. No code
  changed, so no tests were rerun.
- Sizes were measured from the sources: lines with and without comments
  and blank lines in each target, and Lemuria's nested view system,
  RBSplitView, and PSMTabBarControl.

**Departures from the plan**

- The findings add decisions for the user and a correction to the
  migration plan, which recommends `NSTabViewController` and frame
  autosave names. The migration plan itself is not changed.
- Stage 9's open item about `CoordinatorFixture` cleanup is not fixed.
  It closes every fixture's windows after each test, which has not
  failed a run, and it does not affect the findings.

**Open items**

- The decisions in the findings: the tabbed style, collapsing the view
  list, and W2's default window.
- Updating the [Lemuria migration plan](../../Documentation/LemuriaMigrationPlan.md) from
  the recommendation.
- Still open from earlier stages and listed in the findings: the window
  update order, the main-actor delay in the parallel suite, the deferred
  VoiceOver and appearance checks, the sidebar arrow-key behavior, and
  A6's timing in Atlantis.
