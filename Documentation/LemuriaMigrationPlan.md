# Lemuria migration plan

This plan replaces the sibling Lemuria framework with Atlantis-owned code
built on AppKit APIs available at the macOS 13.5 deployment target. It
covers the nested window and view system, the spawn output editor, the
split views, and the Event Editor's chained list. Lemuria, its vendored
PSMTabBarControl and RBSplitView, and the `../Lemuria` project reference
are removed at the end.

## Status as of 2026-11-29

| Increment | Status | Verification |
| --- | --- | --- |
| 0. Characterization baseline | Not started | |
| 1. Spawn split view | Not started | |
| 2. Spawn output editor | Not started | |
| 3. Event Editor chained list | Not started | |
| 4. Nested view model | Not started | |
| 5. Display styles and windows | Not started | |
| 6. Remove Lemuria | Not started | |

This assessment is based on source inspection of both repositories. No
prototype has been built yet.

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
| `RDNestedSourceView`, `RDNestedOutlineView`, `RDOutlineView`, `RDSourceListCell` | An `NSSplitViewController` sidebar with a view-based, source-list `NSOutlineView`. Activity counts use a badge in the cell view. |
| `RDNestedTabBarView`, PSMTabBarControl | `NSTabViewController`, or native window tabbing. See the decision below. |
| `RDNestedTabView`, `RDTabViewItem` | `NSTabView` with no tabs, or the content side of `NSTabViewController`. |
| `RSGradientSquareButton` sidebar bar | A standard bottom bar using `NSButton` with an accessory or small-square bezel. |
| `NSApplicationWindowAtPoint` | `NSWindow.windowNumber(at:belowWindowWithWindowNumber:)` and `NSApp.window(withWindowNumber:)`. |
| View drag with `dragImage:at:offset:…` and `draggedImage:endedAt:` | `NSDraggingSession` and `NSDraggingSource`. This removes the `sleep(1)` workaround for same-window drops. |
| Link cursor rects in `RDTextView` | Built-in `NSTextView` link handling with `linkTextAttributes`. |
| `searchForString:` and `clearSearchString:` | `NSTextFinder` with `usesFindBar`. |
| Floating timestamp and tooltip panel | `addToolTip(_:owner:userData:)` and `view(_:stringForToolTip:point:userData:)`. |
| `RDLayoutManager` | No replacement. It only flushes `RDTextView`'s pending buffer before layout queries. |
| Manual frame persistence in `lemuria.windowPos.*` and `lemuria.windowSize.*` | `setFrameAutosaveName(_:)`, with a one-time migration of saved frames. |

## Behavior to reimplement

These behaviors have no AppKit equivalent. Characterize each one before
replacing it.

1. **Nested view model.** `RDNestedViewManager` and `RDNestedViewCache`
   provide:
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
`NSOutlineView`, and the tabbed style with `NSTabViewController`. Consider
native window tabbing separately, for example for the scattered behavior,
after increment 5.

Confirm this decision before starting increment 5.

## Compatibility constraints

- Keep `RDNestedViewDescriptor`'s selectors and `RDAtlantisSpawn`'s
  Objective-C interface. Scripts, events, and toolbars resolve views by
  path and UID.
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

Add an Atlantis `NSTextView` subclass and scroll-view logic that implement
behaviors 2 through 6. Use `NSTextFinder`, native link cursors, and native
tooltip ownership. Remove the dependency on `RDLayoutManager`. Decide
whether the editor stays on TextKit 1, and record the reason here.
Update `RDAtlantisSpawn.md`.

Verify the output tests, the ANSI and Truecolor suites, logging through
`scrollbackData()`, and a manual check with high-volume output.

### 3. Event Editor chained list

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

### 4. Nested view model

The [layout prototype plan](../Prototypes/LayoutSpike/LayoutPrototypePlan.md) specifies the
current behavior in detail and builds a standalone prototype of
increments 4 and 5. Use its findings before starting this increment.

Port the manager, cache, placeholder, and descriptor protocol to Swift in
Atlantis. Keep the Objective-C runtime names and selectors. The model
should own hierarchy, assignment, persistence, activity, and focus, and
should not import AppKit view classes. Lemuria's display views temporarily
adapt to the new model, or the model is introduced with the display views
in increment 5 if adaptation is impractical.

Verify the increment 0 model tests against the new model.

### 5. Display styles and windows

Implement the window controller and the three display styles with the
native controllers listed above. Replace the view drag with
`NSDraggingSession`. Use frame autosave names with a one-time migration of
saved frames. Update `WindowingPreferences.swift`.

Verify the full hosted suite. Manually check each style in light and dark
appearance, view drag between windows, close confirmation, window title
renaming, and relaunch restoration.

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
