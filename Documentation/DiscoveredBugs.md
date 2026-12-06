# Discovered Atlantis bugs

## Move outbound punctuation rewriting into a dedicated filter

**Future improvement.** `RDAtlantisWorldInstance.processInputString:onSpawn:`
currently rewrites ellipses before command and alias handling, then rewrites
dashes and smart quotes if the world's output encoding cannot represent
the text headed to the server.

Extract those rules into a dedicated outbound filter class. Preserve both
call points, the order relative to existing output filters, and the warning
and silent-conversion preference for text that remains unrepresentable.
Preserve the bytes sent to the server and the text shown in local echo.

GitHub issue: [#61](https://github.com/jimcheng256/Atlantis/issues/61)

## MUSH Text Editor loses startup objects and reads ivars after deallocation

At `e2d3261`, `MUSHTextEditor.init` clears its font, ruler, and layout manager
ivars after nib loading has invoked `awakeFromNib` and allocated or retained
those objects. The first open installs a second ruler and layout manager.
A hosted probe verified that the detached originals survived autorelease
pool drainage. The initial font reference is also lost, and the final font
reference has no release in the destructor.

The destructor calls `[super dealloc]` before reading its world, layout
manager, and ruler ivars. Clang's Objective-C ownership checker reports the
first read after deallocation. The hosted AddressSanitizer probe passed open,
conversion, and close/reopen cycles while retaining the shared controller.
Final controller destruction still requires a runtime probe.

The editor retains its selected world through window close and world removal.
Reopening for another world releases the previous reference. Preserve the
current draft behavior while repairing ownership. See the
[evidence and proposed repair plan](WarningResolutionHandoff.md#mush-text-editor-ownership-review).

**Fixed in [batch 175](WarningResolutionArchive.md#batch-175-mush-text-editor-ownership)**
under the reduced plan. `init` keeps the objects `awakeFromNib` creates,
`dealloc` releases the font and calls `[super dealloc]` last, and the nib
loader keeps balanced top-level objects. The hosted weak-reference test
failed on the old code and passes after the fix. The static analyzer no
longer reports the destructor read. The retained world is unchanged. A
remaining text system leak is logged
[separately](#mush-editor-text-system-outlives-a-disposable-editor).

## MUSH editor text system outlives a disposable editor

GitHub issue: [#66](https://github.com/jimcheng256/Atlantis/issues/66),
the lifecycle hardening umbrella

`MUSHTextEditor setupForWorld:` replaces the nib's layout manager with an
`RDMonospaceLayoutManager` through `replaceLayoutManager:`. After
[batch 175](WarningResolutionArchive.md#batch-175-mush-text-editor-ownership),
a disposable editor releases its controller, window and ruler. Its text
view, text storage, text container and layout manager stay alive after the
autorelease pool drains. They most likely keep each other alive after the
replacement, because the text view no longer owns the text system. The app
creates one shared editor that lives until quit, so this leaks only in
tests and has no user-visible effect. It is deferred under the
[triage rule](WarningResolutionWorkplan.md#review-and-verification-rules).
`testMUSHTextEditorKeepsStartupObjectsAndReleasesThem` marks the layout
manager check as a strict expected failure, so it reports when the leak
is fixed.

## MUSH editor cursor rebuild leaks its copied image

`RDMUSHTextView.recolorCursor` copies the I-beam cursor image and passes it
to a newly allocated cursor. Its local image release is commented out.
Clang's retain-count checker reports the outstanding allocation reference.
Cursor replacement and view destruction release the cursor, leaving the
image's extra reference outstanding. The
[repair plan](WarningResolutionHandoff.md#proposed-mush-editor-repair-plan)
calls for a separate repair and allocation tracking across repeated rebuilds.

**Fixed in [batch 175](WarningResolutionArchive.md#batch-175-mush-text-editor-ownership).**
`recolorCursor` releases the copied image after creating the cursor. The
static analyzer no longer reports the leak. Under the reduced plan,
allocation tracking across rebuilds was skipped.

## Relative log paths create directories at the filesystem root

The [Open Specific Logfile action](../Event%20System/Actions/Action-OpenLog.m)
accepts a path after variable expansion. [RDLogType](../Log%20System/RDLogType.m)
keeps a relative filename relative when standardizing it. Its parent
directory loop starts at `/`, so the directory creation and the
subsequent file open use different bases.

A Foundation probe using the production directory loop and a recording
file manager showed that `Logs/session.txt` attempts to create `/Logs`
and then opens `Logs/session.txt` relative to the process working
directory. An absolute filename uses the same base for both operations.
The probe made no filesystem changes. Its source and output are in
`/tmp/atlantis-directory-review.EO1son`.

The logger now resolves relative paths under the active profile's
log directory before creating parents or opening files. Absolute and
home-relative paths can select another destination. The hosted tests
cover relative file creation, explicit overrides, and a relative
path that would escape the default directory.

## Save-panel logs refuse symlinked files and narrow permissions

GitHub issue: [#70](https://github.com/jimcheng256/Atlantis/issues/70)

**Deferred fix-up to `61e7163`** (fix(logging): replace log files
atomically). Found while reviewing increment 3. The bug causes no crash
or data loss.

[RDLogOpener](../Log%20System/RDLogOpener.m) reads the chosen file's
attributes with `attributesOfItemAtPath:error:`, which does not follow
a final symlink, and rejects anything that is not a regular file.
[RDLogType](../Log%20System/RDLogType.m) also opens the destination
with `O_NOFOLLOW`. When the save panel's chosen name is a symlink to a
log, the user gets an invalid-file-name error. Before `61e7163`, the
opener followed the link and offered Replace or Append. Logs opened by
event actions still follow symlinks, so the two paths now disagree.

The same commit narrows permissions. `mkstemp` creates the staging
file with mode 0600, so a log created or replaced through the save
panel is readable only by its owner. Before, a new log got the default
mode after umask (normally 0644), and a replaced log kept its original
mode. Replace also drops the old file's extended attributes.

Agreed approach:

- Resolve the chosen path once in `RDLogOpener`, before the attribute
  snapshot, with `realpath(3)`. Use the resolved target for the
  snapshot, the Replace, Append, or Create decision, and the open.
  `RDLogType` needs no change for this. Its staging file, rename,
  `O_NOFOLLOW` opens, and device and inode checks then apply to the
  real file and keep the commit's atomicity. A link repointed after
  resolution fails the identity checks with `ESTALE`.
- Leave the symlink itself untouched, so it still points at the
  replaced log.
- Refuse a dangling symlink with a clear error instead of creating its
  target, which may be in a folder the user did not choose.
- Keep remembering the folder the user picked, not the target's folder,
  for `atlantis.logsave.directory`.
- `fchmod` the staging file before the rename: the original file's
  mode on Replace, and `0666 & ~umask` on Create. Decide whether to copy
  extended attributes on Replace.
- Report the target folder's write permission failure clearly, since
  staging now happens beside the target.

Open decision: which path the logger reports. Passing the resolved path
is the smallest change, but status messages then name the target and
the HTML log's companion stylesheet is named after and placed beside
the target. Keeping the picked name needs separate display and open
paths in `RDLogType`.

Add hosted tests with disposable files for Replace and Append through a
symlink (the link survives and the target holds the new content), a
dangling link, a link repointed between the snapshot and the rename,
and the resulting file modes for Create and Replace.

## Investigate unchecked indexes in editors and edit-grab

GitHub issue: [#71](https://github.com/jimcheng256/Atlantis/issues/71)

**To revisit.** Reviewing increments 1–3 found these accesses without a
full range check. All of them predate the warning branch, and no
crash from them has been seen. For each one, first find out whether a
user-reachable path in the running app can produce the failing state.
Fix the ones that can, and record why the others cannot.

Table data sources and selection handlers:

- [WorldHighlightEditor](../Preferences/World/WorldHighlightEditor.m)
  reads `_rdHighlights` by row in its data source
  (`tableView:objectValueForTableColumn:row:` and
  `tableView:setObjectValue:forTableColumn:row:`). Its selection
  handlers (`tableViewSelectionDidChange:`, `controlTextDidEndEditing:`,
  `toggleForeground:`, `toggleBackground:`, `changePatternType:`, and
  `changeColor:`) check only `row != -1`. `removeHighlight:` is fully
  guarded.
- [WorldUserconfEditor](../Preferences/World/WorldUserconfEditor.m)
  reads `_rdUserConfKeys` by row in the same two data source methods.
  The add and delete buttons are safe.
- [RDLogCloser](../Log%20System/RDLogCloser.m) reads `_rdLogfiles` by
  row in its log list data source.

These fail only if the backing array changes without a `reloadData`,
or if a stale selection survives a refresh. Check whether editor
refresh, world or character replacement, preference reloads, or
another window can replace or shorten these arrays while the table
is visible. Also check whether a log can close while the Close Log
sheet is open, for example from a disconnect, an event action, or a
script. Related refresh entries in this file: World Info, World
Variables, and Spawns refresh.

Nib lookup:

- [EventEditor](../Event%20Configuration%20Kit/EventEditor.m)
  `awakeFromNib` passes the result of
  `indexOfTabViewItemWithIdentifier:@"eventConds"` straight to
  `tabViewItemAtIndex:`. A nib without that tab would make it
  `NSNotFound` and raise an exception. Confirm that every nib which
  loads `EventEditor` has the tab, and decide whether a guard is
  needed.

Server input:

- [RDAtlantisWorldInstance](../Worlds/RDAtlantisWorldInstance.m)
  edit-grab and fugue-edit build
  `NSMakeRange(patternLength, [compareString length] - patternLength - 1)`.
  A line exactly as long as the grab prefix, without a trailing newline,
  underflows the length, and `substringWithRange:` raises an exception.
  This is the only item reachable from the server. Check whether these
  patterns ever see a line without its newline, for example a prompt
  fragment, a holdover block, or MCP-filtered input. Check whether the
  begins-with match can succeed on a line no longer than the prefix.

## Events and Aliases can keep editing a replaced collection

When preferences supplied a replacement collection to an open tab,
the tab adopted it for saving while its embedded editor still displayed
the old collection. An edit changed the old row and was lost on save.
The tabs now give the editor the replacement collection. The hosted
`WorldDefaultsTests.testEventAndAliasTabsEditTheReplacementCollection`
checks the row, action details, and saved edit in both tabs.

## World Info refresh can discard unsaved edits

GitHub issue: [#73](https://github.com/jimcheng256/Atlantis/issues/73)

The [World Info editor](../Preferences/World/WorldInfoEditor.m) reloads
its website and description from preferences on every world update.
It saves the fields in `finalCommit`. An unrelated update can arrive
between editing and commit, replacing both drafts with their saved
values. Successful connections update the world connection statistics
through this notification path.

A hosted probe at `88b5d66` set both drafts in the real World Info tab
and changed the connection count through the preferences API. Both
fields reverted immediately. The probe patch and smoke capture are in
`/tmp/atlantis-batch148-info-probe.7JJQnZ`.

A second hosted probe kept the Info tab open and ran the same action
used by **World → Reconnect** against a local TCP server. Both drafts
reverted when the connection completed. The Address Book's Connect
button commits the editor before connecting. No normal UI path was
found for another editor to change the same saved website or description
while this tab holds a draft. The live probe patch and capture are in
`/tmp/atlantis-batch148-live-reconnect.qFtQDK`.

A third hosted probe ran **Toggle Status Bar Visibility** for the
world's main spawn with the Info tab visible. The status preference
write immediately reverted both drafts without a connection change.
Telnet encoding negotiation, world preference scripts, and actions that
save world variables or configured spawn prefixes also use the same
notification path. The status probe source and capture are in
`/tmp/atlantis-batch148-status-notification.qYJ9Lj`.

The hosted tests `testLiveReconnectDiscardsWorldInfoDraft` and
`testStatusBarToggleDiscardsWorldInfoDraft` characterize both paths
until the draft-preservation fix is ready.

## World Variables can restore removed preferences

Resolved in [batch 160](WarningResolutionArchive.md#batch-160-adopt-external-removals).
The [World Variables editor](../Preferences/World/WorldUserconfEditor.m)
refreshes its cached rows only when `atlantis.userconf` is present. If
the preference is removed while the editor is open, the tab keeps
showing the old rows and writes them back at its final commit. The
world scripting API exposes
[`removePreference`](../Scripting/World.pm), which uses the same
preference removal method.

A hosted probe at `325852b` removed the preference through that method,
verified the stale row remained visible, and closed the editor. The old
dictionary returned. The probe patch and smoke capture are in
`/tmp/atlantis-batch149-variable-probe.EbAgmj`.
The tab now clears its rows when the dictionary it loaded is removed. A
world that never had variables keeps the ones being added through
unrelated updates. Edits in the tab are lost on removal, as they already
are when another writer changes the dictionary; see
[World Variables refresh can discard unsaved edits](#world-variables-refresh-can-discard-unsaved-edits).
`testWorldVariablesAdoptsAnExternalRemoval` and
`testWorldVariablesKeepsFirstVariablesThroughAnUnrelatedUpdate` check
both cases.

## Opening Spawn preferences can reset status bar visibility

Resolved in [batch 157](WarningResolutionArchive.md#batch-157-spawns-loader).
The [World Spawn editor](../Preferences/World/WorldSpawnEditor.m)
loads the main spawn's saved settings only when the child-spawn
dictionary exists. It loads child records without copying their saved
status bar setting. The editor's records default to visible, and its
final commit writes those values back without requiring an edit.

A hosted probe at `be6f894` opened and closed Spawn preferences without
editing. A world with no child-spawn dictionary lost its hidden main
status bar setting. In a world with a child record, the hidden main
status bar was preserved and the child's setting was reset to visible.
The probe patch and smoke capture are in
`/tmp/atlantis-batch151-spawn-status-probe.QzFa9B`.
The editor now loads the main spawn's settings whether or not the
dictionary exists and copies each child's status bar.
`testOpeningSpawnEditorKeepsHiddenStatusBars` checks both cases.

## World configuration tabs write stale snapshots

GitHub issue: [#72](https://github.com/jimcheng256/Atlantis/issues/72)

The sections that follow share one cause with
[World Info refresh can discard unsaved edits](#world-info-refresh-can-discard-unsaved-edits),
[World Variables can restore removed preferences](#world-variables-can-restore-removed-preferences),
[Opening Spawn preferences can reset status bar visibility](#opening-spawn-preferences-can-reset-status-bar-visibility)
and [Restore saved codepages with high-bit IDs](#restore-saved-codepages-with-high-bit-ids).
Each [world configuration tab](../Preferences/World/WorldConfigurationTab.m)
copies preferences into its controls or a private model and writes
every field back in `finalCommit`, whether or not the user edited it.
[`commitAll`](../Preferences/World/WorldConfigurationEditor.m) commits
every tab, including tabs that were never shown, and leaving a tab
commits it without a sync update.
[World preferences](../Worlds/RDAtlantisWorldPreferences.m) post
updates that name only the characters touched, not the keys. A tab
therefore cannot distinguish the user's edits, other writers' changes,
and values its controls cannot represent. Tabs that refresh on every
update lose drafts. Tabs that ignore an update write stale values back.

Other writers include connection statistics, the status bar toggle,
spawn prefixes, telnet encoding negotiation, Set Variable, and the
script bridge's `setPreference` and `removePreference`. The Address
Book and the global World Defaults pane each hold long-lived editors
and commit them without user edits, which spreads the overwrite to
worlds and defaults nobody opened.

A source review and hosted probes at `2d4a5d7` checked the other
editors that load from nibs. The Highlights tab writes each edit
immediately and treats a missing list as empty, so an external removal
stayed removed. The Swift General, Network and Windowing panes write
each change to `UserDefaults`. Event action and condition editors write
into their own model objects and do not copy the store. Hotkeys and
Toolbar edit their collections in place. Only the world configuration
tabs were found to keep stale copies.

Commit `41f080f` adds hosted tests that record each behavior below
until it is fixed. The probe sources and captures are under
`~/Developer/atlantis-captures/2026-12-05-prefs-stale-writes`, whose
README describes each run.

## Address Book focus loss overwrites every world

GitHub issue: [#72](https://github.com/jimcheng256/Atlantis/issues/72), the stale snapshot umbrella

The [Address Book](../Worlds/AddressBook.m) is created when worlds
load at launch. It builds a configuration editor for every world and
character and keeps them until the world collection is replaced. When
its window resigns key, `windowLostFocus:` commits the editor of every
world and saves dirty worlds. Each editor writes its launch-time
snapshot back, including the Spawns and Formatting values described in
[Opening Spawn preferences can reset status bar visibility](#opening-spawn-preferences-can-reset-status-bar-visibility)
and [Restore saved codepages with high-bit IDs](#restore-saved-codepages-with-high-bit-ids).

A hosted probe at `2d4a5d7` loaded three worlds. Two had hidden main
status bars and UTF-16BE encodings. The third hid its status bar after
the editors were built, as a runtime toggle would. One resign-key event
made all three status bars visible and reset both encodings to
autodetect, including in a world that was never selected.
Batches 156 and 157 fixed the encoding and status bar resets.
`AddressBookTests.testFocusLossCommitKeepsStatusBarsAndEncodings` checks
that all three worlds keep both.

With `atlantis.startup.openBook` set and no world connected at launch,
Atlantis opens the Address Book itself. The first click into another
window then runs this commit. `setPreference:forKey:withCharacter:`
also marks the world dirty on every call, even when the value does not
change, so the commit can rewrite every world archive. The archive
rewrite is inferred from the source and was not probed.

## World Defaults commits reset global status bar and codepage

The global World Defaults pane uses the same Formatting and Spawns tabs
for the global world. The Preferences window commits the previous pane
on each pane switch and every pane when it closes. A hosted probe set
the global main status bar to hidden, set the global encoding to UTF-16BE
and removed the global spawn dictionary. One global `commitAll` made
the status bar visible and set the encoding to autodetect. Batch 156
fixed the encoding reset and batch 157 the status bar reset.
`WorldDefaultsTests.testGlobalDefaultsCommitKeepsStatusBarAndHighBitCodepage`
checks that both survive.

Connection setup reads the encoding through the character, the world
and then the global world, so before batch 156 worlds without their own
encoding lost the global codepage. Batch 154 found that the main view settings do not
reach worlds this way. `configForSpawn:` in the
[world instance](../Worlds/RDAtlantisWorldInstance.m) reads the main
spawn's status bar, weight, line limit and activity from the world or
character only, without the global fallback. The global reset changes
what the global Spawns tab shows and saves, not how worlds behave. An
earlier version of this entry said the global values were fallbacks for
every world. That holds for the encoding but not for the status bar.

## World Main and Formatting refresh can discard unsaved edits

GitHub issue: [#73](https://github.com/jimcheng256/Atlantis/issues/73)

The [World Main](../Preferences/World/WorldMainEditor.m) and
[World Formatting](../Preferences/World/WorldFormattingEditor.m) tabs
reload every control on each world update, as
[World Info](#world-info-refresh-can-discard-unsaved-edits) does. A
hosted probe changed the Main host and port and then updated the
connection count. Both fields reverted, and closing the editor saved the
old values. A Formatting probe changed the codepage and indent and then
wrote the status bar preference. Both controls reverted.
`testMainTabDiscardsDraftOnConnectionStatsUpdate` and
`testFormattingTabDiscardsDraftOnUnrelatedUpdate` record this.

## Spawns refresh discards edits and replaces records

GitHub issue: [#73](https://github.com/jimcheng256/Atlantis/issues/73)

When a spawn dictionary exists, the
[World Spawn editor](../Preferences/World/WorldSpawnEditor.m) rebuilds
its whole record tree on any update for its character. A hosted probe
changed a child's weight in the editor model and then updated the
connection count. The tree held a new record with the saved weight,
and closing the editor saved the old weight. Any reference to the
previous record, such as the selected row, no longer belongs to the
model. `testSpawnEditorDiscardsDraftAndReplacesRecordsOnUnrelatedUpdate`
records this.

## Spawns can undo runtime status bar toggles

Resolved in [batch 157](WarningResolutionArchive.md#batch-157-spawns-loader).
`hideStatusBar:forSpawnPath:` in the
[world instance](../Worlds/RDAtlantisWorldInstance.m) saves the main
spawn's setting or replaces the spawn dictionary with an updated child
record. An open Spawns tab then writes its own values back at commit.
Hosted probes hid the main status bar of a world without child spawns
and the status bar of a child spawn. Closing the editor made each
visible again. The toggle's update now reaches the open Spawns tab with
the saved values.
`ApplicationSmokeTests.testSpawnEditorKeepsMainStatusBarToggle` and
`testSpawnEditorKeepsChildStatusBarToggle` check both cases.

## World Variables refresh can discard unsaved edits

GitHub issue: [#73](https://github.com/jimcheng256/Atlantis/issues/73)

[World Variables](../Preferences/World/WorldUserconfEditor.m) replaces
its rows whenever `atlantis.userconf` is updated. Set Variable and the
script bridge replace the whole dictionary when they save a variable.
A hosted probe edited a value in the tab and then saved a new variable
through the same preference call. The edited value reverted, and
closing the editor saved the old value with the new variable. This is
the opposite case of
[World Variables can restore removed preferences](#world-variables-can-restore-removed-preferences).
`testWorldVariablesDiscardsDraftWhenVariablesAreSavedElsewhere` records
this.

## Info tab switch can save the old description

Resolved in [batch 159](WarningResolutionArchive.md#batch-159-tab-switch-commits).
Selecting another configuration tab commits the
[World Info editor](../Preferences/World/WorldInfoEditor.m) without a
sync update. `finalCommit` reads the description from the text view's
`textStorage`, which returns the live backing string. When the website
also changed, its save posts an update. Info then reloads the saved
description into that string before saving the description, so the
draft is lost. A hosted probe confirmed that the description draft
survives when only the description changed. The draft is lost when the
website changed too.
The configuration editor now commits the outgoing tab inside a sync
update, and the Info tab reads its website, description and icon before
saving any of them. `testInfoTabSwitchSavesEveryChangedField` and
`testInfoCommitOutsideASyncUpdateSavesEveryChangedField` check both
paths, including a changed icon.

## Events and Aliases can restore removed collections

Resolved in [batch 160](WarningResolutionArchive.md#batch-160-adopt-external-removals).
The [World Events](../Preferences/World/WorldEventEditor.m) and
[World Aliases](../Preferences/World/WorldAliasEditor.m) tabs ignore an
update that removes their collection. At commit they save the
collection they still hold. A hosted probe removed each collection
through the preference removal method used by the script bridge.
Closing the editor restored the same collection object.
Each tab now switches to an empty collection when the collection it
loaded is removed, so a removal wins over edits in the tab. A world that
never had a collection keeps the one being built through unrelated
updates. `testEventAndAliasTabsAdoptExternalRemovals` and
`testEventAndAliasTabsKeepFirstCollectionsThroughAnUnrelatedUpdate`
check both cases.

## Untouched commits rewrite other saved preferences

GitHub issue: [#72](https://github.com/jimcheng256/Atlantis/issues/72), the stale snapshot umbrella

Batch 154 filled a world, a character and the global world with
non-default values for every key the configuration tabs write. It then
committed the world, character and global editors without edits and
compared every stored key. The fixture avoided the high-bit codepage,
the child status bar and the main spawn without a spawn dictionary,
which have their own tests, except for the character case below.
`WorldDefaultsTests.testUntouchedWorldAndCharacterCommitsRewriteSavedPreferences`
and `testUntouchedGlobalCommitAddsDisplayedDefaults` record the
differences, updated for the fixes since. Values that compare equal but archive
differently, such as a Swift array saved back as an `NSArray`, are
ignored. Captures are under
`~/Developer/atlantis-captures/2026-12-05-batch154-roundtrip`.

The Address Book and World Defaults commits described above repeat
each of these rewrites without user edits. The sections below describe
the findings that change behavior. The other differences write values
that match what the runtime already uses when the key is absent:

- A character editor writes `false` for autoconnect and auto-open.
  Characters do not inherit the world's settings for these.
- A character editor writes an empty spawn dictionary. The world
  instance merges global, world and character spawns, so the empty
  dictionary adds nothing.
- A character editor without a character spawn dictionary writes the
  main spawn defaults. When the character has no saved main view
  values, these match the runtime defaults.
- The global editor writes its displayed background, foreground and
  selection colors, bold-as-intense and timestamps when the global world
  has none. The foreground matches the runtime default. The others were
  not traced.

## Spawns loses main view settings without a spawn dictionary

Resolved in [batch 157](WarningResolutionArchive.md#batch-157-spawns-loader).
The [World Spawn editor](../Preferences/World/WorldSpawnEditor.m)
skips the main spawn's saved weight, activity and line limit, as well
as the status bar, when the world or character has no spawn dictionary.
It then saves its defaults. See
[Opening Spawn preferences can reset status bar visibility](#opening-spawn-preferences-can-reset-status-bar-visibility).
Characters rarely have their own spawn dictionary. Hiding the status bar
in a character's window saves the setting for that character, and
batch 154 found that an untouched character editor commit made it
visible again and reset the character's line limit from 300 to 0, the
default. The global editor reset the global weight from 2 to 1 and the
line limit from 1000 to 0. The round-trip tests now check that these values survive.

## World Formatting never restores the RhostMUSH setting

GitHub issue: [#74](https://github.com/jimcheng256/Atlantis/issues/74)

The [World Formatting editor](../Preferences/World/WorldFormattingEditor.m)
saves `atlantis.world.rhost` from its checkbox but never loads the saved
value into it. The checkbox keeps its nib state, which is off. Batch 154
saved the setting as on, and an untouched commit saved it as off.
[`/grab`](../Command%20System/GrabCommand.m) and
[`/grabname`](../Command%20System/GrabNameCommand.m) read this setting to
format their output for RhostMUSH. Because the Address Book builds
editors at launch and commits them when it loses focus, the setting
usually does not survive a restart. The save and the missing load are
both present in `d889c18`, the 2016 import.

## Spawns saves implied parent folders as spawn records

GitHub issue: [#75](https://github.com/jimcheng256/Atlantis/issues/75)

When a saved spawn path such as `Folder:Leaf` has no record for
`Folder`, the [World Spawn editor](../Preferences/World/WorldSpawnEditor.m)
creates a placeholder for the parent and saves it as a spawn record
with default settings. Batch 154 found a new `Folder` record with weight
1, default activity, a line limit of 0 and no prefix after an
untouched commit. The runtime effect of the extra record was not traced.

## Character editors copy inherited keepalive into the character

GitHub issue: [#76](https://github.com/jimcheng256/Atlantis/issues/76)

The [World Main editor](../Preferences/World/WorldMainEditor.m) shows
the world's keepalive setting for a character but saves it for the
character. The telnet filter reads keepalive through the character, the
world and then the global world. After an untouched character commit,
the character keeps the world's current value. A later change to the
world's keepalive no longer reaches that character. Batch 154 found
the world's value 2 saved for the character.

## Rebuilding the Address Book can crash on a world without a UUID

Resolved in [batch 158](WarningResolutionArchive.md#batch-158-address-book-rebuild).
`setWorldCollection:` in the [Address Book](../Worlds/AddressBook.m)
releases its records and then asks each world for its UUID. If a world
has none, [`uuidForCharacter:`](../Worlds/RDAtlantisWorldPreferences.m)
creates and saves one, which posts a world update. The Address Book's
`worldChanged:` then calls `rowForItem:` while the outline still holds
the released records. A hosted probe at `2d4a5d7` crashed with
`EXC_BAD_ACCESS` in `-[AddressBook reloadKeepingSelection]` when its
fixture worlds had no UUID. Archived worlds create a UUID when they
load, so ordinary launches are less likely to reach this. The Address
Book now reloads the outline as soon as it releases its records.
`AddressBookTests.testRebuildingWithAWorldWithoutAUUIDKeepsTheOutlineValid`
selects a row and rebuilds with a world that has no UUID. Against the
old code it crashed the test host with the same stack. Reading a UUID
can still write a preference, which the
[preference state plan](PreferenceStatePlan.md) addresses.

## Action Picker can update an event removed while its sheet is open

The legacy Action Picker stored an unretained event pointer for its
completion callback. A hosted probe
opened the sheet through the Toolbar Events delegate, removed the event
from its collection, and confirmed an action. The callback added the
action to the removed event. The probe held a strong reference to that
event to test the stale update without dereferencing freed memory.
The probe and log are in `/tmp/atlantis-batch144-picker-probe.0L2gXT`.

The probe invoked the legacy sheet method directly and removed the event
programmatically. The current
[Event Editor](../Event%20Configuration%20Kit/EventEditor.m) wires its
Add Action and Add Condition controls to menus that apply selections
directly to the current event. The
[batch 163 probe](WarningResolutionArchive.md#batch-163-legacy-picker-sheets)
also reproduced the stale update from the former World Events entry
point. Batch 163 removed both legacy sheets and their entry points.

## Event Editor delegate retain cycle

The World Events and Aliases tabs each allocate an `EventEditor` and
register themselves as its delegate. The editor retained its delegate,
so releasing the configuration could leave both the tab and its editor
alive. Lemuria's chain views also retain their selection delegate,
which kept the editor reachable through the view hierarchy. The Swift
Hotkeys and Toolbar panes used the editor's retain to keep their
delegates alive.

[Batch 79](WarningResolutionArchive.md#batch-79-event-editor-delegate-ownership)
gives the editor a zeroing weak delegate. The Swift panes own their
delegates directly. A weak forwarding target preserves Lemuria's
selection and move callbacks, and the world tabs commit their
collections before releasing them during teardown. The first revised
hosted run reached the editor's deallocator and exposed an unmatched
release of its event collection. The editor now retains the collection
when it accepts it and releases it on replacement or teardown.

## World configuration retains its tabs after teardown

Resolved in [batch 88](WarningResolutionArchive.md#batch-88-address-book-configuration-removal).
The configuration editor held extra creation references to its pages.
The hosted removal test tracks the pages through the Address Book and
verifies their release when the configuration is removed.

## Removing an Address Book world leaves its editor visible

Resolved in [batch 88](WarningResolutionArchive.md#batch-88-address-book-configuration-removal).
Confirming removal previously cleared the outline while leaving the
deleted world and its character editors in the configuration. The
confirmation callbacks now release those editors before removing the
preferences. Hosted tests exercise last-world removal, removal with
another world still present, and character removal.

## Toolbar Search uses an incompatible AppKit command callback

The Toolbar Search nib uses `RDTextField`, an `NSSearchField` subclass.
The subclass implements `textView:doCommandBySelector:` with a
`void` return. The SDK declares the text view delegate method with a
`BOOL` return that tells AppKit whether the command was handled.
For commands it does not handle directly, the override calls the same
selector on its superclass, whose public header does not declare it.

A runtime probe on Intel macOS 26.7.3 confirmed the superclass
implementation returns `BOOL` and the Atlantis override returns
`void`. The probe source and output are in
`/tmp/atlantis-batch81.EOuxgG/search-selector.m` and
`/tmp/atlantis-batch81.EOuxgG/search-selector.log`.
[Batch 82](WarningResolutionArchive.md#batch-82-toolbar-search-command-callback)
moved Return handling to the public control text-editing delegate.
The hosted test verifies the search results, repeated Return,
ordinary cursor movement, and focus with the original and revised
implementations.

## Toolbar Search can act on a different window

At `852b7ed`, Toolbar Search keyed its item cache by the active
application window. A probe requesting items for two toolbars with the
same active window got the same item and view. Without an active window
ID, it got no item. Search and Clear also looked up the globally focused
spawn. In the hosted baseline, searching from one window selected text
in the other, and a toolbar request returned no Search item.

The fix keys each Search item by the requesting toolbar's window ID.
Search and Clear resolve the selected spawn through the search field's
own window. Lemuria supplies the selected tab or sidebar row, and the
window's search field keeps its query when the selection changes.

Both two-window regression tests failed on the baseline and passed with
the fix. The existing Return and focus test passed before and after.
The Debug test build compiled arm64 and x86_64, and all 112 hosted smoke
tests passed on Intel. The baseline, focused rerun, and smoke results are
under `/tmp/atlantis-search-windows.5KpOyZ`. See
[Spawn views](RDAtlantisSpawn.md#tests) for the hosted test command.

## Closed windows leave toolbar views cached

At `e851644`, the app-wide Search and World Status options kept their
per-window items after Lemuria removed a closed window. A hosted probe
found both cache entries and both views still alive after the
autorelease pool drained.

Window close now detaches the views, releases the controllers, and
evicts the matching entries. Each item keeps its controller alive while
in use. Each controller releases the top-level view returned by the
legacy nib loader. [Batch 112](WarningResolutionArchive.md#batch-112-toolbar-nib-loading)
moved the controllers to the supported loader with explicit view
ownership. The hosted regression checks cache eviction and view
release after the autorelease pool drains and AppKit finishes teardown.
The Debug build compiled arm64 and x86_64, and all 114 Intel hosted
smoke tests passed.

## Registering a scripted global hotkey calls a missing initializer

`ScriptEventAction` calls `initWithIdentifier:keyCombo:` on
`PTHotKey` for the global branch of the scripting bridge's shortcut
registration. A probe built with Atlantis's actual `PTHotKey`
implementation caught `NSInvalidArgumentException` for that selector
before any system shortcut registration. The local script shortcut
branch bypasses that initializer.

[Batch 84](WarningResolutionArchive.md#batch-84-scripted-global-hotkey-registration)
assigns each scripted registration a unique name and retains it only
after it succeeds. Script cleanup releases its own registration.
The original probe is in
`/tmp/atlantis-batch83.Qp7Jil/hotkey-initializer.m`.

## Duplicate hotkeys are accepted and shadow later entries

GitHub issue: [#6](https://github.com/jimcheng256/Atlantis/issues/6)

Hotkeys Preferences accepts a valid combination even when another
event already uses it. New events are appended, and local dispatch
stops at the first enabled match in collection order. Configured
hotkeys are checked before scripted hotkeys. A later duplicate can
therefore appear enabled but never run while the earlier match is
enabled. Review how to surface conflicts during creation and editing,
and how to handle duplicates already present in saved profiles.

## Configured global hotkeys ignore registration failures and lack names

GitHub issue: [#7](https://github.com/jimcheng256/Atlantis/issues/7)

`HotkeyEvent` ignores the return value from `registerHotKey:`.
If macOS rejects a combination, the event can still appear enabled
even though it has no global registration. The success path has a
separate issue: `HotkeyEvent` leaves the `PTHotKey` name unset, and
the registration center uses that name as a dictionary key after
registering with macOS. The missing key can raise an exception after
the system registration succeeds.

Review registration names, failure reporting, and cleanup together
with the [scripted global hotkey initializer failure](#registering-a-scripted-global-hotkey-calls-a-missing-initializer).
Verify that a failed registration leaves an existing shortcut
usable and that disabling an event releases only its own registration.

## Evaluate persistent per-world command history and search

GitHub issue: [#8](https://github.com/jimcheng256/Atlantis/issues/8)

- [ ] Consider retaining command history when a world closes and
  restoring it when the world reopens, including after relaunching
  Atlantis. Evaluate search within a world's history alongside
  existing Up and Down navigation. Decide how users opt in, how much
  history to retain, how to clear it, and how to avoid saving sensitive
  commands.

## Buffer HTTP proxy responses and resolve the legacy proxy type

GitHub issue: [#9](https://github.com/jimcheng256/Atlantis/issues/9)

The [HTTP CONNECT reader](../Worlds/RDAtlantisWorldInstance.m) treats
each stream read as a complete response. TCP can split a valid status
line across reads. A focused Foundation probe reproduced
`NSRangeException` when the first read ends after `HTTP/` or
`HTTP/1.1 2` because the parser takes fixed substrings before checking
their bounds.

Buffer the response through the end of its header section, validate
the status line, and pass any bytes after the headers to the world
stream. Verify fragmented status lines and headers, a successful
response with world data in the same read, and malformed or rejected
responses using a local proxy fixture.

The [Network preferences picker](../Preferences/Application/NetworkPreferences.swift)
exposes None (0), SOCKS4 (1), SOCKS5 (2), and HTTP (3). The connection
code also routes stored type 4 through the same HTTP path, although
the picker has no matching entry. Identify the historical meaning of
4 before deciding how to display or migrate profiles that contain it.

## Evaluate updated proxy options for world connections

GitHub issue: [#10](https://github.com/jimcheng256/Atlantis/issues/10)

- [ ] Reassess which proxy options Atlantis should support for TCP
  world connections. Evaluate HTTPS proxies (TLS to the proxy),
  authenticated HTTP CONNECT, HTTP/2 CONNECT, and integration with
  macOS system proxy settings and PAC. Check compatibility with the
  minimum supported macOS version, how proxy credentials are stored,
  and how the UI distinguishes TLS to the proxy from TLS to the world.
  Keep this evaluation separate from the
  [HTTP CONNECT parser and legacy proxy type fixes](#buffer-http-proxy-responses-and-resolve-the-legacy-proxy-type).

## Outgoing URLs lose their last character at the end of a command

GitHub issue: [#64](https://github.com/jimcheng256/Atlantis/issues/64)

When URL autoshrink is on, the
[outgoing URL filter](../Filter%20System/RDURLFilter.m) `filterOutput:`
uses `[searchString length] - 1` as the exclusive end of a URL with no
trailing delimiter. A URL at the very end of a command is shortened
without its last character, and that character stays in the command
after the short link. For example, `say see http://example.com/…/page.html`
becomes a short link to `…/page.htm` followed by `l`. The command sent to
the server changes and the link points to the wrong page.

Commit `f767a42` fixed the same error in the incoming filter, with
coverage in `Tests/WarningResolution/test_incoming_url_ranges.py`. Found
by code reading on 2026-12-05 and not yet reproduced. It is queued as a
small separate fix at the
[end of increment 5](WarningResolutionWorkplan.md#queued-at-the-end-of-increment-5).
Related: [autoshrink review](#review-outgoing-url-autoshrink-and-command-rewriting).

**Fixed in [batch 176](WarningResolutionArchive.md#batch-176-outgoing-url-end-offset).**
The standalone filter test reproduced the bug on the old code: it
shortened `…/pat` and left a stray `h` after the TinyURL. The test
passes after the fix.

## Review outgoing URL autoshrink and command rewriting

GitHub issue: [#11](https://github.com/jimcheng256/Atlantis/issues/11)

The [outgoing URL filter](../Filter%20System/RDURLFilter.m) scans raw
command text for `://` or `www.`. These strings can appear outside
URLs and trigger unintended rewriting.
[Batch 73](WarningResolutionArchive.md#batch-73-outgoing-url-scheme-offsets)
fixed the backward-scan exception for a command beginning with `://`.

The filter sends the detected URL to a hard-coded TinyURL HTTP endpoint
and blocks command submission while it waits. It uses the response as
replacement text without validation or a fallback on failure. Review
when rewriting should happen, how users can see and control it, and
what happens on timeout or failure. Audit the other URL shortening
entry points as part of that review.

Outgoing rewriting is deferred. The incoming link filter's separate
end-of-string truncation has focused regression coverage.

The end-of-command off-by-one is tracked separately in
[outgoing URLs lose their last character](#outgoing-urls-lose-their-last-character-at-the-end-of-a-command).

**Decided 2026-12-05 for the warning branch.** One shared HTTPS helper
replaces the three shortening copies and leaves the original text unchanged
on any failure or unexpected response. A probe confirmed that a failed
request currently yields an empty string, which removes the URL from the
command. Outgoing detection is limited to `http://`, `https://` and bare
`www.` text. Blocking
submission and how users see and control rewriting remain open here.

Implemented in [batch 174](WarningResolutionArchive.md#batch-174-shared-url-shortener).

## Event creation skips initialization and loses the World Idle default

GitHub issue: [#12](https://github.com/jimcheng256/Atlantis/issues/12)

The **World Idle** condition becomes true when a world is connected and
the time since its last network activity reaches the configured threshold.
The condition's description mentions what the user sends. In the current
implementation, `RDAtlantisWorldInstance` updates `lastNetActivity` on
outgoing data, nonempty incoming data, and connection establishment.
The intended default is 600 seconds (10 minutes). A zero-second threshold
effectively removes the waiting period. Other event conditions still apply.

`Condition_WorldIdle` assigns the 600-second default in `init`. The
Event Editor's Add Condition menu and the condition registry factory use
`class_createInstance`, which allocates and zeroes storage without calling
`init`. A probe using the production methods found 600 seconds after
direct initialization and zero seconds through both creation paths.
Calling `init` in the Event Editor probe restored 600 seconds there.
The registry still returned zero. Probe sources and logs were captured
in `/tmp/atlantis-event-creation-review.l4owJd`.

The class registries and nested condition editor also use runtime
allocation. Audit their initialization and
ownership contracts together, including delegate handoff, then verify
the defaults of real subclasses through the affected entry points.
Check existing archives separately. A saved zero may represent a
deliberately configured threshold.

This lifecycle bug was found while tracing selected-row handling in
the warning-resolution effort. Integer narrowing affects which event
receives a condition. Initialization determines that condition's
starting state. The lifecycle fix is deferred to separate work.

A later hosted probe of every registered class found more lost
defaults: editor-created Timers start at 0 seconds, Negated Conditions
have no child and are always true, Complex Conditions discard added
sub-conditions until reloaded, Copy or Move to Spawn defaults to Move,
and Open Specific Logfile has no log type. The
[issue comment](https://github.com/jimcheng256/Atlantis/issues/12#issuecomment-7262213019)
lists them. All eleven `class_createInstance` call sites are unchanged
at `795469f`.

Batch 142 confirmed that a Complex Condition created through the Event
Editor's Add Condition menu displays a child row even though its backing
collection is absent. Running and saving the condition use that backing
collection, so the displayed child is ignored. A directly initialized
Complex Condition retains the same child in its collection. The hosted
probe and log are in `/tmp/atlantis-batch142-complex-probe.bsqVJd`.

Batch 133 confirmed that Computer Idle also loses its 600-second default.
The production condition registry created a zero-second condition that
matched a successful HID read of zero nanoseconds. A directly initialized
condition retained the 600-second default and did not match. The probe
produced the same results with both nib loaders. Reuse the event-creation
review to distinguish newly created conditions from archived zero values.

## Review certificate trust for direct TLS connections

GitHub issue: [#13](https://github.com/jimcheng256/Atlantis/issues/13)

The [direct TLS setup](../Worlds/RDAtlantisWorldInstance.m) disables
certificate-chain validation and allows expired certificates and arbitrary
roots. Review server identity and certificate validation as separate work.
Decide how existing worlds with self-signed certificates should establish
trust, then verify trusted, untrusted, expired, and hostname-mismatched
certificates with disposable test endpoints.

## Investigate the zero-version startup preferences reset

GitHub issue: [#14](https://github.com/jimcheng256/Atlantis/issues/14)

[Startup migration](../Core/RDAtlantisMainController.m) uses a zero
`RDAtlantisVersion` in standard defaults as a trigger to reset defaults
and attempt to remove the standard Atlantis preferences plist. A missing
version reads as zero even with other preferences present. Named profiles
skip this reset. Batch 39 retains this behavior and prevents nonzero wide
versions from aliasing zero.

A PowerPC-era installation is one possible source of unversioned
preferences. The current code does not identify the source release.
A fresh install and an existing preferences domain with a missing version
can take the same path. Check historical releases and sample preference
files to determine when the version key appeared, what prompted the
original reset, and which formats can still be migrated. Distinguish an
empty domain from one with recoverable user settings. Check world and
character archives separately from application defaults.

Consider a prompt before resetting a populated domain once supported
migration paths are understood. Evaluate preserving or backing up the
settings before any reset, the choices to offer when migration is
unsupported, and how to avoid repeating the prompt at every launch.
Test with copied fixtures and disposable profiles.

## Investigate the unreachable saved view-weight fallback

GitHub issue: [#15](https://github.com/jimcheng256/Atlantis/issues/15)

In Atlantis's [view-weight delegate](../Core/RDAtlantisMainController.m),
paths without a colon use an empty string as the spawn path. Paths with a
colon use a substring. For ordinary paths with a world name, both cases
enter the live-instance lookup, so the saved world-preference fallback
requiring a nil spawn path is unreachable. When the lookup finds no live
world or matching spawn configuration, Atlantis returns weight zero.
Batch 41 preserves that ordering behavior.

Lemuria creates a placeholder when a child is added to a window without
its parent view, such as when a spawn is moved to another window. The
world may still have a live instance, in which case the existing
configuration supplies the weight. Before changing the fallback, confirm
when a root placeholder lacks a live instance, how character-specific
and world-level preferences should apply, and whether the ordering should
change when a real parent replaces the placeholder. Exercise those cases
with actual nested views and windows.

## Restore saved codepages with high-bit IDs

GitHub issue: [#16](https://github.com/jimcheng256/Atlantis/issues/16)

The [World Formatting editor](../Preferences/World/WorldFormattingEditor.m)
builds the codepage menu from Foundation's available string encodings.
It saves the selected ID as an unsigned 32-bit number, but restores the
menu through `intValue`. On 64-bit builds, IDs above `INT_MAX` become
negative tags that cannot match their positive menu tags. The popup
clears its selection. Committing without a new selection writes tag
zero, which means autodetect, over the saved codepage. A Foundation
probe found 88 affected encodings on the review machine, including
UTF-16BE, UTF-32, Shift JIS, and Big 5. A separate AppKit probe verified
the empty selection and subsequent zero value.

Batch 152 reproduced the overwrite in the hosted World Formatting
editor with UTF-16BE: the menu contained the encoding, yet committing
the untouched editor saved autodetect. The hosted capture is in
`/tmp/atlantis-batch152-codepage.uQlTnM`.

Batch 156 restores the menu with `unsignedIntValue` and saves nothing
when no menu item is selected, so a saved ID that this Mac's menu lacks
also survives a commit.
`WorldDefaultsTests.testFormattingCommitPreservesSavedHighBitCodepage`
covers UTF-16BE saved as an unsigned 32-bit number, as `NSUInteger` and
as a signed 32-bit number.
`testFormattingCommitKeepsSavedCodepageMissingFromMenu` covers an ID
the menu does not contain.

The signed read and unsigned save are both present in `d889c18`, the
October 2016 import from Subversion. That project targeted 32-bit i386
and PowerPC, where the signed menu tag could still retain the ID's bit
pattern. The popup mismatch likely dates to the February 2019 64-bit
conversion in `b417e5e`. This is an inference from the source and build
settings. The current probes are in `/tmp/atlantis-codepage-review.anFOBJ`.

Connection setup also read the preference through `intValue` before
assigning it to `NSStringEncoding`. The probe confirmed sign extension
but did not establish a difference in encoded bytes. A hosted loopback
probe on 2026-12-05 found sent and received bytes exact for UTF-16BE,
Big 5 and EUC-KR, so Foundation appears to use only the low 32 bits.
Telnet CHARSET negotiation compares offers with the runtime encoding,
though. With Big 5 saved and the offer `;EUC-KR;BIG5`, Atlantis accepted
EUC-KR, switched the connection to it and offered to save it as the
world's encoding. Batch 155 reads the saved value with
`unsignedIntValue`, which also repairs a value archived signed.
`ApplicationSmokeTests.testSavedHighBitEncodingIsUsedAndPreferredInCharsetNegotiation`
covers both directions, the negotiation and a signed value. The probe
captures are under `~/Developer/atlantis-captures/2026-12-05-encoding-probe`.

With both fixes, the remaining encoding work is decoding at read
boundaries. The [inbound multibyte
filter](../Filter%20System/RDMultibyteFilter.m) only applies its byte
holdover to UTF-8. It scans trailing high-bit bytes without checking
codepoint boundaries, so it can also delay complete UTF-8 characters.
Single-byte encodings such as ASCII and ISO Latin-1 need no byte holdover
for character boundaries. Multibyte encodings need a decoder that keeps
incomplete sequences across reads. Stateful encodings such as ISO-2022-JP
also need to retain shift state. Verify exact decoded text at split
boundaries for representative encodings and check decoder state when the
encoding changes or the connection closes.

Batch 45 makes the save conversions explicit and preserves the existing
preference and restore behavior.

Discussion and investigation notes are in the
[Atlantis codepage conversation](https://chatgpt.com/g/g-p-6b07f61eb230819190a2b3846fb327ff-atlantis/c/6b0a86b4-ca10-83e8-9280-26dac4366fe0).

## Match negotiated charset names to Foundation encodings

GitHub issue: [#77](https://github.com/jimcheng256/Atlantis/issues/77)

[Telnet CHARSET negotiation](../Filter%20System/RDTelnetFilter.m)
prefers an offered charset that matches the world's current encoding.
It converts each offered IANA name through Core Foundation and compares
the resulting identifier. Some names map to a different identifier than
the Foundation constant the Formatting menu saves. `Shift_JIS` maps to
`0x80000a01`, while the menu's Shift JIS item is
`NSShiftJISStringEncoding`, `8`. A hosted probe on 2026-12-05 saved
Shift JIS from the menu, offered `;EUC-KR;Shift_JIS` and saw Atlantis
accept EUC-KR. Which other menu items differ was not surveyed. A fix
needs to decide whether those identifiers name the same encoding, since
`8` corresponds to Windows code page 932 rather than plain Shift JIS.
The capture is under `~/Developer/atlantis-captures/2026-12-05-encoding-probe`.

## Preserve color across MUSH ANSI function export runs

GitHub issue: [#17](https://github.com/jimcheng256/Atlantis/issues/17)

At `baf24e6`, the [MUSH Text Editor exporter](../Misc/MUSHTextEditor.m)
tracks foreground and background transitions across attributed runs.
The **Use ansi() for color** format wraps each run independently.
A second run with the same foreground can therefore lose its wrapper
even though its color still applies.

To reproduce in a host or a focused probe, configure an ANSI palette
with red at index 1, select format tag 2, and give the editor an
attributed string containing `AB`. Set `NSForegroundColorAttributeName`
to that same red on both characters. Add a custom attribute such as
`ProbeRunBoundary = YES` only to the second character to force a
distinct effective range without changing its appearance. Call
`editorAsMUSHText` and compare the exact UTF-8 output:

| Input | Output at `baf24e6` |
| --- | --- |
| Both red characters in a single attribute run | `[ansi(r,AB)]` |
| Both red characters in separate attribute runs | `[ansi(r,A)]B` |

Both characters should export as red. Either a shared wrapper or a
separate red wrapper for each run can represent that result. The
focused probe used the production exporter and color methods with
an in-memory attributed string. Its source and captured output are
in `/tmp/atlantis-mush-review.fdB7oK`.

The same review found that `idForColor:` narrowed `NSNotFound` to
`-1` while callers compared against the full-width sentinel.
[Batch 72](WarningResolutionArchive.md#batch-72-mush-editor-palette-indexes)
preserves the sentinel and checks exact output for a missing palette
color. The run wrapper fix still needs foreground, background, and
style transition coverage for the persistent color-code formats
and the `ansi()` format.

## Evaluate stacked-command send limits and partial execution

GitHub issue: [#18](https://github.com/jimcheng256/Atlantis/issues/18)

The [stacked-command parser](../Command%20System/StackedCommand.m)
sends each segment as soon as it encounters the next repeat count.
A probe of `9f4d272` with a recording world and signed-overflow
sanitization sent `look` before reporting overflow on
`1look2147483648score`. Batch 51 clamps the parsed count to
`INT_MAX` and preserves immediate per-segment sends.

Evaluate a practical limit per segment or per invocation, whether
to validate the whole input before sending, and how to report a
rejected count. A count at `INT_MAX` can still request that many
synchronous sends. Use a recording world and small test limits when
checking ordering, partial execution, and rejection.

Riverdark records `/sc` in its [0.8.5 version history](https://www.riverdark.net/atlantis/history.php).
The [community guide](https://gdb.armageddon.org/index.php/topic,53346.0.html)
illustrates the syntax with `/sc 1n3e`.

Include `/sc` in future end-user documentation work. Explain where
to enter it, how ASCII counts delimit command text, how zero counts
behave, and how digits inside command text start a new segment. Add a
worked example and document the execution limits and error behavior
in effect when the guide is written.

## Validate world archive roots before startup sorting

GitHub issue: [#19](https://github.com/jimcheng256/Atlantis/issues/19)

At `79af4f0`, [`WorldCollection.loadAllWorlds`](../Worlds/WorldCollection.m)
adds every non-nil object decoded from an `.awd` file to the world
collection. The sort comparator then asks each object for its world
name using `preferenceForKey:withCharacter:`. A valid keyed archive
can contain a root object of another type.

To reproduce, use a disposable profile directory and create two
keyed archives containing strings:

```sh
profile="$(mktemp -d /tmp/atlantis-world-archive.XXXXXX)"
mkdir "$profile/worlds"
cat > "$profile/make-fixtures.swift" <<'SWIFT'
import Foundation

let worlds = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for name in ["first", "second"] {
    let data = try NSKeyedArchiver.archivedData(withRootObject: name, requiringSecureCoding: false)
    try data.write(to: worlds.appendingPathComponent("\(name).awd"))
}
SWIFT
swift "$profile/make-fixtures.swift" "$profile/worlds"
```

Launch the Atlantis executable with `--profile-directory "$profile"`,
or initialize a `WorldCollection` with `"$profile/worlds"` and call
`loadAllWorlds` in a hosted test. The two entries force a comparison.
A focused probe using the production loader, sort method, and comparator
raised `NSInvalidArgumentException` because the decoded string does
not respond to `preferenceForKey:withCharacter:`. The probe source and
output are in `/tmp/atlantis-world-load-review.NMsMnO`.

Evaluate how to report invalid files, retain valid worlds when a
directory contains mixed entries, and handle default seeding when
every existing archive is rejected. Keep the failing files available
for recovery and verify loading existing world archives.

Batch 106 validates the decoded root before adding it to the collection.
Startup shows an OK-only alert with each rejected archive's path. Valid
worlds still load, rejected files stay on disk, and the built-in worlds
appear when none load. The secure-coding migration remains tracked separately.

## Handle unterminated AML tags without throwing

GitHub issue: [#20](https://github.com/jimcheng256/Atlantis/issues/20)

At `b792ed6`, the [AML parser](../Extensions/NSAttributedStringAdditions.m)
detects a missing closing `>` but continues into the tag extraction.
The failed search leaves `NSNotFound` in the end range. Subtraction
using that location produces an out-of-bounds substring request.

To reproduce, run a script in a disposable profile with an open
spawn. Call `appendAMLToSpawnInWorld("hello <b", spawn, world)` using
the names of that spawn and world. A focused probe calling the same
production parser with `hello <b>world</b>` returned `hello world`.
With `hello <b`, it raised `NSInvalidArgumentException` from
`substringWithRange:`. The probe and output are in
`/tmp/atlantis-aml-review.8uBIuh`.

Decide how to handle the unfinished tail and test the chosen behavior
through spawn output, status text, and event-line replacement. Keep
the valid markup and entity-decoding cases covered. Harden the color
tags at the same time
([missing or invalid arguments](#aml-color-tags-throw-on-missing-or-invalid-arguments)).

## Clarify whether the spawn status-text API accepts AML

GitHub issue: [#21](https://github.com/jimcheng256/Atlantis/issues/21)

The [JavaScript scripting guide](JavaScriptScripting.md) describes
`setStatusBarTextForSpawnInWorld(text, spawn, world)` as setting
status-bar text. The [bridge implementation](../Scripting/ScriptBridge.m)
passes that string to the AML parser, so markup and entity references
have formatting and decoding effects in an API described as text.

To reproduce in an open spawn, call
`setStatusBarTextForSpawnInWorld("A &lt; B", spawn, world)` with
the actual names. A plain-text contract would display `A &lt; B`.
The AML parser decodes it to `A < B` before the bridge sets the
status text. A value such as `<b>status</b>` similarly renders as
formatted `status` through the current parser.

Determine whether to document AML as the supported input, provide a
separate AML API, or make this API literal. Check existing script
compatibility and verify the actual status bar for both plain text
and markup before changing the contract.

## MUD worlds match partial-line fragments

GitHub issue: [#62](https://github.com/jimcheng256/Atlantis/issues/62)

In worlds configured as **MUD**, `handleData:afterFilter:` in the
[world instance](../Worlds/RDAtlantisWorldInstance.m) passes the text
after the last newline of each read to `handleOutput:` so unterminated
prompts can display. Scripted events, spawn patterns, highlights,
world and global events, and logs then process each fragment as if it
were a line. A trigger or spawn pattern matches only text within one
fragment, actions apply only to the fragment that matched, fragments
of one line can route to different spawns, and a trigger can act
before the rest of its line arrives. TinyMU and IRE worlds hold the
trailing text until a newline arrives.

[`PartialLineMatchingTests`](../Tests/AtlantisTests/PartialLineMatchingTests.swift)
records the current behavior for both cases. Before changing it, decide
when a line is complete for matching, and whether partial lines should
still display immediately. The
[Grab and FugueEdit newline entry](#review-newline-and-read-boundaries-in-grab-and-fugueedit)
shares this receive path.

## Review newline and read boundaries in Grab and FugueEdit

GitHub issue: [#22](https://github.com/jimcheng256/Atlantis/issues/22)

At `e8a3724`, both editing paths in
[`handleOutput:`](../Worlds/RDAtlantisWorldInstance.m) subtract one
UTF-16 unit after removing the recognized prefix. This assumes the
last unit is a newline. The normal line splitter supplies a newline
for complete lines. In worlds configured as **MUD**, the receive
handler also sends the trailing part of each read to `handleOutput:`
without adding a newline so unterminated prompts can display. A
server can omit the newline, or the receive boundary can occur
before it or partway through the payload.

The **Grab** workflow starts with `/grab object/attribute` or
`/gname object`. It recognizes a reply starting with `1234` plus
the configured Grab password and a space. **FugueEdit** requires
**Support FugueEdit input-grabbing** in General preferences and
recognizes `FugueEdit > ` at the start of server output. Both paths
put text into the main input field for the user to edit.

To reproduce the range behavior, use either prefix in the table
and append each payload exactly as shown. A focused probe can
evaluate the production range expression on each input and compare
its result against the input length before taking the substring.
To exercise the receive path, use a disposable MUD world and a
local fixture server. Enable the corresponding editing feature.
Send the prefix and payload in a single write without a newline,
and wait until Atlantis processes it before sending any remaining
text. Use a fresh connection for each case.

| Prefix | Payload after the prefix |
| --- | --- |
| `1234example ` with Grab password `example` | `name target\n`, `name target`, or empty |
| `FugueEdit > ` with FugueEdit enabled | `name target\n`, `name target`, or empty |

The probe extracted `name target` when the payload ended in LF and
`name targe` when it did not. A prefix-only input produced a range
starting at the end of the input with length `NSUIntegerMax`.
The probe and output are in `/tmp/atlantis-grab-range-review.e7X0IX`.
The receive-path steps are based on code inspection.

Before changing behavior, verify which games send these editing
responses without LF and whether users expect complete payloads to
be recognized across reads. Decide how to treat prefix-only and
partial input, and preserve the normal prompt behavior for MUD
worlds. Batch 56 preserves extraction behavior while widening the
prefix lengths.

## Escape outgoing telnet IAC bytes without throwing

GitHub issue: [#23](https://github.com/jimcheng256/Atlantis/issues/23)

At `f251702`, the outgoing pass of the
[telnet filter](../Filter%20System/RDTelnetFilter.m) copies the bytes
before each IAC (0xFF) using `lastPtr - ptr` as the length. The
operands are reversed, so any IAC after the first byte produces a
negative length that wraps to a huge unsigned value. A standalone
copy of the loop given `61 62 FF 63` requested 18446744073709551614
bytes and raised `NSMallocException` (`Failed to grow buffer to -2`).
The probe is in
`/private/tmp/claude-501/-Users-jcheng-Developer-Atlantis/860d8cbb-5bca-4ef3-9aca-9221343b39d3/scratchpad/iac`.

`sendData:` runs every outgoing command through this filter, so a
user can hit it by typing a character that encodes to 0xFF in the
world's codepage, such as `я` in Windows-1251 or `ÿ` in ISO Latin-1.
UTF-8 output never contains 0xFF. The loop also drops the original
IAC and appends one, so correcting the subtraction alone still sends
an unescaped IAC. Telnet requires a literal 0xFF data byte to be sent
as `IAC IAC`.

The same file's `findCharInBlock` loops while
`ptr <= haystack + length` and reads one byte past the buffer. Both
directions use it.

The code is unchanged since the `d889c18` Subversion import, and no
test covers `filterOutput:`. Add hosted or focused coverage that
compares exact bytes for empty input, a leading, trailing, and
repeated 0xFF, and input without IAC. Then send `я` through a
Windows-1251 world to a local fixture server.

## Keep MUD output out of script source

GitHub issue: [#24](https://github.com/jimcheng256/Atlantis/issues/24)

The [script action](../Event%20System/Actions/Action-PerlEval.m)
expands `%{…}` variables into the script text with
`expandWithDataIn:` and then runs the result in Perl or JavaScript.
The event data includes server-controlled values such as the
matched line and regex captures. A trigger such as `print "%{1}"`
lets anyone whose text the trigger matches, including other players,
end the string literal and run arbitrary code with the user's
privileges. Nothing escapes the expanded values, and the
[JavaScript scripting guide](JavaScriptScripting.md) does not
mention the risk.

Evaluate passing event data to scripts as values, for example
through the existing `AtlantisState` object, and keeping
expansion for non-script actions. Decide how to migrate saved
script actions that rely on expansion, and document the safe
pattern. Verify with a local fixture server sending a payload that
breaks a quoted literal in each supported language.

## Keep TLS when connecting through an HTTP proxy

GitHub issue: [#25](https://github.com/jimcheng256/Atlantis/issues/25)

[Connection setup](../Worlds/RDAtlantisWorldInstance.m) applies the
SSL stream settings only when the proxy type is neither 3 nor 4.
A world configured for SSL behind an HTTP proxy therefore connects
in plaintext without telling the user. The automatic login then
sends the character password unencrypted. The connection message
reports the actual security level, but nothing marks the
downgrade as unexpected.

This differs from the
[certificate trust review](#review-certificate-trust-for-direct-tls-connections),
which covers validation when TLS is used. Decide whether to run TLS
over the CONNECT tunnel or to refuse the connection, and include
this in the
[proxy options evaluation](#evaluate-updated-proxy-options-for-world-connections).
Verify with a local CONNECT proxy and a disposable TLS endpoint.

## Preserve telnet parse state across reads

GitHub issue: [#26](https://github.com/jimcheng256/Atlantis/issues/26)

The incoming pass of the
[telnet filter](../Filter%20System/RDTelnetFilter.m) keeps its scan
state, current option, and subnegotiation buffer in local variables.
A command or subnegotiation split across TCP reads loses its state
at the read boundary. The rest of the sequence is then treated as
text, which can break MCCP, NAWS, TTYPE, and CHARSET negotiation
on fragmented packets.

Move the parse state into the filter instance and reset it on
connect. Verify exact bytes and negotiation replies with a local
fixture server that splits each sequence at every byte position.

## Release MCCP decompressor state

GitHub issue: [#27](https://github.com/jimcheng256/Atlantis/issues/27)

The [compression filter](../Filter%20System/RDCompressionFilter.m)
calls `inflateEnd` only after `Z_STREAM_END` or an inflate error.
A normal disconnect while compression is active, and the filter's
`dealloc`, free the `z_stream` without `inflateEnd`, leaking zlib's
internal state each time a compressed session ends that way. Each
inflate pass also allocates an unchecked output buffer of 200 times
the input, up to 12.8 MB.

Verify with a local MCCP fixture that disconnects mid-stream, and
check allocations across repeated sessions. Consider a fixed output
buffer that inflate drains in a loop.

## MCP Local Editor remains open when its world closes

GitHub issue: [#78](https://github.com/jimcheng256/Atlantis/issues/78)

The [MCP edit handler](../MCP%20System/MCPEditHandler.m) leaves the
editor controller's creation reference in place. The
[editor](../MCP%20System/MCPLocalEditor.m) stores the world without
retaining it and uses that reference when sending an edit. The window
has no world-close callback.

A hosted probe at `2d4a5d7` opened the editor with a synthetic message,
closed its world, and found the editor still visible. Closing the editor
left its controller alive. The probe did not send an edit after closing
the world or establish when the world object deallocates. The probe
patch and capture are under `/tmp/atlantis-batch153-mcp-confirmed.LaIExw`.
Review window ownership and pending edits on world closure together.

Batch 153 migrated the editor's nib loader and kept this lifetime.
`ApplicationSmokeTests.testMCPLocalEditorShowsContentAndSendsSimpleEditResponse`
records the title, contents, exact Send response and Close, and that
the controller survives Close.
`testMCPLocalEditorStaysOpenAfterItsWorldCloses` records the editor
staying open after its world closes. Neither test sends after the world
closes, because the editor's unretained world pointer may then be
invalid.

Proposed change for review: give each world instance a list of its open
editors. The world retains each editor while its window is open,
releases it when the window closes, and closes its editors when the
world closes. The editor then no longer needs to outlive its window, and
Send cannot reach a closed world. Cover Send, Close, world closure with
the editor open, and controller release.

An investigation at `5aa14d8` on 2026-12-05 refined this proposal, from
the source and a hosted probe. Send after world closure does not crash
today only because
[closed worlds are never deallocated](#closed-world-instances-are-never-deallocated);
it reaches a disconnected world, which
[drops the response silently](#mcp-local-editor-send-is-dropped-while-disconnected).
The fix must not rely on that leak. Proposed shape, about 60 lines:

- `RDAtlantisWorldInstance` keeps a lazily created list of open local
  editors, like its log file list. Test worlds made with plain `init`
  have no list until one is needed. The edit handler asks the world to
  open the editor and keeps no reference itself.
- The editor observes `NSWindowWillCloseNotification` for its own window
  and asks the world to remove it. The world retains and autoreleases
  the editor before removing it, so the controller is not freed during
  its own window's close. Cancel and the close button share this path.
- `closeAndRemove` closes every open editor, next to `closeAllLogfiles`
  and before disconnecting. Each editor clears its world pointer first,
  and Send checks it.
- The editor's world pointer stays unretained, since the world closes
  its editors before going away and a retained pointer would form a
  cycle.

Flip the two batch 153 characterization tests to expect the controller
released after Close and the editor closed with its world. Add tests for
the close button, several editors on one world, Send after world closure
sending nothing, and an unchanged Send response.

Decide before starting: whether closing a world discards unsent editor
text, as its other windows do, or asks first; and how Send behaves while
disconnected, which the entry below covers.

## MCP Local Editor Send is dropped while disconnected

GitHub issue: [#79](https://github.com/jimcheng256/Atlantis/issues/79)

When the editor's world is disconnected, Send builds the response and
calls `sendString:`. The [world instance](../Worlds/RDAtlantisWorldInstance.m)
clears its output buffer on disconnect, so `sendDataRaw:` appends to
`nil` and the response is lost. Send leaves the editor open and shows
nothing, so the user cannot tell the edit was not sent. Found by source
reading at `5aa14d8` on 2026-12-05; not yet reproduced in a test.

Options: disable Send while disconnected, using the existing connect and
disconnect notifications; or keep it enabled, report that the world is
not connected, and keep the editor open. Review this with the
[editor ownership change](#mcp-local-editor-remains-open-when-its-world-closes).

## Closed world instances are never deallocated

GitHub issue: [#80](https://github.com/jimcheng256/Atlantis/issues/80)

A hosted probe at `5aa14d8` on 2026-12-05 opened a temporary world,
called `closeAndRemove`, drained the autorelease pool and ran the run
loop for about one second, holding only weak references. The world was
still alive, disconnected and marked as shutting down. The probe did not
find what keeps it alive. Its source and log are in
`~/Developer/atlantis-captures/2026-12-05-mcp-world-lifetime-probe`.

Every closed world therefore keeps its spawns' state, buffers,
preferences and observers' targets for the rest of the session.
Fixing the leak will reach `dealloc` for the first time in practice, so
fix it together with the
[unretained output timer](#world-output-timer-is-never-retained-or-scheduled),
and check teardown order across the world's subsystems.

## World output timer is never retained or scheduled

GitHub issue: [#66](https://github.com/jimcheng256/Atlantis/issues/66),
the lifecycle hardening umbrella

The [world instance](../Worlds/RDAtlantisWorldInstance.m) creates
`_rdOutputTimer` with `timerWithTimeInterval:target:selector:userInfo:repeats:`,
which returns an autoreleased timer that is not added to a run loop.
The world neither retains nor schedules it, so the periodic
`sendCurrentBuffer` flush never runs. `dealloc` later sends
`invalidate` and `release` to the freed timer, which would likely crash
once [closed worlds deallocate](#closed-world-instances-are-never-deallocated).
Found by source reading at `5aa14d8` on 2026-12-05.

Decide whether the flush is needed: `sendDataRaw:` already sends the
buffer immediately, and keeps any unwritten remainder. If it is needed,
schedule and retain the timer, invalidate it in `closeAndRemove` because
it retains the world, and test that a partial write is flushed later.
Otherwise remove the timer.

## Generate unguessable MCP session keys

GitHub issue: [#28](https://github.com/jimcheng256/Atlantis/issues/28)

The [world instance](../Worlds/RDAtlantisWorldInstance.m) uses the
connection time in whole seconds since 2001 as the MCP 2.1
authentication key. The key exists so that out-of-band lines from
other users cannot spoof MCP messages, and the specification
expects it to be hard to guess. The
[MCP filter](../Filter%20System/RDMCPFilter.m) also accepts the
legacy MCP 1.0 `#$# edit` command with no key, which opens a local
editor.

Generate the key from a secure random source. Decide whether to keep
legacy MCP 1.0 editing, and whether to restrict it to worlds that
opt in. Verify negotiation with a local MCP fixture.

## Format HTTP CONNECT requests correctly

GitHub issue: [#29](https://github.com/jimcheng256/Atlantis/issues/29)

The HTTP proxy path in the
[world instance](../Worlds/RDAtlantisWorldInstance.m) sends
`CONNECT host:port HTTP/1.1\n\n`. HTTP requires CRLF line endings
and a `Host` header with HTTP/1.1. The request goes through
`sendString:`, which appends the world's line ending and runs the
output filters, including URL autoshrink and telnet escaping. IPv6
literal hosts are not bracketed.

Send the request directly to the output stream. Handle this
together with
[buffering the proxy response](#buffer-http-proxy-responses-and-resolve-the-legacy-proxy-type),
and verify the exact request bytes against a local proxy fixture.

## Bound script execution time

GitHub issue: [#30](https://github.com/jimcheng256/Atlantis/issues/30)

The [JavaScript engine](../Scripting/JSScriptingEngine.swift) and
the [Perl engine](../Scripting/PerlScriptingEngine.m) evaluate
scripts on the main thread with no time limit. A runaway loop in a
trigger hangs Atlantis, and the user can only force-quit.

Evaluate a JavaScriptCore execution time limit, how to report a
terminated script, and the options for Perl. Verify that a looping
script is stopped and that the world keeps receiving data
afterward.

## Convert curly quotes in HTML logs

GitHub issue: [#31](https://github.com/jimcheng256/Atlantis/issues/31)

The [HTML log writer](../Log%20System/RDHTMLLog.m) builds its
curly-quote search strings with `%c` and values such as `0x201c`.
`%c` truncates to a single byte, so the writer replaces control
characters 0x18, 0x19, 0x1C, and 0x1D with quote entities and never
converts real curly quotes. Both copies of the conversion are
affected. `%C` takes a UTF-16 unit.

Compare exact log output for curly quotes and those control
characters before and after the change.

## Limit clickable schemes in incoming links

GitHub issue: [#32](https://github.com/jimcheng256/Atlantis/issues/32)

The [incoming link filter](../Filter%20System/RDURLFilter.m) treats
any text containing `://` as a link when some application claims
the scheme. Server output can therefore present clickable `file://`
URLs or URLs for other installed applications. The filter also
uses the deprecated `LSGetApplicationForURL` and never releases the
application URL it returns. That variable starts uninitialized.

Decide which schemes to link and whether others need confirmation
before opening. Replace the lookup with
`NSWorkspace URLForApplicationToOpenURL:`. Keep the existing
end-of-string truncation coverage.

**Decided 2026-12-05 (interim).** The warning branch links only `http`,
`https` and `mailto`, and leaves every other scheme as plain text. This
includes `telnet:`, which the filter linked before. The fixed allowlist
replaces the application lookup instead of migrating it, and it removes
the leaked application URL. The broader policy is tracked for later
review in [#63](https://github.com/jimcheng256/Atlantis/issues/63):
MUD-native `telnet` and `ssh` links, confirmation for other schemes,
user control, and showing hidden link targets.

**Fixed in [batch 173](WarningResolutionArchive.md#batch-173-incoming-link-schemes)**
under the interim allowlist. The standalone scheme test failed on the
old code and passes after the fix.

## Fix small leaks in URL shortening and the script action

GitHub issue: [#33](https://github.com/jimcheng256/Atlantis/issues/33)

- The three `shrinkURL:` copies return a string they never release:
  the [outgoing URL filter](../Filter%20System/RDURLFilter.m), the
  [Shrink URL action](../Event%20System/Actions/Action-ShrinkURL.m),
  and the [input view](../Misc/RDAtlantisTextInputView.m).
- `Action_PerlEval -initWithString:` retains its copied string a
  second time and assigns `_rdLanguage` again after `init` already
  retained it, in the
  [script action](../Event%20System/Actions/Action-PerlEval.m).

The three `shrinkURL:` leaks are fixed in
[batch 174](WarningResolutionArchive.md#batch-174-shared-url-shortener),
which replaced them with one helper that returns an autoreleased result.
The script action leaks remain.

## Account for App Transport Security in URL shortening

GitHub issue: [#34](https://github.com/jimcheng256/Atlantis/issues/34)

All three URL shortening entry points fetch the TinyURL API
synchronously with `resourceDataUsingCache:`. The outgoing URL filter
and the input view use `http://tinyurl.com/api-create.php`; the Shrink
URL action uses HTTPS. `Info.plist` declares no App Transport
Security exception, so the HTTP requests are likely blocked and the
result is nil. This has not been verified in a running build. Include the
[Shrink URL action](../Event%20System/Actions/Action-ShrinkURL.m) and
the [input view](../Misc/RDAtlantisTextInputView.m) in the
[outgoing URL autoshrink review](#review-outgoing-url-autoshrink-and-command-rewriting),
along with HTTPS, asynchronous requests, and failure handling.

**Resolved in [batch 174](WarningResolutionArchive.md#batch-174-shared-url-shortener).**
All three entry points now use one HTTPS helper, so no exception is
needed for App Transport Security. Asynchronous requests remain part of
the autoshrink review.

## Move stored passwords to the Keychain

GitHub issue: [#35](https://github.com/jimcheng256/Atlantis/issues/35)

The [World Main editor](../Preferences/World/WorldMainEditor.m)
stores character passwords in the world archive, and the network
preferences keep the SOCKS proxy password in user defaults. Both
are plaintext on disk. Evaluate Keychain storage, migration of
existing archives and profiles, behavior when Keychain access is
denied, and how disposable test profiles isolate their items.

## Adopt secure coding for archives

GitHub issue: [#36](https://github.com/jimcheng256/Atlantis/issues/36)

The [main controller](../Core/RDAtlantisMainController.m) loads
hotkeys, toolbar events, and global settings with
`NSKeyedUnarchiver unarchiveObjectWithFile:`. The
[world collection](../Worlds/WorldCollection.m) loads world archives
the same way. The [MUSH text view](../Misc/RDMUSHTextView.m) reads
pasteboard data with `NSUnarchiver`. None of these restrict the
decoded classes, which matters once users import world files from
other people.

Handle this with
[validating world archive roots](#validate-world-archive-roots-before-startup-sorting).
Decide on the allowed class set for each archive, keep existing
archives readable, and verify loading copied fixtures in disposable
profiles.

**Deferred as a non-goal (2026-12-05).** The owner plans to move
Atlantis away from the coded archive format, so securing the current
format is out of scope for the warning effort. The warning batches
replace the deprecated calls with secure coding off and keep the format
unchanged. Decoding stays unrestricted, so this issue remains open.
The MUSH editor's paste path also decodes clipboard data without
restricting classes. Any application can write data under its private
types, so the clipboard is more exposed than profile archives. The
approved clipboard migration rejects data that fails to decode or that
isn't an attributed string, but it does not restrict the decoded classes.
See the [workplan non-goal](WarningResolutionWorkplan.md#non-goal-secure-coding-for-archives).

## Tie delayed login sends to the connection

GitHub issue: [#37](https://github.com/jimcheng256/Atlantis/issues/37)

`sendLogin` in the [world instance](../Worlds/RDAtlantisWorldInstance.m)
sends the character name and password for MUD and IRE worlds with
`performSelector:afterDelay:`. If the world disconnects and
reconnects within the delay, the queued sends reach the new
connection, possibly alongside a second login. The login event state
stays alive through a delayed `autorelease`.

Cancel pending login sends on disconnect, or check that they belong
to the current connection. Verify with a local fixture that drops
and accepts a connection within the delay.

## Replace deprecated APIs found in the review

GitHub issue: [#38](https://github.com/jimcheng256/Atlantis/issues/38)

- `NSCalendarDate` in [`expandWithDataIn:`](../Extensions/NSStringExtensions.m)
- `resourceDataUsingCache:` and
  `CFURLCreateStringByAddingPercentEscapes` in the three URL shortening
  entry points
- `LSGetApplicationForURL` in the
  [incoming link filter](../Filter%20System/RDURLFilter.m)
- The Mac OS X 10.3 self-signed certificate message in
  `handleStreamError:` in the
  [world instance](../Worlds/RDAtlantisWorldInstance.m)

The [warning workplan](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches)
maps the compile diagnostics to increment 5 and tracks the obsolete
certificate message with the TLS trust review.

## AML color tags throw on missing or invalid arguments

GitHub issue: [#40](https://github.com/jimcheng256/Atlantis/issues/40)

The [AML parser](../Extensions/NSAttributedStringAdditions.m) reads
color tag arguments without checking them. `<ansi>`, `<ansi_bg>`,
`<color>`, and `<bg>` without an argument, including `</ansi>`, raise
`NSRangeException`. So does `<color -1>` before any `<ansi>` tag or
after an out-of-range one. `colorWithWebCode:` raises
`NSInvalidArgumentException` for three-digit codes and short color
names. A focused probe reproduced each case at `795469f`. Fix this with
[unterminated tags](#handle-unterminated-aml-tags-without-throwing) so
the parser never throws.

## Initialize style flags when converting text to AML

GitHub issue: [#41](https://github.com/jimcheng256/Atlantis/issues/41)

`stringAsAML` leaves `newItalic` and `newBold` uninitialized for runs
without a font, so it can emit stray `<b>` or `<i>` tags. A probe
converted a plain `nofont` string to `<b>nofont` at `795469f`.

## Make the AML round trip lossless

GitHub issue: [#42](https://github.com/jimcheng256/Atlantis/issues/42)

Text that passes through `event.script.lineAML` and line replacement
loses tooltips containing `<` or `>`, carriage returns written as
`<BR/>`, colors outside the 16-color palette, and line properties set
after the first character. The tooltip and `<BR/>` cases need fixes in
both the serializer and the parser. The color loss needs the ANSI
filter to record which kind of color it applied.

## Fix the Lua status-bar wrapper

GitHub issue: [#43](https://github.com/jimcheng256/Atlantis/issues/43)

`Atlantis:setStatusText` in [`Atlantis.lua`](../Scripting/Atlantis.lua)
calls `setStatusBarText_forSpawn` with three arguments. The bridge
method is `setStatusBarText:forSpawn:inWorld:`. Found by inspection.

## Check variable name lengths in Variable: Matches Pattern

GitHub issue: [#44](https://github.com/jimcheng256/Atlantis/issues/44)

[`Condition_VariableMatch`](../Event%20System/Conditions/Condition-VariableMatch.m)
reads the first eight characters of an unset variable's name before
checking for `command.` or `temp.`. Unset names shorter than eight
characters, such as `temp.hp`, raise `NSInvalidArgumentException`.
The variable expansion path was fixed in the text expansion ranges
batch (rebased commit `e2984b6`). The condition still has the unchecked
substring.

## Align Variable Match menu labels with their match types

[`CondConf_VariableMatch.xib`](../Event%20System/Conditions/CondConf_VariableMatch.xib)
listed **contains** at index 1 and **is** at index 2.
[`Condition_VariableMatch`](../Event%20System/Conditions/Condition-VariableMatch.m)
uses the index as the match type when editing and uses the stored type
as the index when reopening. Index 1 performs exact matching and index
2 performs substring matching. The order appears in the XIB added by
`3f34bb1`.

Batch 141 aligned the menu with the existing match types. New selections
work as labeled, and reopening an existing condition shows the match
type it actually uses. Saved match values and runtime behavior are
preserved. Review conditions saved under the swapped labels if their
intended behavior differs from the label the editor now shows.

## Reset quote state when parsing alias options

GitHub issue: [#45](https://github.com/jimcheng256/Atlantis/issues/45)

`optionsFromString` in
[`NSStringExtensions.m`](../Extensions/NSStringExtensions.m) never
clears `inQuote`. After a quoted value, the next unquoted value runs to
the end of the input, so `-name "Bob" -v 3 hi` sets `v` to `3 hi` and
leaves `command.data` empty.

## Skip disabled world aliases

GitHub issue: [#46](https://github.com/jimcheng256/Atlantis/issues/46)

The world alias lookup in
[`processInputString:onSpawn:`](../Worlds/RDAtlantisWorldInstance.m)
doesn't check `isEnabled`, so disabled world aliases still run and
shadow global ones. Global aliases are checked. Found by inspection.

## Match "is" patterns against lines without their newline

GitHub issue: [#47](https://github.com/jimcheng256/Atlantis/issues/47)

Server lines reach events with their trailing newline, so **Text:
Matches Pattern** with the **is** type never matches a complete line.
Check highlights, which share `RDStringPattern`, when changing this.

## Fire line events once per line

GitHub issue: [#48](https://github.com/jimcheng256/Atlantis/issues/48)

`handleOutput:` fires highlights and events once for each spawn
configuration a line matches. A line routed to two spawns runs every
matching event twice. Found by inspection.

## Resolve relative targets in Delete all Scrollback

GitHub issue: [#49](https://github.com/jimcheng256/Atlantis/issues/49)

[`Action_ClearSpawn`](../Event%20System/Actions/Action-ClearSpawn.m)
builds a world-prefixed path for a relative target but looks up the
original target again, so a target that needs the world prefix never
resolves. A batch 136 hosted probe with disposable scrollback confirmed
that a relative name leaves the target's scrollback intact and the full
path to the same spawn clears it. The probe patch and log are in
`/tmp/atlantis-batch136-probe.x7LQEe`. Batch 136 preserves this behavior
and defers the lookup change. Existing actions with relative targets
need review before enabling them to clear scrollback.

## Restore the Active Spawn condition selector

The Active Spawn condition loaded a view with the Specific Spawn text
field. The two XIBs introduced in `3f34bb1` were byte-for-byte identical,
and the hosted baseline reported a failed
`_rdActualText` outlet connection on `Condition_ViewActive`.

The Active Spawn nib from before `3f34bb1` connected
`_rdActivityChooser` to a pop-up button with “is the active spawn” and
“is not the active spawn” choices. The condition still expects that
control and stores the selection as `activity.wantsActive`. Batch 134
restores the selector in the Active Spawn XIB.

## Handle missing Set Variable fields

GitHub issue: [#81](https://github.com/jimcheng256/Atlantis/issues/81)

The Set Variable editor displays an untouched name and value as blank,
but the action can retain nil for either field. A batch 140 probe
exercised the production action and global setter against a disposable
dictionary. In the default global scope, a missing name or value raised
`NSInvalidArgumentException`. An explicitly empty value with a
configured name was stored successfully. The probe is under
`/tmp/atlantis-batch140-probe.0qffCq`.

An explicitly empty name with a present value is accepted. Global scope
stores the value under an empty key. World temporary scope writes
`worldtemp.`, while saved user scope writes `userconf.` and stores an
empty key in preferences. Repeated writes to the same key overwrite it.

Field validation is deferred. Review how to handle missing and empty
names while preserving intentional empty values in all three scopes.

## Handle missing Copy or Move to Spawn destinations

Copy or Move to Spawn shows an unset destination as blank. On a nonempty
line, the unset destination expands to nil and the action raises
`NSInvalidArgumentException` when it appends the destination to the
routing list. An explicitly saved blank destination enters that list as
an empty string and, in Move mode, sets the flag that suppresses output
to the originating spawn. The batch 138 probe ran the production action
with a fixture for literal expansion and captured both cases in
`/tmp/atlantis-batch138-probe.i0RTlm`.

Batch 138 skips routing when the destination is missing and explains
the configuration issue in a modal alert at most once per Atlantis
launch. Explicitly saved empty destinations keep their existing routing
behavior.

## Track copy or move per target spawn

GitHub issue: [#50](https://github.com/jimcheng256/Atlantis/issues/50)

[`Action_TextSpawn`](../Event%20System/Actions/Action-TextSpawn.m)
stores one `RDExtraSpawnMove` flag per line, so the last **Copy or Move
to Spawn** action's choice applies to every target. Found by
inspection.

## Recompute offsets between regex substitutions

GitHub issue: [#51](https://github.com/jimcheng256/Atlantis/issues/51)

[`Action_Substitute`](../Event%20System/Actions/Action-Substitute.m)
uses the ranges recorded when the regex condition matched. A
replacement that changes the line's length shifts later registers, so
a second substitution in the same event replaces the wrong text. Found
by inspection.

## Handle an untouched regex replacement field

GitHub issue: [#82](https://github.com/jimcheng256/Atlantis/issues/82)

[`Action_Substitute`](../Event%20System/Actions/Action-Substitute.m)
displays an empty replacement field when the stored value is nil. The
editor writes a string only when editing ends. If the stored value is
still nil when a regex register matches, execution passes nil to
`replaceCharactersInRange:withString:`.

A Foundation probe using the production execution method and a matching
register fixture reproduced `NSInvalidArgumentException`. An explicit
empty string deleted the matched text and a populated string replaced
it. The source and output are in `/tmp/atlantis-146-substitute-probe.e2HUFR`.
The [standalone regression test](../Tests/WarningResolution/test_substitute_replacement.py)
records all three cases.
Decide what an unset replacement means while preserving intentional
deletion through an explicitly empty replacement.

## Scrollback progress requires a key window

The log save panel supports a standalone presentation when Atlantis has
no key window. After the save panel closes, `AtlantisProgressSheet`
looks up the current key window to start a modal session and attach the
progress sheet. In a hosted probe with no key window, AppKit raised
`NSInvalidArgumentException` on the call to
`beginModalSessionForWindow:`. A separate hosted probe with a
disposable parent confirmed that the sheet attaches, reports Cancel,
and detaches on close. Source review identified the configurable global
Open Logfile Panel hotkey as a route without a key window.

The log opener now requires a world and a key Lemuria window whose
selected spawn belongs to that world. It logs a diagnostic and returns
before loading the dialog when that check fails. The scrollback progress
sheet uses the same parent as the save sheet.

## Preserve the destination when canceling scrollback log export

`RDLogOpener` previously opened and registered the logger before showing the progress
sheet for scrollback collection and writing. In Replace mode,
`RDLogType` installed the new file and unlinked the displaced file during
open. Cancel from the progress sheet closed and unregistered the logger,
leaving a new or replacement file with only its header or partial
scrollback. Cancel during Append could leave appended bytes.

The agreed behavior is to discard canceled output and publish the staged
log only after export succeeds. For Append, copy the existing bytes under
an exclusive advisory lock and recheck the destination before publication.

The fix defers HTML stylesheet creation until scrollback writing succeeds.
It rejects a stylesheet path that resolves to the log destination and uses
an exclusive write to preserve a stylesheet that appears during preparation.
See the [verification captures](WarningResolutionHandoff.md#batch-123-checkpoint).

## Log the configured spawn's scrollback

GitHub issue: [#52](https://github.com/jimcheng256/Atlantis/issues/52)

With **For spawn** and **Log scrollback** set,
[`Action_OpenLog`](../Event%20System/Actions/Action-OpenLog.m) writes
the event spawn's scrollback rather than the configured spawn's, and
it doesn't expand the configured spawn path. Found by inspection.

## Run every due /wait send in its tick

GitHub issue: [#53](https://github.com/jimcheng256/Atlantis/issues/53)

`fireTimerEvents` removes due events from `_rdDelayQueue` while
enumerating it. A Foundation probe of the same loop visited two of
three due items, so some sends run a tick late. Pending sends also run
only while the world is connected.

## Preserve the toolbar icon when a selected file is invalid

GitHub issue: [#57](https://github.com/jimcheng256/Atlantis/issues/57)

The [custom toolbar icon picker](../Toolbar%20System/ToolbarUserEvent.m)
accepts a non-image file and uses `initByReferencingFile:` to create an
image. A probe of the production callback with a real text file confirmed
that AppKit returned a non-nil image object, the callback replaced the
existing valid icon, and the replacement failed image validation. The
callback also saved the selected directory.

Keep the existing icon and last successful directory when a selected file
cannot be decoded. The open-panel deprecation is deferred until the
picker's validation behavior is addressed.

**Decided 2026-12-05.** The fix will ship in the same warning batch as the
open-panel migration. It rejects files that do not decode as a valid
image, keeps the current icon and directory, and beeps.

**Fixed in [batch 170](WarningResolutionArchive.md#batch-170-toolbar-icon-picker).**
A hosted test with a stubbed open panel failed on the old code and
passes after the fix.

## Keep spawn removal bound to the confirmed record

At `341a417`, the Spawns editor stored the selected outline row when it
opened a removal sheet. A hosted test collapsed a folder programmatically
while the sheet was open. The original row moved to an unrelated sibling,
which the confirmation deleted while leaving the intended spawn intact.

The confirmation now retains the selected spawn record and removes that
record from the editor's model. It uses the record's current row only to
update selection. If a folder collapses, the originally selected child
can still be removed. The hosted regression checks that the unrelated
sibling remains.

## Preserve the working sound when a selected file cannot decode

GitHub issue: [#58](https://github.com/jimcheng256/Atlantis/issues/58)

Play Sound accepts a file whose extension passes the picker filter. A
probe with a valid WAV followed by a text file named `broken.wav`
confirmed that the action saves the replacement filename and directory
even when `AVAudioPlayer` returns nil. The action then plays nothing.
The panel API migration preserves this behavior. The follow-up can
validate the selection before replacing the working sound and report
the decode failure.

## Expand Play Sound to modern audio file formats

GitHub issue: [#59](https://github.com/jimcheng256/Atlantis/issues/59)

The Play Sound picker currently lists WAV, AIF/AIFF, SND, MP3, and AAC.
Evaluate additional formats such as M4A, FLAC, and CAF with real fixtures
on supported macOS versions. Verify selection, playback, and archive
round trips for the formats added, and update the action description.

## Release the Play Sound configuration view after editor teardown

At `e1f3d77`, the Sound action's legacy nib view stayed alive after
the action deallocated. In the hosted Event Editor, discarding a row
could also leave its Lemuria content container holding the view. Closing
the editor with Browse open removed the sheet without completing the
picker callback, which kept the action alive.

The Sound action now retains its top-level view explicitly and clears
the Browse target before releasing that view. The editor clears action
row content when it discards the row, and a window close cancels the
pending Browse sheet. Hosted tests exercise view reuse after switching
events, confirmed removal, and closing the editor with Browse open.

The [shared action creation audit](#event-creation-skips-initialization-and-loses-the-world-idle-default)
covers a separate ownership path. The editor's action menu allocates
with `class_createInstance` and passes the owned object to the delegate
without balancing that reference. These lifecycle tests
exercise configured actions whose ownership is already balanced.

## Open an upload file before starting its timer

The Textfile and Formatted Code uploaders previously started their
timer and registered with the world before calling `fopen`. A process
probe at `e5a63c1` showed that both initializers returned an uploader for
a missing file and both crashed on the first timer tick. The former
path conversion also failed to open the probe's valid `café.txt`.

The shared initializer now opens the filesystem path first. If opening
fails, no uploader is registered and the upload panel and commands can
show their existing error. The engine closes the stream at completion
or teardown. The standalone checks cover missing and unreadable files,
non-ASCII names, exactly-once close, and the original command bytes
for both upload modes.

## Evaluate UTF-8 as the default for file uploads

GitHub issue: [#60](https://github.com/jimcheng256/Atlantis/issues/60)

Textfile and Formatted Code interpret user-selected file contents using
Foundation's default C-string encoding. Neither detects the file's
encoding or offers a source encoding setting. The world applies its
outgoing encoding after decoding. The batch 119 probe showed that a
UTF-8 fixture spelling `café` decoded incorrectly with the tested
default. Batch 120 changed the upload panel's lifetime. Both upload
modes still use the same source decoding.

Evaluate UTF-8 as the default for both upload modes. Use future Discord
reports to assess reliance on legacy encodings. Check how each mode
handles invalid UTF-8 and multibyte characters across read boundaries
before choosing whether to offer an explicit legacy encoding option.

## Warning suppressions

**Register.** Each compiler warning silenced on purpose rather than
fixed is listed here, so it is not counted as resolved. The
[warning workplan's suppression rule](WarningResolutionWorkplan.md#review-and-verification-rules)
applies: owner approval, a `#pragma clang diagnostic` push and pop
around the smallest span, and an inline comment giving the reason and
the removal condition. Remove a row when its suppression is removed.

| Site | Warning | Reason and removal condition |
| --- | --- | --- |
| `Misc/RDMUSHTextView.m`, `styledPasteboardString` | `NSUnarchiver` deprecated | Reads legacy `RDTextType` styled text, which Lemuria's `RDTextView` copy and Atlantis builds before batch 169 write, so pasting spawn output into the MUSH editor keeps its formatting. Added in [batch 169](WarningResolutionArchive.md#batch-169-mush-clipboard-format) with owner approval. |

The inline comment for the `NSUnarchiver` reader says to remove it once
Lemuria writes the keyed type. Lemuria will be replaced rather than
changed, so in practice the trigger is the
[Lemuria migration plan's](LemuriaMigrationPlan.md#2-spawn-output-editor)
output view redesign. Once Atlantis's own output view copies the keyed
type, the reader is needed only for clipboard data from older builds.
Then decide whether to drop it, and update the comment.
