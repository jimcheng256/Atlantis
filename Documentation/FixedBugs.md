# Fixed Atlantis bugs

These entries were moved from [Discovered Atlantis bugs](DiscoveredBugs.md)
after they were fixed or resolved. Each one keeps its investigation notes
and verification evidence. The
[warning resolution archive](WarningResolutionArchive.md) describes the
batches that fixed most of them. Open bugs and the warning suppressions
register stay in [Discovered Atlantis bugs](DiscoveredBugs.md).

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
[separately](DiscoveredBugs.md#mush-editor-text-system-outlives-a-disposable-editor).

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

## Events and Aliases can keep editing a replaced collection

When preferences supplied a replacement collection to an open tab,
the tab adopted it for saving while its embedded editor still displayed
the old collection. An edit changed the old row and was lost on save.
The tabs now give the editor the replacement collection. The hosted
`WorldDefaultsTests.testEventAndAliasTabsEditTheReplacementCollection`
checks the row, action details, and saved edit in both tabs.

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
[World Variables refresh can discard unsaved edits](DiscoveredBugs.md#world-variables-refresh-can-discard-unsaved-edits).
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
Related: [autoshrink review](DiscoveredBugs.md#review-outgoing-url-autoshrink-and-command-rewriting).

**Fixed in [batch 176](WarningResolutionArchive.md#batch-176-outgoing-url-end-offset).**
The standalone filter test reproduced the bug on the old code: it
shortened `…/pat` and left a stray `h` after the TinyURL. The test
passes after the fix.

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
boundaries. See
[Decode multibyte encodings across read boundaries](DiscoveredBugs.md#decode-multibyte-encodings-across-read-boundaries).

Batch 45 makes the save conversions explicit and preserves the existing
preference and restore behavior.

Discussion and investigation notes are in the
[Atlantis codepage conversation](https://chatgpt.com/g/g-p-6b07f61eb230819190a2b3846fb327ff-atlantis/c/6b0a86b4-ca10-83e8-9280-26dac4366fe0).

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
[outgoing URL autoshrink review](DiscoveredBugs.md#review-outgoing-url-autoshrink-and-command-rewriting),
along with HTTPS, asynchronous requests, and failure handling.

**Resolved in [batch 174](WarningResolutionArchive.md#batch-174-shared-url-shortener).**
All three entry points now use one HTTPS helper, so no exception is
needed for App Transport Security. Asynchronous requests remain part of
the autoshrink review.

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

The [shared action creation audit](DiscoveredBugs.md#event-creation-skips-initialization-and-loses-the-world-idle-default)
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

