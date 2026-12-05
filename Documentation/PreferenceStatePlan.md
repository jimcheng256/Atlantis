# Preference and editor state plan

This plan addresses how Atlantis editors and views keep their state in
step with preferences and with the objects they edit. It is future work
outside the [warning resolution workplan](WarningResolutionWorkplan.md).
Increment 1 lists small fixes that may be reviewed for that workplan.
The rest needs its own branch and review.

The analysis rests on source inspection and hosted probes at `2d4a5d7`
and batch 154 at `18cea87`, on 2026-12-05. The confirmed behaviors are in
[Discovered Bugs](DiscoveredBugs.md#world-configuration-tabs-write-stale-snapshots)
and are recorded by the hosted tests listed under
[Verification](#verification).

## Status as of 2026-12-05

| Increment | Status | Verification |
| --- | --- | --- |
| 0. Characterization baseline | Done in `41f080f` and `18cea87` | Hosted tests record each confirmed behavior. |
| 1. Small local fixes | In progress, batches 155 and 156 done | Hosted suite for each batch |
| 2. Preference change records | Not started | |
| 3. Typed settings and inheritance | Not started | |
| 4. Editor drafts | Not started | |
| 5. Commit model for each surface | Not started | |
| 6. Identity-based references and lifetimes | Not started | |
| 7. Runtime state separated from configuration | Not started | |

## Problem

User-facing code copies a value or keeps a reference and has no way to
learn that it is stale. For preferences, an editor either reloads
everything and discards the user's draft, or ignores the change and
later writes its old copy back. For objects, a sheet, picker or editor
keeps acting on something that was removed or replaced.

Confirmed preference cases include:

- The Address Book commits every world's editor when it loses focus,
  rewriting the status bar and RhostMUSH settings of worlds nobody
  opened, and before batch 156 their codepages.
- Connection statistics, status bar toggles and other unrelated writes
  discard drafts in the World Main, Info, Formatting, Spawns and World
  Variables tabs.
- Spawns undoes runtime status bar toggles, and World Variables, Events
  and Aliases restore values removed by scripts.
- Untouched commits write defaults over values the editor never loaded
  and copy inherited values into characters.

The same pattern appears outside preferences in
[the Action Picker](DiscoveredBugs.md#action-picker-can-update-an-event-removed-while-its-sheet-is-open),
[spawn removal](DiscoveredBugs.md#keep-spawn-removal-bound-to-the-confirmed-record),
[Toolbar Search](DiscoveredBugs.md#toolbar-search-can-act-on-a-different-window),
[the MCP Local Editor](DiscoveredBugs.md#mcp-local-editor-remains-open-when-its-world-closes),
[replaced event collections](DiscoveredBugs.md#events-and-aliases-can-keep-editing-a-replaced-collection)
and the Address Book confirmation sheets described in the
[warning workplan](WarningResolutionWorkplan.md#pending-fixes-that-overlap-warning-batches).

## Causes

1. **Updates do not say what changed.**
   [World preferences](../Worlds/RDAtlantisWorldPreferences.m) are
   dictionaries of untyped values. `RDAtlantisWorldDidUpdateNotification`
   names only the characters touched. It carries no keys, old or new
   values, revision or origin. Non-string values always count as changed.
2. **Unset and inherited values have no defined meaning.** Values fall
   back from character to world to global, and each reader chooses
   whether to use the fallback. Connection setup and the telnet filter
   use it for the encoding and keepalive. `configForSpawn:` does not use
   it for the main view settings. Editors read some keys with the
   fallback and save them as overrides, and save defaults for keys they
   never loaded.
3. **Controls hold the editor state.** The values being edited live in
   text fields, pop-ups and checkboxes. Each field has separate
   handwritten load and save code, which drift apart. The RhostMUSH
   checkbox is saved but never loaded, and until batch 156 the codepage
   was read signed and saved unsigned. Without a separate draft, nothing records which
   fields the user edited.
4. **Commits are implicit and write every field.** Triggers include tab
   switches, outline selection, focus loss, window close, pane switches,
   `dealloc` and connecting. There is no Save, Cancel or Revert. The
   Address Book builds its editors at launch and keeps them, so their
   snapshots can be hours old when they are written back.
5. **Mutable objects are shared.** Event collections are stored by
   reference and edited in place. Status bar and prefix changes modify
   spawn records through a shallow copy. Some changes replace values and
   post updates, and others change objects silently.
6. **Updates are delivered during writes.** Observers run while the
   writer is partway through its work. This caused the Info tab to reload
   during its own commit and the Address Book to crash during a rebuild.
   Reading a world's UUID can save it and post an update.
7. **Many writers share keys without an owner.** Editors, connection
   statistics, runtime toggles, telnet negotiation, scripts and event
   actions write the same keys directly. Runtime state shares the store
   with configuration, so statistics updates disturb editors that only
   display them.
8. **References outlive what they point to.** Unretained pointers, row
   indexes and raw callback contexts let sheets, pickers and editors
   outlive the objects they edit.

## Target architecture

These properties describe a rebuilt system. The increments below move
toward them without a rewrite.

- **Typed settings schema.** Declare each setting once with its type,
  default, the levels that may hold it and whether it inherits. Resolve
  values in one place and return each value with its source. Treat unset
  as a state, so the UI can show an inherited value and clearing an
  override is an explicit action.
- **One store that owns writes.** Route every change through the store
  as a change to a key at a level, with an origin. Store immutable
  values. Give each change a revision and a record of the changed keys
  with old and new values. Assign identifiers at creation so reads never
  write.
- **Persistence as a subscriber.** Save after changes settle, write
  archives atomically and version the archive format explicitly.
- **Runtime state kept separate.** Keep statistics, negotiation prompts
  and identifiers out of user configuration. Decide whether status bar
  visibility is configuration or window state.
- **Editors work on drafts.** An editor session holds its starting
  revision, starting values and the fields the user edited. Generate
  bindings from the schema instead of writing load and save code for
  each control. A commit applies only edited fields. Per-key revisions
  detect conflicts, and collections merge by stable entry identifiers.
  A reload refreshes untouched fields and keeps edited ones. An untouched
  commit changes nothing.
- **A deliberate commit model.** Simple settings apply each change
  immediately. The SwiftUI General and Networking panes and the
  Highlights tab already work this way. Structured editors for events,
  aliases and spawns use explicit sessions with Save and Cancel. Neither
  commits on focus loss.
- **Views derived from state.** Views observe the keys they show.
  Changes are delivered on the main actor after a change completes.
  Network and script code send changes to the store instead of writing
  directly.
- **Identity-based references.** UI holds stable identifiers for worlds,
  characters, events and spawns and resolves them when it acts. Acting on
  a removed identifier fails visibly. Windows, sheets and editors belong
  to the session or document they edit and close with it.
- **Schema-driven invariant tests.** For each surface, test that loading
  and committing without edits preserves every value, and that an
  external write survives an open editor.

## Increments

### 0. Characterization baseline

Done. The hosted tests listed under [Verification](#verification)
record the current behavior. Each fix changes the relevant assertions
to the corrected behavior and keeps the valid-input cases.

### 1. Small local fixes

These fixes change one editor or loader each. They can be reviewed as
separate warning-resolution batches.

| Fix | Change | Tests to update |
| --- | --- | --- |
| High-bit codepages | Done in batch 156. The Formatting tab restores the saved codepage with `unsignedIntValue` and saves nothing when no menu item is selected. | `testFormattingCommitPreservesSavedHighBitCodepage`, `testFormattingCommitKeepsSavedCodepageMissingFromMenu` and the encoding assertions in the global and Address Book tests |
| Connection encoding | Done in batch 155. Connection setup reads the encoding as unsigned. Bytes were already exact, but telnet CHARSET negotiation did not prefer the saved encoding. | `testSavedHighBitEncodingIsUsedAndPreferredInCharsetNegotiation` |
| Spawns loader | Load the main spawn's weight, activity, line limit and status bar without requiring a spawn dictionary. Copy each child's status bar setting, including into placeholder parents. | `testOpeningSpawnEditorResetsHiddenStatusBars`, both `testSpawnEditorUndoes…StatusBarToggle` tests, the status bar assertions in the global and Address Book tests, and the character main view assertions in the untouched round trip |
| RhostMUSH setting | Load `atlantis.world.rhost` into its checkbox. Candidate pending review. | The `rhost` assertions in the untouched round trip |
| Removed collections | In World Variables, Events and Aliases, adopt a removal of a value the tab loaded from the store, unless World Variables holds unsaved edits. Keep a first draft for a world that never had the value. | `testWorldVariablesRestoresAnExternallyRemovedDictionary` and `testEventAndAliasTabsRestoreExternallyRemovedCollections` |
| Tab switch commits | Commit the outgoing tab inside a sync update, as `commitAll` does. Copy the Info website, description and icon before saving any of them. | `testInfoTabSwitchDiscardsDescriptionWhenWebsiteAlsoChanged`, plus an icon case |
| Address Book rebuild | Clear the outline after releasing its records in `setWorldCollection:`. | A new regression test, verified against the old code in a disposable copy because the failure crashes the test host |

Draft loss from unrelated updates, implied spawn folders and character
keepalive stay deferred. A local fix for draft loss would bring back
stale writes, because the tabs cannot tell which keys changed.

### 2. Preference change records

- Add the changed keys for each character to the update notification.
  Collect them across bulk and sync updates.
- Let each configuration tab declare the keys it shows and ignore
  updates for other keys.
- Post updates after a change completes, not during it. Review every
  observer for code that relies on synchronous delivery.
- Assign world and character UUIDs when they are created or loaded.
- Mark a world dirty only when a value changes. Values changed in place,
  such as event collections, need an explicit change signal, so equality
  alone cannot decide this.

Exit criteria: connection statistics and status bar writes no longer
reach the Info, Main or Formatting tabs. The reconnect, status bar and
statistics draft tests change accordingly.

### 3. Typed settings and inheritance

- List every preference key with its type, default, permitted levels,
  inheritance and readers. Record where readers disagree, such as the
  main view settings, which skip the global fallback, and the encoding,
  which uses it.
- Add a settings layer over `RDAtlantisWorldPreferences` that resolves
  values and reports their source. Move readers to it one subsystem at a
  time without changing archive contents.
- Decide the intended inheritance for each key that readers currently
  treat differently, and record behavior changes for review.

Exit criteria: editors can show whether a value is inherited, and no
untouched commit creates a character override.

### 4. Editor drafts

- Give the configuration tab base class a draft for each field: the
  starting value, the value shown after loading and the edited state.
  Save only edited fields. Keep edited fields on reload.
- Merge World Variables by entry and Spawns by record and field. Update
  spawn records in place instead of rebuilding the tree. Stop saving
  placeholder parent folders unless the user edits them.
- Make the Address Book commit only editors with edits. Consider
  creating editors when a world is first selected.

Exit criteria: both untouched round-trip tests report no differences,
and every draft-loss test keeps the user's edit.

### 5. Commit model for each surface

- Move simple world tabs to immediate application, using SwiftUI forms
  as the preference panes did.
- Give event, alias and spawn editors explicit sessions with Save and
  Cancel.
- Remove commits on focus loss and selection change once every surface
  has an explicit model.

This increment changes the user interface and needs design review. It
overlaps the Event Editor chained list replacement in the
[Lemuria migration plan](LemuriaMigrationPlan.md).

### 6. Identity-based references and lifetimes

- Replace raw pointers, row indexes and callback contexts in sheets,
  pickers and editors with stable identifiers, resolved when the user
  confirms.
- Tie editor and sheet lifetimes to the world or document they edit.
- Cover the Action Picker, removal confirmations, the MCP Local Editor
  and toolbar items. Coordinate with the deferred
  [MCP editor cleanup](WarningResolutionArchive.md#deferred-mcp-editor-cleanup)
  and the pending Address Book confirmation sheet decision.

### 7. Runtime state separated from configuration

- Move connection statistics, negotiation prompts and identifiers out of
  world configuration.
- Decide whether status bar visibility is configuration or window state.
- Migrate existing archives and keep legacy fixtures. Coordinate with
  [secure coding for archives](DiscoveredBugs.md#adopt-secure-coding-for-archives),
  which changes the same archive code.

## Verification

Each increment changes the assertions of the tests it fixes and adds a
regression assertion for the agreed correction. Run the shared hosted
suite through [`Tests/Smoke/run.py`](../Tests/Smoke/run.py) for every
increment that touches editors or windows.

| Test | Behavior recorded | Expected increment |
| --- | --- | --- |
| `WorldDefaultsTests.testOpeningSpawnEditorResetsHiddenStatusBars` | Spawns resets saved status bars | 1 |
| `WorldDefaultsTests.testFormattingCommitPreservesSavedHighBitCodepage` | Fixed in batch 156 | 1 |
| `WorldDefaultsTests.testGlobalDefaultsCommitResetsStatusBarAndKeepsHighBitCodepage` | Global status bar reset; codepage fixed in batch 156 | 1 |
| `AddressBookTests.testFocusLossCommitOverwritesEveryWorld` | Focus loss rewrites every world | 1 |
| `ApplicationSmokeTests.testSpawnEditorUndoesMainStatusBarToggle` | Main status bar toggle undone | 1 |
| `ApplicationSmokeTests.testSpawnEditorUndoesChildStatusBarToggle` | Child status bar toggle undone | 1 |
| `WorldDefaultsTests.testWorldVariablesRestoresAnExternallyRemovedDictionary` | Removed variables restored | 1 |
| `WorldDefaultsTests.testEventAndAliasTabsRestoreExternallyRemovedCollections` | Removed collections restored | 1 |
| `WorldDefaultsTests.testInfoTabSwitchDiscardsDescriptionWhenWebsiteAlsoChanged` | Info description lost on tab switch | 1 |
| `ApplicationSmokeTests.testLiveReconnectDiscardsWorldInfoDraft` | Info draft lost on reconnect | 2 |
| `ApplicationSmokeTests.testStatusBarToggleDiscardsWorldInfoDraft` | Info draft lost on status bar toggle | 2 |
| `WorldDefaultsTests.testMainTabDiscardsDraftOnConnectionStatsUpdate` | Main draft lost on statistics update | 2 |
| `WorldDefaultsTests.testFormattingTabDiscardsDraftOnUnrelatedUpdate` | Formatting draft lost on unrelated update | 2 |
| `WorldDefaultsTests.testWorldVariablesDiscardsDraftWhenVariablesAreSavedElsewhere` | Variables draft lost when another writer saves variables | 4 |
| `WorldDefaultsTests.testSpawnEditorDiscardsDraftAndReplacesRecordsOnUnrelatedUpdate` | Spawns draft lost and records replaced | 4 |
| `WorldDefaultsTests.testUntouchedWorldAndCharacterCommitsRewriteSavedPreferences` | Untouched world and character commits rewrite values | 1 and 4 |
| `WorldDefaultsTests.testUntouchedGlobalCommitRewritesMainViewDefaultsAndAddsDisplayedDefaults` | Untouched global commit rewrites values | 1 and 4 |

The probe captures are under
`~/Developer/atlantis-captures/2026-12-05-prefs-stale-writes` and
`~/Developer/atlantis-captures/2026-12-05-batch154-roundtrip`.

## Open decisions

- Whether to include the RhostMUSH load in increment 1.
- Whether a removal by another writer wins over in-tab edits to events
  and aliases.
- Which commit model each world tab uses in increment 5.
- Whether status bar visibility is configuration or window state.
