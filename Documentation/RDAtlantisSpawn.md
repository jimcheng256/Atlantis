# Spawn views

Atlantis creates one `RDAtlantisSpawn` for each main or secondary world view. Objective-C callers use `Worlds/RDAtlantisSpawn.h` to access the Swift class through Xcode’s generated header. The class preserves the Objective-C runtime name, initializer, selectors, and Lemuria `RDNestedViewDescriptor` conformance. Its `view()` returns the same hosting view for the life of the spawn. Call the spawn API on the AppKit main thread.

## Implementation

- `RDAtlantisSpawn.swift` registers the descriptor with Lemuria and forwards existing callers to the controller. It handles descriptor identity, child views, focus, and closing.
- `SpawnController.swift` owns the terminal and handles preferences, input submission, output filtering and timestamps, status, and terminal dimensions. It publishes status through `ObservableObject` for macOS 13.5 compatibility. Incoming output still goes directly to AppKit text storage through Lemuria’s buffered append API. [SpawnOutputPane.md](SpawnOutputPane.md) describes the planned output pane, and [SessionOwnershipModel.md](SessionOwnershipModel.md#candidate-extension-a-session-journal-with-spawn-views) a session journal that spawns would read as filtered projections.
- `SpawnView.swift` lays out the status bar and hosts the terminal through `NSViewRepresentable`. The AppKit status label preserves Cocoa attributes sent by scripts. Changing the bar’s position or visibility preserves the terminal’s SwiftUI identity.
- `SpawnTerminal.swift` creates the two AppKit editors and scroll views once. The controller restores Lemuria’s divider state after the host joins its window, using the same spawn path as before. Lemuria prepares and owns the drawing copies of the divider images.

## Editor call seams

| Area | Entry points and behavior |
| --- | --- |
| Input editing | The controller sets or inserts text with `stringIntoInput(_:)` and `stringInsertIntoInput(_:)` and reads the draft and selection with `stringFromInput()` and `stringFromInputSelection()`. Insertion replaces the active selection. AppKit selection ranges use UTF-16 offsets. |
| Input submission | `RDAtlantisTextInputView.insertNewline(_:)` sends attributed input through `textView:committedInput:` to the spawn. Shift-Return follows normal newline handling. The input view selects or clears the draft after submission according to `atlantis.text.retainOnCommit`. The controller applies the spawn prefix once and calls `RDAtlantisWorldInstance.handleLocalInput(_:on:)`. |
| Output rendering | The controller filters `RDScreenOmitLine`, handles timestamps and newlines, and sends attributed text to `RDTextView.appendString(_:)`. Preserve its buffering semantics when replacing it. `commit()` flushes pending text. `scrollbackData()` exposes the existing paragraph representation to logging, and `clearScrollback()` calls the editor’s clear operation. All scrollback lives in one text storage. The output uses non-contiguous layout, so a resize lays out only the text near the view. A line limit of 0 keeps all scrollback. Trimming removes whole lines and keeps a scrolled-back reader on the same text. |
| Search and selection | The output view handles `searchForString:` and `clearSearchString:` with the existing toolbar sender. The controller obtains the selected output text from the AppKit selection range. Preserve search highlighting, text attributes, copy behavior, and selection across appends and view updates. |
| Sizing and scrolling | `RDScrollView` and its scroller provide sticky autoscroll. The controller observes output viewport and split resize notifications and calculates rows and columns from the visible rect, font metrics, and text-container padding. The main spawn posts `RDAtlantisMainScreenDidChangeNotification` when those dimensions change. |
| Focus and styling | Lemuria calls `viewWasFocused()` and `viewWasUnfocused()` on the spawn. These set the AppKit first responder and show or hide the output tooltip as appropriate. The output requests tooltip permission via `shouldShowTooltipFor:`. The controller applies fonts, colors, paragraph style, link attributes, and scrollback limits. |

Keep editor identity stable during status updates and window moves. A future replacement can implement the corresponding input or output operations at the controller boundary. The spawn facade keeps the same entry points for scripts, events, toolbars, and Lemuria.

Each toolbar gets a Search item keyed by the ID of its requesting window.
The search controller handles Return through the AppKit control text-editing
delegate. Search and Clear use the selected spawn in the search field's
window. The output editor reads the query from that field and returns focus
to it. Other editing commands continue through AppKit.
Search and World Status constrain their views to the width from the nib.
AppKit chooses the toolbar height for each display mode up to the nib's
height. The Search and World Status items retain their controllers, and
the controllers retain the top-level views from their nibs. When the
window closes, its toolbar is detached from the window, then the views
are detached and their per-window cache entries are removed. The items
are not removed from the toolbar: toolbars are keyed by window UID, and
AppKit applies item changes to every live toolbar with the same
identifier, including one from an earlier window with that UID that has
not been released yet (#84). The customization palette
holds its own items.

Each world window owns its pending Rename Window sheet. The sheet stays
attached to that window, and opening Rename Window elsewhere leaves the
first draft in place. Closing the parent cancels the sheet. Rename applies
only while Lemuria still registers the original window for its UID.

World shutdown removes its Notepad through Lemuria before tearing down
the spawns. The Notepad saves its current text to the world's preferences,
and shutdown writes those preferences to disk for persistent worlds.
This applies to both docked and detached Notepads.

## Former Interface Builder wiring

`SpawnView.xib` was removed from the app target. The following table maps its previous owner outlets and cross-editor connections to their current implementations.

| Former outlet or connection | Current implementation |
| --- | --- |
| `contentView`, `splitPlaceholder` | `NSHostingView<SpawnView>` and the programmatically constructed `RBSplitView`. Pane order is output, then input. |
| `inputView`, `outputView` | `SpawnTerminal.inputView` and `outputView`, installed as scroll view document views. |
| `timerField`, `statusField`, `statusBar`, `sslImage` | SwiftUI status bar using `SpawnStatus`, with an AppKit label for attributed status messages. |
| Input `passInputsTo` → output | `RDSpawnSetEditorRouting` wires the legacy outlet ivar in code. The input forwards page scrolling and scroll-to-start/end commands. |
| Output `_rdRedirectFocusOnKeyTo` → input | The same bridge wires the legacy outlet ivar. Typing, pasting, or submitting from the read-only output can redirect focus to input. |
| Input delegate and output tooltip delegate → spawn | The controller assigns both during setup and clears the delegates and keyboard routes when closing. |

The bridge scopes both legacy outlet keys to `RDAtlantisSpawnInterop.m`. Replacing an editor is an opportunity to replace the corresponding KVC connection with an explicit command or callback.

## Dock activity badge

Lemuria tracks spawns with unread activity and posts notifications when a spawn gains or clears that activity. The main controller updates the Dock menu and sets the application’s `NSDockTile.badgeLabel` to the number of active spawns when the badge preferences allow it. With no activity or when the preferences hide the badge, the controller clears the label.

## Spawn list

In the source and outline display styles, Lemuria shows the spawn list as a sidebar in an `RBSplitView`. Each window saves the sidebar in two defaults keys: `lemuria.outlineView.width.<window>` holds the last visible width, and `RBSplitView V <window>` holds the split state, where a negative first size means collapsed. Lemuria keeps a visible sidebar at least `RDNestedViewListMinimumWidth` (120 points) wide. A drag either stops there or collapses the sidebar completely. Saved widths below the minimum restore at `RDNestedViewListDefaultWidth` (200 points), and expanding a collapsed sidebar restores at least the minimum.

**Window → Hide/Show Spawn List** (Control-Command-S) toggles the sidebar of the key window. It calls `-[RDAtlantisMainController toggleSpawnListInWindow:]`, which the **Window: Show/Hide Spawn List** event action also uses. Before this menu item existed, a collapsed sidebar could only be reopened from a configured event or by dragging an invisible 1-point divider.

## Tests

Run the hosted XCTest suite with **Product → Test** in the shared Atlantis scheme or use the command below from the repository root. The sibling Lemuria checkout is required.

```sh
xcodebuild -project Atlantis.xcodeproj -scheme Atlantis -configuration Debug \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

The controller extraction was checked with the XIB in place using the existing tests and a new timestamp and attribute preservation test. The SwiftUI tests cover the host layout and status message, Objective-C selectors, input submission and editor command routing, output filtering and selection, saved divider proportions, and draft, selection, and scrollback preservation across status updates and a window move.

The Toolbar Search tests open two Lemuria windows with separate spawns.
They verify that each toolbar gets its own Search item and view, and that
Search and Clear affect only the selected spawn in the field's window
when the other spawn has focus.
The reopen tests close and reopen windows under one UID. They check that
a closed window's toolbar is released, and that closing still works and
keeps a customized item while the earlier toolbars are alive.

The scrollback tests set a line limit and check that trimming removes whole lines, including lines with non-ASCII text, and that a scrolled-back reader stays on the same line across a trim of 20,000 lines. They also check that clearing resets the line count and that repeating a search after clearing starts from the beginning.

The capture test sends world output through `handleOutput:` with a configured spawn pattern. Lemuria adds a placeholder for the world's path, and the test checks that the new capture spawn receives only matching lines. Lemuria's tab collections must keep `indexOfObject:` results as `NSUInteger`. If the result is truncated to `int`, the placeholder's `NSNotFound` passes the guard as `-1` and throws while the app handles world output.

`SpawnListSidebarTests` hosts each sidebar style in an `RDNestedViewWindow` under a unique window name and removes its defaults afterward. The tests seed narrow and collapsed saved states, drag the sidebar narrower, and toggle it through the Window menu path. `testSidebarDrawsAboveContentPane` renders the whole view and checks that the list and its bottom bar are not covered by the content pane's gray fill. `WorldCollectionTests` builds the World menu with an unnamed world. A saved world without a name used to crash launch with a nil menu title.


The Dock badge shows the exact number of active views through 99 and displays `99+` for higher counts.

The hosted Dock badge test marks a background spawn as active, confirms repeated activity counts the spawn once, and verifies that clearing its activity removes it from the badge count.

## Copy or Move to Spawn destinations

An event action with no configured destination skips routing and leaves
any routing attributes from other actions intact. Atlantis presents a
modal explanation at most once per launch. A saved empty string still
routes to the world's base spawn path.
