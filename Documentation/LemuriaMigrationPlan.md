# Lemuria migration plan

This plan replaces the sibling Lemuria framework with Atlantis-owned code
built on AppKit and SwiftUI APIs available at Atlantis's deployment
target. The app targets macOS 13.5. The owner chose macOS 14 as the
minimum on 2026-11-30, and raising the project is tracked in
[#67](https://github.com/jimcheng256/Atlantis/issues/67). It
covers the nested window and view system, the spawn output editor, the
split views, and the Event Editor's chained list. Lemuria, its vendored
PSMTabBarControl and RBSplitView, and the `../Lemuria` project reference
are removed at the end.

## Status as of 2026-12-05

| Increment | Status | Verification |
| --- | --- | --- |
| 0. Characterization baseline | Not started | |
| 1. Spawn split view | Not started | |
| 2. Spawn output editor | Not started. To be redesigned. | |
| 3. Event Editor chained list | Not started. To be redesigned. | |
| 4 and 5. Nested view model, display styles, and windows | Prototyped in the layout spike. Not started in Atlantis. | [Spike findings](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#findings) |
| 6. Remove Lemuria | Not started | |

The plan began as an assessment from source inspection of both
repositories. Since then:

- The [layout prototype](../Prototypes/LayoutSpike/LayoutPrototypePlan.md), finished on 2026-11-30, built a
  standalone Swift replacement for the Nested View System and the
  display styles in `Prototypes/LayoutSpike`. Its
  [findings](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#findings) conclude that the replacement is feasible.
  This plan follows its recommendations: increments 4 and 5 are
  combined, the tabbed style does not use `NSTabViewController`, and
  layout state does not use AppKit's frame autosave. Its
  [port checklist](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#port-checklist) lists the decisions and
  engineering work still open.
- On 2026-11-30 the owner decided that the spawn output view (Text
  Handling) and the chained list will be redesigned, reusing at most
  Lemuria's API shape. Increments 2 and 3 below describe the behavior
  to keep, not the design.
- The Atlantis [warning resolution](#warning-resolution-status) finished
  on 2026-12-05 and changed several Lemuria call sites.

## Warning resolution status

As of 2026-12-05, the Atlantis
[warning resolution workplan](WarningResolutionWorkplan.md) is complete
on the `warning-resolution` branch. It finished with
[batch 189](WarningResolutionArchive.md#batch-189-version-check-removal), and the owner signed
off after the increment 7 review gate at `70d415b`. The
[handoff](WarningResolutionHandoff.md#resume-here) has the evidence.
Atlantis now builds with no warnings or project diagnostics of its own.
Lemuria was outside that scope. Its 692 warning lines and its
traditional headermap warning remain, and its source is unchanged at
`67a9eba`. No increment of this plan has started.

The app still targets macOS 13.5. The hosted test target moved to 14.0
to match Xcode's XCTest libraries. Raising the whole project to macOS 14
is tracked in [#67](https://github.com/jimcheng256/Atlantis/issues/67).
If that lands first, the replacement can use macOS 14 APIs.

The [compatibility constraints](#compatibility-constraints) still hold.
No warning batch changed `RDAtlantisSpawn.h` or `RDAtlantisSpawn.m`, or
any `RDNestedViewDescriptor` selector. The `lemuria.*` keys are
unchanged. They stay in the application preference domain even when
Atlantis runs with a profile directory, because Lemuria reads them
there. See [Atlantis profiles](AtlantisProfiles.md). Decide whether the
replacement moves them into the profile.

The warning work changed how Atlantis calls Lemuria in these places.
It added no Lemuria API that Atlantis did not already use. The
replacement must keep each behavior. Hosted tests that cover it are
named in parentheses.

- **Toolbar Search** keys each item by its window. Search and Clear act
  on the selected spawn of the search field's own window, through
  `displayView` and `selectedView`, instead of the globally focused view.
  See [Toolbar Search can act on a different window](DiscoveredBugs.md#toolbar-search-can-act-on-a-different-window)
  (`testToolbarSearchCreatesSeparateItemsForRequestingWindows`,
  `testToolbarSearchAndClearOnlyAffectTheirOwnWindow`).
- **Toolbar items** for Search and World Status are released when
  Lemuria closes their window, as in
  [batch 112](WarningResolutionArchive.md#batch-112-toolbar-nib-loading)
  (`testClosedWindowReleasesSearchAndWorldStatusViews`).
- **The log opener** requires a key Lemuria window whose selected spawn
  belongs to the active world, and parents its sheets there. See
  [Scrollback progress requires a key window](DiscoveredBugs.md#scrollback-progress-requires-a-key-window)
  and [batch 125](WarningResolutionArchive.md#batch-125-log-save-dialog-nib-ownership)
  (`testOpenLogRequiresTheActiveWorldsKeyWindow`).
- **Rename Window** opens one sheet per window and still saves through
  `renameWindow:withTitle:` and `lemuria.windowName.<uid>`, as in
  [batch 127](WarningResolutionArchive.md#batch-127-per-window-rename-window-sheets)
  (`testRenameSheetsKeepIndependentDraftsAndEndWithTheirWindow`).
- **World Notepads** save and remove their view from the manager when
  the world closes, as in
  [batch 128](WarningResolutionArchive.md#batch-128-save-and-close-world-notepads)
  (`testWorldCloseSavesAndRemovesItsNotepadInEitherPlacement`).
- **The chained list** retains its selection delegate. The Event Editor
  therefore passes a weak forwarding target for selection and for the
  up and down buttons. See
  [Event Editor delegate retain cycle](DiscoveredBugs.md#event-editor-delegate-retain-cycle)
  and [batch 79](WarningResolutionArchive.md#batch-79-event-editor-delegate-ownership). A
  replacement with a weak delegate can drop the forwarding target. The
  collected and negated conditions create `RDAtlantisConditionItem` rows
  and own their nested nibs, as in
  [batch 142](WarningResolutionArchive.md#batch-142-complex-and-negated-condition-configuration)
  (`testNestedConditionEditorsReleaseTheirViews`,
  `testNewComplexConditionDisplaysChildWithoutStoringIt`,
  `testEventAndAliasTabsEditTheReplacementCollection`).
- **The spawn divider** passes its unflipped background image to
  `RBSplitView`'s `setDividerBackground:`, which copies and flips it, as
  in [batch 115](WarningResolutionArchive.md#batch-115-spawn-divider-background). Increment 1
  must draw the divider in the same orientation.
- **The MUSH Text Editor** copies styled text under
  `net.riverdark.atlantis.attributed-text`. It still reads the legacy
  `RDTextType` format, because Lemuria's `RDTextView` writes it, as in
  [batch 169](WarningResolutionArchive.md#batch-169-mush-clipboard-format). When increment 2
  replaces `RDTextView`, decide what the output view copies. The legacy
  reader and its [warning suppression](WarningResolutionHandoff.md#warning-suppressions)
  can then be removed.

The tests above cover part of the
[characterization baseline](#0-characterization-baseline): two-window
toolbar behavior, rename sheets, notepad placement, and nested chain
release. They do not cover window assignment, activity, display-style
switching, output buffering or chained list moves. The open question in
[the saved view-weight fallback](DiscoveredBugs.md#investigate-the-unreachable-saved-view-weight-fallback)
([#15](https://github.com/jimcheng256/Atlantis/issues/15)) also involves
Lemuria's placeholder views.

## Current dependency

Lemuria is about 11,000 lines of Objective-C, not counting the vendored
PSMTabBarControl. Atlantis depends on four areas.

| Lemuria area | Atlantis use |
| --- | --- |
| Nested View System: `RDNestedViewManager`, `RDNestedViewCache`, `RDNestedViewPlaceholder`, `RDNestedViewDescriptor`, `RDNestedViewDisplay`, `RDNestedViewWindow` | About 30 files. `RDAtlantisSpawn` adopts the descriptor protocol. Scripting, events, toolbars, and the main controller call `viewByPath:`, `currentFocusedView`, `selectView:`, and related selectors. `WindowingPreferences.swift` selects the display class. |
| Display styles: `RDNestedSourceView`, `RDNestedTabBarView`, `RDNestedOutlineView`, plus `RDOutlineView`, `RDSourceListCell`, `RDNestedTabView`, `RDTabViewItem` | Selected at runtime by `lemuria.display.style`. Uses PSMTabBarControl, RBSplitView, and `RSGradientSquareButton` internally. |
| RBSplitView | The spawn output and input split in `SpawnTerminal.swift` and the sidebar split in `RDNestedSourceView`. |
| Text Handling: `RDTextView`, `RDScrollView`, `RDScroller`, `RDLayoutManager` | The spawn output pane. See [RDAtlantisSpawn.md](RDAtlantisSpawn.md). |
| Chained List System: `RDChainedListView`, `RDChainedListItem`, `RDChainedListItemContent`, `RDChainedListButton` | `EventEditor`, `Condition-CollectedConditions`, and `Condition-Negate`, including their XIBs and the `RDAtlantisConditionItem` and `RDAtlantisActionItem` subclasses. |

Atlantis does not use `RSActionPopUpButton`, `RSStepperButton`,
`RSLinearAxialShading`, `PTYTabView`, or `NSApplicationWindowAtPoint`
directly.

## Native replacements

| Lemuria piece | Replacement |
| --- | --- |
| `RBSplitView`, `RBSplitSubview` | `NSSplitView`, or `NSSplitViewController` with `NSSplitViewItem` for collapse, holding priority, sidebar behavior, and autosave. |
| `RDNestedSourceView`, `RDNestedOutlineView`, `RDOutlineView`, `RDSourceListCell` | An `NSSplitViewController` sidebar with a view-based, source-list `NSOutlineView`. Activity counts use a badge in the cell view. The spike built this. |
| `RDNestedTabBarView`, PSMTabBarControl | The spike's SwiftUI tab strip, or native window tabbing. `NSTabViewController` has no close buttons, counts or tab drag-out. The choice is open. See the [decision](#decision-window-and-tab-model). |
| `RDNestedTabView`, `RDTabViewItem` | `NSTabView` with no tabs, or the content side of `NSTabViewController`. |
| `RSGradientSquareButton` sidebar bar | A standard bottom bar using `NSButton` with an accessory or small-square bezel. |
| `NSApplicationWindowAtPoint` | `NSWindow.windowNumber(at:belowWindowWithWindowNumber:)` and `NSApp.window(withWindowNumber:)`. |
| View drag with `dragImage:at:offset:…` and `draggedImage:endedAt:` | `NSDraggingSession` and `NSDraggingSource`. This removes the `sleep(1)` workaround for same-window drops. |
| Link cursor rects in `RDTextView` | Built-in `NSTextView` link handling with `linkTextAttributes`. |
| `searchForString:` and `clearSearchString:` | `NSTextFinder` with `usesFindBar`. |
| Floating timestamp and tooltip panel | `addToolTip(_:owner:userData:)` and `view(_:stringForToolTip:point:userData:)`. |
| `RDLayoutManager` | No replacement. It only flushes `RDTextView`'s pending buffer before layout queries. |
| Manual frame persistence in `lemuria.windowPos.*` and `lemuria.windowSize.*` | The spike's `LayoutStatePersisting` pattern, which saves frames, sidebar widths and expansion synchronously, with a one-time read of Lemuria's keys. AppKit's frame, split view and outline autosave saved after windows closed and restored against early sizes. See [where native components were not enough](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#where-native-components-were-not-enough). |

## Behavior to reimplement

These behaviors have no AppKit equivalent. Characterize each one before
replacing it.

1. **Nested view model.** The spike's
   [behavior specification](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#behavior-specification) states these
   rules in detail, with its intended differences. `RDNestedViewManager`
   and `RDNestedViewCache` provide:
   - A hierarchy keyed by colon-separated paths such as `world:character`,
     with `RDNestedViewPlaceholder` parents for children whose parent is
     not open.
   - Window assignment. A view's remembered `lemuria.viewWindow.<path>`
     mapping wins under every policy. Otherwise `lemuria.window.behavior`
     applies. The `contained` value uses `lemuria_main`. The `scattered`
     value gives the view its own window. The automatic value walks up
     the path. At each ancestor it uses that ancestor's window if the
     ancestor is open, or its remembered mapping if not. It then falls
     back to the window with the most views, then to `lemuria_main`.
   - Persistence of view-to-window mappings and window titles.
   - Activity tracking with counts rolled up through the hierarchy, the
     `RDLemuriaHasNewActivityNotification` and
     `RDLemuriaHasNoActivityNotification` notifications, and
     `selectNextActiveView`.
   - Focus tracking and `RDLemuriaViewSelectionDidChange`.
   - Close confirmation based on `isLive` and `closeInfoString`, governed
     by `lemuria.askViewClose`.
   - Runtime display-style switching that moves every open window's views
     into a new display view.
   - The delegate hooks `weightForView:` and `nestedWindowToolbar:`.
2. **Sticky autoscroll.** `RDScrollView` follows new output only while the
   reader is at the bottom. Replace the knob-proportion check with an
   observer on the clip view's bounds that records whether the document's
   end is visible.
3. **Buffered append.** `appendString:` coalesces output for 5 ms, flushes
   after at most 1 second, and flushes before mouse, copy, command, and
   layout activity. `commit()` forces a flush. Preserve these semantics,
   as [RDAtlantisSpawn.md](RDAtlantisSpawn.md) requires.
4. **Scrollback limit.** When the line count reaches the limit, the editor
   removes the oldest lines plus 25 percent of the limit. It keeps the
   reader's scroll position and selection stable. The current
   implementation counts UTF-8 bytes against `NSString` indexes. Use
   `NSString` line ranges in the replacement and cover non-ASCII output.
5. **Input redirect.** Typing, pasting, or pressing Return in the
   read-only output moves focus to the input editor and forwards the
   input.
6. **Timestamp tooltip.** The tooltip appears only in the leading 25
   points. It reads `RDTimeStamp` and `RDTooltips` attributes and asks the
   delegate through `shouldShowTooltipFor:`.
7. **Chained list.** `RDChainedListView` stacks titled, bordered items
   whose height follows their content. Each item hosts a condition's or
   action's configuration view. The list provides:
   - Single selection shown by the item's border color, reported through
     `chainedListViewSelectionDidChange:`. Remove buttons act on the
     selected item.
   - Title bar buttons drawn from `RDChainedListButton` images and
     hit-tested by hand. The Event Editor adds up and down buttons that
     call `moveUp:` and `moveDown:`. A click on an unselected item only
     selects it, so the buttons respond only on the selected item.
   - Main and alternate content, animated when selection changes.
     Atlantis passes the same view for both, so items never visibly
     collapse.
   - Autocollapse, which shrinks the list's height to fit its items,
     resizes its superview, and asks the enclosing item to resize. This
     lets the collected and negate conditions nest a chain inside an item
     of another chain.

   Rebuild it as an `NSStackView` of item views with real `NSButton`
   controls and height that fits content through nested chains. The
   main and alternate swap is not needed. The replacement must fix both
   defects recorded in Lemuria's `DiscoveredBugs.md`: narrowed move
   indexes and the missing `NSNotFound` sentinel in `positionOfItem:`.

## Decision: window and tab model

Lemuria hosts many spawns in one window and presents them in one of three
interchangeable styles. Native window tabbing uses one `NSWindow` per tab
and a flat tab bar. It cannot show the world and character hierarchy, and
it can show activity only through `NSWindowTab.accessoryView`.

Recommendation: keep the container model. Implement the source and
outline styles with `NSSplitViewController` and a source-list
`NSOutlineView`. The spike confirmed this model.

For the tabbed style, `NSTabViewController` cannot provide close
buttons, activity counts or dragging a tab out. The spike built two
alternatives: a custom SwiftUI tab strip, and native window tabbing,
tried in its stage 9. Its [recommendation](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#decisions-for-you)
is to keep the custom strip, so all three styles share one window
system, and to revisit native tabbing afterward.

Confirm the tabbed style before starting increments 4 and 5.

## Compatibility constraints

- Keep `RDNestedViewDescriptor`'s selectors and `RDAtlantisSpawn`'s
  Objective-C interface. Scripts, events, and toolbars resolve views by
  path and UID. The spike changes the shape on purpose: its tree methods
  become optional because the model owns the tree, and window checks go
  through the manager. See its
  [Objective-C API shape](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#objective-c-api-shape).
- Keep existing preferences working. Read these keys, or migrate them once
  with a versioned migration:

  | Key | Purpose |
  | --- | --- |
  | `lemuria.display.style` | Source, tabbed, or outline style |
  | `lemuria.window.behavior` | Automatic, contained, or scattered grouping |
  | `lemuria.dragging.disabled` | View drag between windows |
  | `lemuria.display.smallicons`, `lemuria.display.trafficIcon` | Display options |
  | `lemuria.askViewClose` | Close confirmation |
  | `lemuria.content.bordered` | Content border |
  | `lemuria.viewWindow.<path>` | View-to-window mapping |
  | `lemuria.windowName.<uid>` | Window title |
  | `lemuria.windowPos.{x,y}.<uid>`, `lemuria.windowSize.{width,height}.<uid>` | Window frame |
  | `lemuria.outlineView.width.<uid>` | Sidebar width |
  | `lemuria.itemExpanded.<path>` | Sidebar expansion state |
  | `RBSplitView H <path>` | Spawn output and input divider |

- Keep the `RDLemuria…` notification names, or update every observer in
  the same increment.
- Update XIB custom class names when a replacement changes a runtime class
  name.
- Keep each increment shippable. Lemuria stays linked until increment 6.

## Increments

### 0. Characterization baseline

Add hosted tests in `Tests/AtlantisTests` for current behavior. Use
temporary defaults suites.

- Window assignment under all three grouping values, including parent
  inheritance, remembered mappings, and placeholder parents.
- Activity counts, notifications, next active view, and the Dock badge.
- Display-style switching with open worlds.
- Output buffering, flush on `commit()`, sticky autoscroll, scrollback
  trimming with ASCII and non-ASCII text, and selection stability.
- Divider restoration from `RBSplitView H <path>`.
- Chained list add, remove, move, selection callbacks, button clicks on
  selected and unselected items, and item and list heights for a chain
  nested in a collected condition.

### 1. Spawn split view

Replace `RBSplitView` in `SpawnTerminal.swift`, `SpawnView.swift`,
`SpawnController.swift`, and `RDAtlantisSpawnInterop` with `NSSplitView`.
Migrate the saved divider position. Preserve pane order, divider artwork,
and the resize notifications used for terminal dimensions.

Verify the spawn tests and the increment 0 divider test.

### 2. Spawn output editor

Decided on 2026-11-30: the output view will be redesigned, reusing at
most Lemuria's API shape. The behaviors below still apply to the
redesign.

Add an Atlantis `NSTextView` subclass and scroll-view logic that implement
behaviors 2 through 6. Use `NSTextFinder`, native link cursors, and native
tooltip ownership. Remove the dependency on `RDLayoutManager`. Decide
whether the editor stays on TextKit 1, and record the reason here.
Update `RDAtlantisSpawn.md`.

Verify the output tests, the ANSI and Truecolor suites, logging through
`scrollbackData()`, and a manual check with high-volume output.

### 3. Event Editor chained list

Decided on 2026-11-30: the chained list will also be redesigned, reusing
at most Lemuria's API shape. The behaviors below still apply to the
redesign.

Add an `NSStackView`-based chained list with selectable items, title bar
buttons, and content-fitting height. Switch `EventEditor`,
`Condition-CollectedConditions`, `Condition-Negate`, their XIBs, and the
item subclasses to the new class. Replace the up and down image buttons
with `NSButton` controls. Decide whether they stay limited to the
selected item, and record the decision here. Add the index and sentinel
cases from `DiscoveredBugs.md`.

Verify the chained list tests. In the hosted editor, open, edit, reorder,
and save events, including an event with a collected condition that
holds a negated condition. Check that the nested items resize as
conditions are added and removed.

### 4 and 5. Nested view model, display styles, and windows

The [layout prototype plan](../Prototypes/LayoutSpike/LayoutPrototypePlan.md) specifies the current behavior in
detail, and the spike implements it. Combine increments 4 and 5, as its
[recommendation](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#recommendation-for-increments-4-and-5)
explains: the model's events drive the displays directly, so adapting
Lemuria's display views to a new model first would be glue for code this
increment deletes.

Move the spike's model, window layer and Objective-C bridge into
Atlantis, as that recommendation lists, and leave its control panel and
stand-ins behind. Keep the Objective-C runtime names and the selectors
Atlantis calls, with the changes in the spike's
[Objective-C API shape](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#objective-c-api-shape): windows are plain
`NSWindow`s, and `windowUIDForWindow:` and `displayForWindow:` replace the
checks for `RDNestedViewWindow` and its `displayView`. Port Atlantis's
call sites to that shape, including the ones the warning work changed.
See [Atlantis changes since the spike](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#atlantis-changes-since-the-spike).
Save layout state with the `LayoutStatePersisting` pattern, and read
Lemuria's keys once. Update `WindowingPreferences.swift`.

Verify the full hosted suite, the spike's model and window tests adapted
to the Atlantis test target, and the increment 0 tests. Manually check
each style, moving views between windows, close confirmation, window
title renaming, and relaunch restoration. Record the accessibility and
appearance checks from the port checklist.

### 6. Remove Lemuria

Remove the Lemuria project reference, framework link, and copy phase.
Remove the stale `Support/Lemuria.framework` file reference to
`/Users/pax/Source/Atlantis/Support/Lemuria.framework` and the copied
headers under `Support/` after checking that no build phase uses them.
Update the About box credits, `Atlantis-Bridging-Header.h`, the README
checkout instructions, and the documentation that refers to Lemuria.

Verify a clean build with fresh derived data, inspect the app bundle for
Lemuria resources, and run the full hosted suite.

## Risks

- Window assignment depends on defaults written by earlier releases.
  Migration mistakes would send worlds to unexpected windows.
- The spawn's output timing affects scripts and triggers. Buffering
  changes need high-volume and partial-line coverage.
- TextKit 2 can change layout and performance for long scrollback. Measure
  before adopting it.
- Moving the display styles to view-based cells changes their appearance.
  Review it against the current UI.
- The spike did not measure performance with many views and heavy
  traffic, and its lookups scan every window. It also did not move a real
  `RDAtlantisSpawn` between windows. See
  [what remains unproven](../Prototypes/LayoutSpike/LayoutPrototypePlan.md#answer).
