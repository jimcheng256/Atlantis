# Atlantis warning resolution archive

Consult this archive when reviewing completed work or tracing a regression.
Current scope and verification rules are in the
[workplan](WarningResolutionWorkplan.md). The
[handoff](WarningResolutionHandoff.md) records the verification evidence
for each batch.

## Initial warning baseline

The starting point is `warning-resolution` at `ee9deed`. The fresh Debug build succeeded with
2,182 captured warning lines, including repeats, dependency diagnostics, and
Xcode output. Atlantis source and resource paths accounted for 1,421 lines.
The remaining 63 lines comprise 52 Xcode environment lines, 6 diagnostic
echoes, and 5 pathless build or project diagnostics, including one for Lemuria.

## Prerequisite: optional profile directory

Before the application smoke baseline and the first warning increment,
implement and verify an optional Atlantis profile directory. Keep the
implementation in a separate commit for review.

- Accept `--profile-directory <path>` at startup, before loading preferences,
  archives, or windows. Preserve existing storage behavior when the flag
  is absent. Reject an unusable path before loading profile data.
- Use a dedicated `NSUserDefaults` suite for each profile and resolve
  Atlantis-managed files under the selected directory. Audit direct
  defaults access, Cocoa bindings, SwiftUI storage, and home-relative
  paths for worlds, hotkeys, toolbar events, globals, and default logs.
  The smoke checks cover Atlantis-owned settings. macOS-managed
  settings and AppKit window restoration are outside the checklist.
- Use two temporary profiles for verification. Save a preference and a
  world in the first, relaunch to confirm persistence, and confirm the
  second profile starts without either value. Verify that the isolated
  run leaves the normal Atlantis-owned preferences and archive paths
  untouched.
- Record the effective preference suite and storage paths in the smoke
  capture. Retain the warning capture from `ee9deed` and take a fresh
  capture from the accepted profile-support commit. Compare the two for
  diagnostics introduced by the prerequisite. Use the accepted commit
  for the application smoke baseline and the first increment comparison.

## Completed increment scope

Counts are Atlantis-path warning lines from the original baseline, including repeats.

| Increment | Baseline lines | Mitigation risk and verification |
| --- | ---: | --- |
| 1. Format strings and faulty expressions | 20 | Low to medium effort with potentially important correctness changes. Check format specifiers and literal formatting, including percent signs in input. Isolate real behavior changes such as the HID idle-time length guard and test valid and malformed inputs. |
| 2. Deprecated constants and mechanical cleanup | 384 constants plus eligible items from 106 cleanup lines | Low for confirmed constant aliases, redundant literals, and genuinely unused locals. Verify values and imported types. Move changes with side effects or uncertain equivalence into a later tested batch. |
| 3. Integer narrowing | 318 | Start with local AppKit indexes and counts. Review networking, compression, and other byte or C API boundaries separately. Use the workplan's numeric verification rules and require byte-for-byte results for valid input. |

## First-increment inventory

The 20 captured lines represent nine source sites. The HID guard emits two
diagnostic kinds, and the Open Log diagnostic describes `BOOL` differently
on arm64 and x86_64.

| Source site | Focused verification |
| --- | --- |
| `Utility Classes/HIDIdleTime.m:45` | Verify valid data and number paths. Specify expected results for short and oversized payloads as a separate correction to the ineffective guard. |
| `Utility Classes/RDStringPattern.m:192` | Exercise the invalid-regex path with percent signs and inspect the logged message. |
| `Event System/Actions/Action-OpenLog.m:313` | Check the Options button for log types with and without options on editor load and after switching types. |
| `Event System/AtlantisState.m:82`, `Event System/Conditions/Condition-ComputerIdle.m:37`, `Worlds/RDAtlantisWorldInstance.m:754` | Verify intended units and precision for the `NSTimeInterval` arguments, including fractional values. |
| `MCP System/MCPMessage.m:224` | Verify the integer type and the field's role. Compare exact encoded bytes if it goes on the wire. |
| `Preferences/World/WorldSpawnEditor.m:960`, `Worlds/AddressBook.m:789` | Verify the displayed messages preserve literal percent signs and interpolated text. |

### First-increment behavior

- HID idle-time decoding still accepts numeric values and exact eight-byte
  payloads. It now returns zero for short or oversized payloads and uses a
  bounded copy. This also removes the warning for the deprecated copy method.
- Invalid regex diagnostics and both confirmation messages preserve percent
  signs in interpolated text. The Open Log editor reads the log format's
  boolean capability directly. The hosted test exercises its Options button
  on initial load, after switching formats, and when refreshing the editor.
- `world.connected` reports completed seconds and retains the offline
  sentinel `-1`. The Computer Idle description retains fractional seconds
  from its configured threshold.
- The MCP session key uses whole seconds since the Foundation reference
  date and is cached as before. Multiline data tags retain their prefix and
  minimum four-digit lowercase hex format. The formatter now uses the
  full-width counter, so the tag continues growing beyond 32 bits.

See the [handoff](WarningResolutionHandoff.md#first-increment-results) for
the verification record.

Run the standalone format tests with full Xcode selected. They compile
the production format expressions and MCP encoder into a temporary
process. The original seven tests included two confirmation alert cases.
`e3d4574` removed the Spawn editor case when it replaced that sheet.
Batch 166 (`b99e752`) replaced the Address Book's
`alertWithMessageText:` call, which left the remaining alert case with
no call to read, so it was removed later. Five tests remain. The current
confirmation sheets set their informative text directly, without a
format string.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_warning_formats.py -v
```

## Second-increment scope

- Replace numeric AppKit aliases for control state and size, modal
  responses, mouse and keyboard events, and modifier masks.
- Simplify redundant immutable string literals and remove the unused
  `slashIndex` local in `UKCreateDictionaryFromXML`.
- Review nullability and symbol visibility annotations with the API
  contracts increment.

### Deferred pasteboard migration

The plain-text type migration was completed in
[batch 95](#batch-95-plain-text-pasteboard-types).

- During deprecated API replacements, add a standalone test in
  `Tests/WarningResolution` using a uniquely named pasteboard in the current user
  session. Write with each of `NSStringPboardType` and
  `NSPasteboardTypeString` and read with both. Assert exact text, including
  Unicode and line breaks. For the MUSH editor, also assert that the
  custom `RDTextType` bytes survive alongside the plain-text representation.
- Use those results to migrate the input-copy action, output-copy action,
  and MUSH editor together. Preserve legacy compatibility for any reader
  that loses access. Rerun the standalone checks and the application smoke
  suite, and record the results in the handoff.

### Deferred MCP editor cleanup

- Use a synthetic MCP edit message in a hosted test in the current user
  session. Check the editor title and contents, exercise Send and Close,
  and trace controller ownership through window close. Capture the Send
  response in a test fixture.
- If the existing lifetime is sound, discard the unused initializer
  result explicitly while preserving the call and ownership. If the
  ownership needs correction, give it a separately reviewed change with
  lifecycle coverage. Rerun the hosted checks and application smoke suite,
  and record the results in the handoff.
- [Batch 153](#batch-153-mcp-local-editor-loader) completed the loader
  and unused-result cleanup and kept the existing lifetime, which is not
  sound. The ownership change is proposed in
  [Discovered Bugs](DiscoveredBugs.md#mcp-local-editor-remains-open-when-its-world-closes).

## Third-increment batches

The first batch covers the Action and Condition picker sheet callbacks.
Read the signed AppKit selection index directly and check it against the
backing array count before dispatching. Verify ordinary selections, wide
indexes, missing selections, and out-of-range indexes independently of
the hosted application. The sheet callback test is available at
`8e468c5`. Batch 163 removed the callbacks and their tests.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_picker_indexes.py -v
```

The second batch covers the World Configuration tab commit and Open Log
format selection and restoration. Preserve full-width selections and
verify that a missing or out-of-range selection leaves the current
configuration alone. Use synthetic indexes above the 32-bit range.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_editor_indexes.py -v
```

The third batch covers the log-closing table. Match AppKit's data-source
signatures and verify row counts, zero-based labels, metadata lookups,
and closing the selected log with ordinary and synthetic wide indexes.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_log_closer_indexes.py -v
```

The fourth batch covers the User Variables table in World Configuration.
Match AppKit's signed row count and row parameters, and keep the index used
to select and edit a newly added variable at full width. Verify empty,
ordinary, and synthetic wide tables, and use the hosted editor to check
selection before and after adding a variable.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_user_variable_indexes.py -v
```

The fifth batch covers the Highlights table in World Configuration.
Use AppKit row types for data-source callbacks and edits to the selected
row. Check the array's missing-index sentinel before selecting an added
highlight. Validate the pattern popup selection before converting it
to the stored pattern type. The hosted editor verifies selection after
Add and the removal confirmation flow.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_highlight_indexes.py -v
```

The sixth batch covers click hit testing in the shared outline view used
by the Address Book and Spawn editor. Keep AppKit row and column indexes
at full width. Forward clicks outside a row or column to AppKit without
calling the delegate. Verify ordinary, wide, and missing indexes with
the standalone probe and check delegate dispatch in the hosted Spawn
editor.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_outline_click_indexes.py -v
```

The seventh batch covers the Spawn editor outline data source, selection
refresh and restoration, and selection and editing of an added spawn.
Verify child counts and indexes, wide rows, and missing selections.
Use the hosted editor to check that an added child stays selected when
renaming it reloads the outline. The removal sheet's row context and
the pattern and exception tables have their own warning sites.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_spawn_outline_indexes.py -v
```

The eighth batch covers the Spawn editor's pattern and exception tables.
Match AppKit's row count and row parameters. Verify reads and edits at
ordinary and wide indexes, check the missing index when adding a row,
and validate the selection before copying the list for removal. Use
the hosted editor to verify adding, editing, and removing a row in
both tables.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_spawn_pattern_indexes.py -v
```

The ninth batch covers the row passed to the Spawn removal sheet.
Preserve the signed AppKit index across the callback and retain its
context until the callback releases it. Verify ordinary and wide rows,
canceling, missing selection, and a detached editor. Use the hosted
editor to check both buttons on the actual sheet.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_spawn_removal_indexes.py -v
```

The tenth batch covers the Address Book outline data source. Match
AppKit's child count and child index types for worlds and characters.
Verify ordinary, wide, missing, and out-of-range indexes, and exercise
expansion and collapse in the hosted Address Book with a disposable
world collection.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_address_book_outline_indexes.py -v
```

The eleventh batch covers Address Book selection, reload, and editor tab
restoration. Keep row and tab indexes at AppKit width and restore a tab
only when the destination contains that index. Verify missing and wide
selections independently and switch between a world and character in
the hosted editor.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_address_book_selection_indexes.py -v
```

The twelfth batch covers the Address Book rows selected by Add World,
Add Character, and Focus World. Verify ordinary and wide row indexes
and preserve the current selection when AppKit cannot resolve a row.
Exercise the three actions with a disposable hosted world collection.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_address_book_action_indexes.py -v
```

The thirteenth batch covers the Address Book connection column and
lookup of an existing configuration tab. Keep both indexes at full
width and honor the missing lookup sentinel. Verify in the hosted
Address Book that the connection column is first and that adding a
character creates one editor tab even when the editor is installed twice.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_address_book_lookup_indexes.py -v
```

The fourteenth batch covers the Event Editor table data-source callbacks.
Match AppKit's row signatures and validate the row before converting it
for EventCollection. Exercise ordinary edits and invalid rows in the
hosted editor.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_table_indexes.py -v
```

The fifteenth batch covers Event Editor `moveUp:` and
`moveDown:`. At `c3ae6e1`, the six sites in `Event Configuration Kit/EventEditor.m`
are at lines 257, 266, 275, 286, 295, and 304. Characterize both condition
and action moves before editing. Cover ordinary and wide indexes,
missing or out-of-range selected rows, missing chain items, and the
first and last positions. Verify that a successful move sends the same
destination to the event model and its chain view.

A synthetic probe against the original `BaseEvent` move implementations
showed that moving from `INT_MAX + 1` to `INT_MAX` passes an out-of-bounds
source to the array exchange. Both the event model and Lemuria's
`RDChainedListView` store the source index in an `int`. The Event Editor
now validates its selected AppKit row before lookup and requires both
positions to fit in `int` before dispatching either move. This preserves
the shared selectors and prevents the invalid exchange from the editor.
Lemuria's underlying issue is tracked in `DiscoveredBugs.md` in its checkout.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_move_indexes.py -v
```

The sixteenth batch covers the Event Editor Conditions tab lookups in
`awakeFromNib`, `setForEventType:`, and `resynchChainedView`. The original
code narrowed AppKit's `NSNotFound` to `-1`, skipping the restoration
branch after returning to an event that supports conditions. Keep each
lookup in `NSInteger` and update the tab view style when a row selection
removes or restores the Conditions tab. The hosted editor verifies both
explicit event-type changes and table selection changes with real event
types. The standalone probe exercises the actual event-type setter and
asserts tab presence and style.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_tab_indexes.py -v
```

The seventeenth batch covers Event Editor table hit testing in
`eventDoubleClicked:` and `enableEvent:`. At `968d412`, the four Atlantis
warning sites in `Event Configuration Kit/EventEditor.m` are at lines 439,
440, 472, and 473. Characterize ordinary hits, misses, and synthetic
wide rows and columns before changing the actions. The original sent a
missing column to the array lookup, which raised a range exception.
Both actions now validate the signed hits before any column or event lookup.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_hit_indexes.py -v
```

The eighteenth batch covers Event Editor `moveEventUp:` and
`moveEventDown:`. At `06df675`, the two warning sites in the Atlantis
target are in `Event Configuration Kit/EventEditor.m` at lines 497
and 520. Characterize selection, responder reset, and model and table
destinations before widening the selected row. The original could truncate
a wide row onto a different event and reorder it. Validate the selected
row and destination before handing them to the collection, and preserve
the responder reset and selection of the destination. The hosted test
checks both move directions and both endpoints in the actual editor.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_reorder_indexes.py -v
```

The nineteenth batch covers Event Editor `removeCondition:` and
`removeAction:`. At `a3cc2b1`, the two warnings in the Atlantis target
are in `Event Configuration Kit/EventEditor.m` at lines 621 and 672.
Characterize event selection, chain lookup, model removal, and view
redraw before changing these actions. Lemuria's `positionOfItem:`
returns `UINT_MAX` for a missing item. The original Atlantis comparison
with `NSNotFound` missed that sentinel and could raise a range exception.
Validate the selected AppKit row, reject the sentinel, and check the
position against the model array. Redraw the action chain after removing
an action, which previously invalidated the condition chain.
The Lemuria lookup issue is tracked in `DiscoveredBugs.md`.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_chain_removal_indexes.py -v
```

The twentieth batch covers the remaining Event Editor selected-row
consumers used during refresh, condition mode changes, additions, and
event removal. At `ae0c0fb` the five warnings in
`Event Configuration Kit/EventEditor.m` are at lines 321, 584, 590, 600,
and 652. Validate AppKit rows before converting them for the collection.
This also prevents the event removal path from truncating a wide row to
another event. A missing or invalid condition mode leaves the existing
mode intact.

The separate object initialization bug is recorded in
[Discovered bugs](DiscoveredBugs.md#event-creation-skips-initialization-and-loses-the-world-idle-default)
for follow-up outside warning resolution.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_selected_rows.py -v
```

The twenty-first batch covers positioned extra-data columns in the
Event Editor. At `7a7d79f`, the Atlantis warning in
`Event Configuration Kit/EventEditor.m` is at line 760. AppKit's
column lookup returns `-1` for an absent column and moving an invalid
source or destination raises an exception. Characterize normal and
synthetic column positions before editing. Keep the lookup at AppKit
width and check both indexes against the table column count before
moving the column.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_column_indexes.py -v
```

The twenty-second batch covers EventCollection count and index contracts. At
`d0c3e80`, the Atlantis warnings in `Event Configuration Kit/EventCollection.m`
are at lines 70, 80, and 85. A probe using the production methods showed
that a synthetic count of `INT_MAX + 1` becomes negative, a missing event
sends row `UINT_MAX` to the table, and a move from row 4,294,967,297
uses row 1 as its source. A count-only change restored the count, but
allowed the editor to accept row 4,294,967,297 and narrow it to row 1 at
the collection lookup. Probe sources and logs are in
`/tmp/atlantis-event-collection-review.PQiDI6`.

Use a signed full-width count for AppKit and unsigned full-width
collection positions for lookup and exchange. Preserve `NSNotFound`
and validate selection against the count before passing a signed row
to AppKit. Keep the Objective-C selectors and archive keys. The
standalone probe exercises the production collection and editor
together. The hosted editor also verifies that selecting a missing
event preserves its current selection.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_collection_indexes.py -v
```

The twenty-third batch covers the source positions in the two BaseEvent
move methods. At `e4e4610`, the Atlantis warnings in
`Event System/BaseEvent.m` are at lines 175 and 204. A synthetic source
of `INT_MAX + 1` became an invalid array index. A source of `UINT_MAX + 2`
could alias the destination at index 1 and suppress a valid exchange.
Retain the array's full-width source and keep the signed destination
contract used by the editor. The editor still checks both positions
before dispatching a move to Lemuria.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_base_event_move_indexes.py -v
```

The twenty-fourth batch covers the collected-conditions editor. At
`9676ce1`, the Atlantis warning in
`Event System/Conditions/Condition-CollectedConditions.m` is at line 138.
Keep the AppKit popup index signed and change the mode only for
Any or All. The original treated a missing menu selection as All.
The removal action also recognizes Lemuria's `UINT_MAX` missing
position and verifies the array bound before removing either item.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_collected_condition_indexes.py -v
```

The twenty-fifth batch covers
Computer Idle's time comparison and the idle-time helper's seconds
conversion. At `1856fb5`, the Atlantis sites are
`Event System/Conditions/Condition-ComputerIdle.m:140` and
`Utility Classes/HIDIdleTime.m:57`.

The live condition reads HID idle nanoseconds and shifts right by 30,
which divides by 1,073,741,824. The extracted conversion reports 558
seconds for 600 seconds of actual idle time. A configured 600-second
threshold first matches at 644.2450944 seconds. A subprocess exercising
the condition's eight-byte read with a one-byte datum aborted on a
Core Foundation range assertion. The separate helper already checks
the data size, but its initializer skips `IOIteratorNext` on a successful
match with a valid iterator. A stubbed IOKit success reproduced zero
iterator advances and a zero registry entry.

The replacement condition uses the repaired `HIDIdleTime` reader.
It advances a valid iterator after a successful match and releases
owned IOKit and Core Foundation objects. The reader accepts exactly
eight bytes or an exact nonnegative integer and reports failures
separately from a zero reading. The condition compares actual seconds,
including fractional thresholds, and a failed read leaves it unsatisfied.
The stored threshold remains in seconds under the same archive key.
Baseline probe sources and logs are in
`/tmp/atlantis-computer-idle-review.hs5XtN`.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_computer_idle_reader.py -v
```

The twenty-sixth batch covers the String Match and Variable Match
pattern popups. At `0919fb7` the narrowing sites are at line 156 in
`Condition-StringMatch.m` and line 145 in `Condition-VariableMatch.m`.
Both actions retain the full-width menu selection and validate it
against the four pattern types before conversion. The original could
replace an existing pattern with an invalid type or truncate a wide
index to a different choice.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_condition_pattern_indexes.py -v
```

The twenty-seventh batch covers the Negated Condition child-class
lookup and popup selection. At `c621709`, the two warning sites in
`Event System/Conditions/Condition-Negate.m` are at lines 75 and 128.
The baseline regression probe truncated a synthetic index of
4,294,967,297 to index 1 in both directions and attempted to restore a
missing class at index -1. The fix preserves wide lookup and popup
indexes, skips restoration for a missing class, and bounds-checks the
popup index against the class array before lookup. The regression probe
failed on the original source and passed on the revision.

The fresh universal Debug comparison removed both narrowing sites, one
per architecture, with no new source diagnostics.
The capture in `/tmp/atlantis-negate-verified.rnD965` has 785 Atlantis warning lines
and 1,494 total. All 93 standalone tests, the numeric alias check,
and all 68 hosted smoke tests passed.

The twenty-eighth batch covers the Text Spawn copy/move menu and
attributed-text range. At `fdd69ca`, the two narrowing sites are at
lines 96 and 138 in `Event System/Actions/Action-TextSpawn.m`. The
original truncated a synthetic length of 4,294,967,297 UTF-16 code
units to 1 and treated the synthetic selection 4,294,967,296 as Copy.
Use the native Cocoa widths for both values. The same focused probe
failed on the original and passed on the revision. It checks Copy,
Move, missing selection, a wide index, empty text, and the ranges and
values written for both spawn attributes.

The fresh universal Debug comparison removed both narrowing sites on
each architecture with no new source diagnostics. The capture in
`/tmp/atlantis-text-spawn-verified.NVpOJe` has 781 Atlantis warning
lines and 1,490 total. All 94 standalone tests, the numeric alias check,
and all 68 hosted smoke tests passed.

The twenty-ninth batch covers the Set Variable action's scope popup.
At `c4ff8d6`, the narrowing site is at line 124 in
`Event System/Actions/Action-SetTempVar.m`. The popup uses rows 0–2
for `temp.`, `worldtemp.`, and `userconf.`. The original callback
replaced the stored scope with -1 or 3 for invalid selections, and
wrapped the synthetic index 4,294,967,297 to the world scope. The fix
checks the native-width index before storing the integer scope.
The regression probe verifies that rejected selections preserve the
saved scope and that valid scope values round-trip under the existing
archive key. It also checks restoration of the legacy -1 value and
the default when older archives omit the key.

The fresh universal Debug comparison removed the narrowing site for
both architectures with no new source diagnostics. The capture in
`/tmp/atlantis-set-variable-scope.z05WBy` has 779 Atlantis
warning lines and 1,488 total. All 96 standalone tests, the
numeric alias check, and all 68 hosted smoke tests passed.

The thirtieth batch covers the log export progress count. At
`a671957`, `Log System/RDLogOpener.m:157` narrows the scrollback
count from `NSUInteger` to `unsigned int`. The label displays
negative counts starting at 2³¹, and the progress maximum wraps at
2³². Preserve the Cocoa count width and format the label as unsigned.
The focused probe checks zero, 42, 2³¹, and 2³² + 1 against both the
label and the progress maximum.

The probe failed on `a671957` and passed after the fix. The fresh
universal Debug build removed the narrowing warning on arm64 and
x86_64 with no new source diagnostics. The build had 777 Atlantis
warning lines and 1,538 total, including 52 Xcode environment warnings.
All 97 standalone tests, the numeric alias check, and all 68 hosted
smoke tests passed.

Batch 31 covers formatted-log wrapping. The narrowing warning at
`Log System/RDFormattedText.m:345` is in the formatted-log wrapping
loop. A probe of the production method with `abcdef` confirmed that
margin 4 and indent 2 emit `abc-` followed by `  ef`, dropping
`d` at the hard wrap. Margin 4 and indent 4, or margin 11 with
timestamps enabled, raise `NSInvalidArgumentException` because the
available width is zero and subtracting the hyphen width underflows.
The fix keeps UTF-16 units for the margin and uses Foundation's
composed-character boundaries for breaks. Hard wraps resume at the
first source character beyond the slice. When the margin leaves no
usable width, the writer emits the remaining text unwrapped. When a
whole grapheme cannot fit alongside a hyphen, the writer emits the
grapheme whole and omits the hyphen.

The focused probe in
`Tests/WarningResolution/test_formatted_log_wrap.py` runs the same
production writer against the original and revised code. It checks
exact UTF-8 output for soft and hard wraps, unusable and one-unit
widths, timestamp prefixes, and surrogate pairs, combining marks,
and joined emoji. Nine of its eleven cases failed on `fe59a1c`.
All eleven pass after the fix.

The fresh universal Debug build removed the narrowing warning on
arm64 and x86_64 without adding source diagnostics. The capture has
775 Atlantis warning lines and 1,536 total, including 52 Xcode
environment warnings. All 98 standalone tests and the numeric alias
check passed. All 68 hosted smoke tests passed on Intel.

Batch 32 covers the settings dialogs in `RDFormattedText.m:132` and
`RDHTMLLog.m:182` at `6f2c8bd`. They both accept the dialog's own
response code 1 and keep existing options for other responses.
The 32-bit local converted synthetic responses `4294967297` and
`-4294967295` into 1, applying settings for an unrelated response.
Use `NSModalResponse` from AppKit for both results. The same focused
probe verifies acceptance, cancellation, abort, and both wide
responses before and after the change.

The fresh universal Debug build removed both warnings on arm64 and
x86_64 with no new source diagnostics. The capture has 771 Atlantis
warning lines and 1,532 total, including 52 Xcode environment
warnings. All 99 standalone tests and the numeric alias check passed.
All 68 hosted smoke tests passed on Intel.

Batch 33 covers the log save panel. At `00bea17`, the legacy
overwrite alert at `RDLogOpener.m:329` narrowed `NSModalResponse`
to `int`. An isolated probe of
the production save-panel delegate with a fake file manager confirms
that a synthetic response of `4294967297` selects Replace. It also
shows that ordinary Replace removes the original file during filename
validation, before the logger opens it, and ordinary Append returns
the filename even when moving the existing log fails. The save
completion ignores the result of the move back into place and has no
recovery on failure to open the logger. The original probe source
and output are in `/tmp/atlantis-log-modal.dnvcYz`.

The save-panel completion now uses the final URL and full-width modal
responses. For an existing regular file, Atlantis asks for an explicit
action, with Cancel as the default. Append opens the confirmed file
in place and validates the descriptor's identity. Replace prepares
and flushes the new logger in a private sibling file. It then swaps
the two names atomically. The logger keeps the prepared descriptor,
and Atlantis removes the displaced file only after confirming its
identity and metadata. If a competing change is detected after the
swap, Atlantis attempts to restore the displaced file and reports its
recovery path if restoration fails. New log files use exclusive
publication so a file that appears during preparation stays intact.
The logger uses cooperative locks to reject save-panel operations on
an active log. The existing event action opens files without truncating
them and reports an open failure before registering the logger.

The overwrite-response probe checks that Cancel, an abort, and an
unexpected wide response authorize no operation. Hosted tests use
disposable files and assert exact bytes before and after preparation,
on a failed preparation, and on an actual failed swap with an
immutable original. They also cover an intervening writer, exclusive
creation, append in place, a missing append target, an active log,
and cleanup after an unrelated file takes the staging name.

The fresh universal Debug build removed 12 warning sites across
arm64 and x86_64, with no new source diagnostics. It has 747 Atlantis
warning lines and 1,508 total. All 100 standalone tests, the numeric
alias check, and all 75 Intel hosted smoke tests passed on the final
run. The first hosted run passed the log cases but failed
`RDAtlantisSpawnTests.testCommittedInputAddsPrefixOnce`, which passed
on rerun.

Batch 34 covers the world editor's Keepalive popup. At `1969b9a`,
`Preferences/World/WorldMainEditor.m:161` and `:226` narrowed
AppKit's selected index to an `int`. Both save paths persisted
missing selection as `-1`, and a synthetic index of `4294967297`
was saved as row 1. The popup now validates the native-width
selection before saving, and final commit calls the same action.
Restoration checks saved values at native width and displays the
existing row-0 default for invalid or absent values. The preference
key, valid mode values, and Telnet consumers retain their existing
contract.

The focused `Tests/WarningResolution/test_world_keepalive_selection.py`
probe checks both save paths and restoration for rows 0–3,
missing and out-of-range selections, a synthetic wide value, and an
absent preference. The same assertions failed on `1969b9a` and
passed on the revision.

The fresh universal Debug build removed both warning sites on arm64
and x86_64 and added no source diagnostics. It has 743 Atlantis
warning lines and 1,504 total. All 101 standalone tests and the
numeric alias check passed.

All 76 hosted smoke tests passed on Intel, including the pending
spawn input diagnostic test in the working tree.

Batch 35 covers the world editor's Server Type popup. At `cc48db6`,
`Preferences/World/WorldMainEditor.m:260` and `:270` narrowed the
selected index to an `int`. Both save paths persisted missing
selection as `-1`. A synthetic index of `4294967297` selected
the MUD mode and, in the change handler, set its 500-line scrollback
default. Both paths now share native-width selection validation.
Invalid or absent saved values display the nib's row-0 default.
Only a valid MUD selection in the change handler initializes
scrollback, and it preserves an existing value. Character editors
continue to leave these world-level preferences alone.

The focused `Tests/WarningResolution/test_world_server_type_selection.py`
probe checks valid, missing, out-of-range, and wide values through
both save paths and restoration. It also checks the MUD scrollback
default, preservation of an existing override, and character editing.
The same assertions failed on `cc48db6` and passed after the fix.

The fresh universal Debug build removed both warning sites on arm64
and x86_64, with no new source diagnostics. It has 739 Atlantis
warning lines and 1,500 total. All 102 standalone tests and the
numeric alias check passed. All 76 hosted smoke tests passed on Intel,
including the pending spawn input diagnostic test in the working tree.

Batch 36 covers the world editor's startup checkbox and popup.
At `cdd43e7`, the six narrowing warnings in
`Preferences/World/WorldMainEditor.m` are at lines 134, 136, 170,
173, 255, and 257. A missing or out-of-range popup index previously
enabled autoconnect, and a checkbox value of `4294967297` was
treated as On. Both actions and final save now use native-width
AppKit values and share preference writes. When the checkbox is
On, the popup must select row 0 or 1. Invalid selections preserve
the saved mode. Open sets only auto-open, and Open and Connect sets
autoconnect while retaining the existing auto-open value. Turning
the checkbox off clears both flags. The startup code gives
autoconnect priority for both worlds and characters.

The production-method probe exercises both actions and the startup
part of final save across 72 cases. Twenty-nine failed on
`cdd43e7`, and all pass after the fix.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_world_autoconnect_selection.py -v
```

The fresh universal Debug build removed all six sites on arm64 and
x86_64 without adding app diagnostics. Atlantis app warnings fell
from 739 to 727, with 63 distinct narrowing sites remaining. Lemuria
stayed at 698. The hosted build log additionally includes 30
test-target warning lines. All 103 standalone tests, the numeric
alias check, and all 76 Intel hosted smoke tests passed.

Batch 37 covers the SSL checkbox in the world editor's final save.
At `3ec19ea`, `Preferences/World/WorldMainEditor.m:216` narrowed
`NSControlStateValue` to `int`. The final save treated the synthetic
state `4294967297` as On while the interactive action saved false.
The final save now uses that same action when the checkbox is enabled.
A disabled checkbox still clears the local SSL override so preference
inheritance can apply. The focused probe exercises both paths,
including Off, On, Mixed, a wide value, and disabled inheritance. It
failed on the original save and passes after the change.

Certificate trust for direct TLS is tracked as
[separate work](DiscoveredBugs.md#review-certificate-trust-for-direct-tls-connections).

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_world_ssl_selection.py -v
```

The fresh arm64 and x86_64 Debug build removed the warning on both
architectures. Atlantis app warning lines fell from 727 to 725. The
hosted build captured 755 Atlantis warning lines and 1,463 total,
with no new source diagnostics. All 104 standalone tests, the
numeric alias check, and all 76 Intel hosted smoke tests passed.

Batch 38 covers quit confirmation with connected worlds.
At `e3b5fa6`, `Core/RDAtlantisMainController.m:1422` narrowed
AppKit's `NSModalResponse` to `int`. The legacy alert constructor
uses the `NSAlertDefaultReturn` family, as documented by the SDK.
The old delegate proceeded on an abort, an alert error, or an
unexpected response, including a wide value that aliases Quit.
The delegate now uses the full-width response and disconnects
worlds only for the alert's exact Quit response. Escape still
cancels, and quitting without connected worlds needs no alert.

The focused probe compiles the production termination delegate
and verifies its reply, save, disconnect, and alert calls.
The original failed for three unexpected responses, and all
twelve cases pass after the fix.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_quit_confirmation.py -v
```

The fresh universal Debug build removed the narrowing on arm64 and
x86_64. The existing legacy response deprecation now names
`NSAlertDefaultReturn`. The hosted build captured 753 Atlantis warning
lines (723 app lines) and 1,461 total. All 105 standalone tests, the
numeric alias check, and all 76 Intel hosted smoke tests passed.

Batch 39 covers the stored startup version. At `8d2b650`,
`Core/RDAtlantisMainController.m:271` narrowed the value returned by
`integerForKey:` to `int`. A synthetic stored version of `4294967296`
became zero and reached the standard preferences reset. Use
`NSInteger` for the stored value and retain the zero-version
reset and named-profile guard. The focused test uses a disposable
defaults suite and intercepts the reset branch. The original failed
for the synthetic version and the revised guard passes all ten
cases, including explicit zero and a missing version with other
settings present.

Future investigation of old preference formats and a possible reset
prompt is tracked in [Discovered Bugs](DiscoveredBugs.md#investigate-the-zero-version-startup-preferences-reset).

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_startup_version.py -v
```

The universal Debug build removed the narrowing on both architectures
with no new source diagnostics. It captured 751 Atlantis warning lines
(721 app lines) and 1,459 total. All 106 standalone tests, the numeric
alias check, and all 76 Intel hosted smoke tests passed.

Batch 40 covers the Action and Condition registry count getters.
At `1305f4e`, both methods narrowed the backing array's
`NSUInteger` count to `unsigned` at line 50 of `ActionClasses.m`
and `ConditionClasses.m`. The selectors have no in-tree callers.
The declarations and implementations now return `NSUInteger`.
The focused test compiles each getter against its actual header and
checks the runtime return width and empty, ordinary, and wide counts.
Both baseline getters returned 1 for a synthetic count of 4294967297.
Both revised getters return the full count.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_registry_counts.py -v
```

The universal Debug build removed both narrowing warnings on arm64
and x86_64 with no new source diagnostics. It captured 1,455 warning
lines, including 747 Atlantis lines after rejoining a split compiler
diagnostic. All 107 standalone tests, the numeric alias check, and
all 76 Intel hosted smoke tests passed.

Batch 41 covers view-weight path splitting. At `b3ed18e`,
`Core/RDAtlantisMainController.m:873` narrowed the start of the spawn
substring from `NSUInteger` to `int`. Keep the start at Foundation
range width. The focused probe verifies real root, nested, and unknown
paths, plus a synthetic separator beyond the 32-bit boundary. Only the
wide path fails on the original. The revised method passes all cases,
including the existing zero result without a live instance and the lack
of a saved preference lookup.

The unreachable saved world-weight fallback is tracked
[for later investigation](DiscoveredBugs.md#investigate-the-unreachable-saved-view-weight-fallback).

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_view_weight_range.py -v
```

The universal Debug build removed the warning on arm64 and x86_64,
with no new source diagnostics after normalizing the split diagnostic
in the baseline. It captured 745 Atlantis warning lines (715 app lines)
and 1,453 total. All 108 standalone tests, the numeric alias check,
and all 76 Intel hosted smoke tests passed.

Batch 42 covers the Dock badge active-view count. At `8b64b19`,
`Core/RDAtlantisMainController.m:1777` narrowed the count to `int`.
The badge disappeared at synthetic counts of 2³¹ and 2³², and 2³² + 1
displayed as 1. Preserve the collection's `NSUInteger` count and format
it as unsigned decimal. The focused probe compares exact labels and
checks the existing inactive-only and visible-window rules without
changing system settings. The expected wide labels fail on the
baseline and pass after the fix.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_dock_badge_count.py -v
```

The universal Debug build removed the warning on arm64 and x86_64,
with no new source diagnostics. It captured 743 Atlantis warning lines
(713 app lines) and 1,451 total. All 109 standalone tests, the numeric
alias check, and all 76 Intel hosted smoke tests passed.

Batch 43 covers the four range conversions in `expandWithDataIn:`.
At `c340f8a`, lengths and range endpoints narrowed to 32 bits. The
synthetic wide template probe reproduced the resulting incorrect
substring ranges and now verifies the exact expanded text.

The batch also resolves the two behavior issues found in the parser.
An unresolved bare name of one to four UTF-16 code units falls back
to the temporary variable store after checking event data. A successful
fallback logs a warning. Missing names use the normal unknown-variable
message. Negative limits log a warning and disable truncation. Positive
limits count extended grapheme clusters and append three dots only when
they omit text. The limit is independent of font and display width.
The focused probe checks both warnings, lookup precedence, and exact
UTF-8 output for ASCII, combining marks, flags, and joined emoji.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_expansion_short_variables.py -v
```

The fresh universal Debug build removed all four narrowing sites on
arm64 and x86_64. It captured 735 Atlantis warning lines (705 app
lines) and 1,443 total, with no new source diagnostics. All 110
standalone tests, the numeric alias check, and 76 Intel hosted smoke
tests passed.

Batch 44 covers `NSString` line counting. At `a65b35e`,
`Extensions/NSStringExtensions.m:110` narrowed the string length
before scanning for newline characters. A synthetic length of 2³²
skipped the scan. The method has no in-tree callers. Its declaration,
loop, and result now use `NSUInteger`. Empty strings still return 1,
and a newline at the final position is excluded. The focused probe
checks those rules, CRLF, Unicode text, the declared return width,
and whether scanning starts for a synthetic wide string.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_string_line_count.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 733 Atlantis warning lines
(703 app lines) and 1,441 total. All 111 standalone tests, the numeric
alias check, and all 76 Intel hosted smoke tests passed.

Batch 45 covers the three codepage save conversions in the World
Formatting editor. At `324c476`, the selected menu tag narrowed at
lines 341, 466, and 632 of `WorldFormattingEditor.m`. All three
paths now share an explicit conversion to the existing unsigned
32-bit preference. The same probe passed before and after for
autodetect, UTF-8, UTF-16BE, a synthetic wide tag, a negative tag,
no selection, and removal when using inherited defaults. The
[codepage restore bug](DiscoveredBugs.md#restore-saved-codepages-with-high-bit-ids)
and the linefeed settings are outside this save conversion.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_codepage_saves.py -v
```

The fresh universal Debug build removed all three narrowing sites on
arm64 and x86_64, with no new source diagnostics. It captured 727
Atlantis warning lines (697 app lines) and 1,435 total. All 112
standalone tests, the numeric alias check, and all 76 Intel hosted
smoke tests passed.

Batch 46 covers the linefeed popup action and the inherited-defaults
toggle in World Formatting. At `9d8209b`, both paths narrowed the
AppKit row before saving it. The popup and preference use row 0 for LF
and row 1 for CRLF. The editor restores the saved row, falling back
to inherited settings and then LF when there is no saved value. The
world reads the value as a boolean when choosing the outbound terminator.
Both save paths now validate the full-width index, preserve the prior
preference for invalid selections, and remove the override when using
inherited defaults. The focused probe confirms that both original paths
saved missing and out-of-range indexes, and that 2³² and 2³² + 1
aliased the valid rows. The same assertions pass after the fix.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_linefeed_saves.py -v
```

The fresh universal Debug build removed both sites on arm64 and x86_64
with no new source diagnostics. It captured 723 Atlantis warning lines
(693 app lines) and 1,431 total, with 46 distinct Atlantis narrowing sites.
All 113 standalone tests, the numeric alias check, and all 76 Intel hosted
smoke tests passed.

Batch 47 covers the MUSH Text Editor format tag at restoration, save,
and export dispatch. At `baf24e6`, three conversions narrowed the
native-width defaults value or AppKit cell tag. The focused probe
verifies exact export bytes for the four configured formats and
checks the restored and saved tags. A synthetic tag of 2³² + 2
previously aliased the `ansi()` format at all three sites. The revised
paths carry the full tag, so it follows the existing unknown-tag
dispatch. The palette lookup and
[export color behavior](DiscoveredBugs.md#preserve-color-across-mush-ansi-function-export-runs)
are deferred together.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_mush_format_tags.py -v
```

The fresh universal Debug build removed all three sites on arm64 and
x86_64 with no new source diagnostics. It captured 717 Atlantis warning
lines (687 app lines) and 1,425 total, with 43 distinct Atlantis
narrowing sites. All 114 standalone tests, the numeric alias check,
and all 76 Intel hosted smoke tests passed.

Batch 48 covers the Carbon modifier mask used by application hotkey
dispatch. The converter maps five AppKit flags to fixed Carbon bits
whose combined value fits the `int` parameter accepted by both hotkey
dispatchers. The conversion at the dispatch boundary is now explicit.
The same focused probe passed before and after for all 32 combinations
of the mapped flags, with and without Caps Lock, Numeric Pad, and Help.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_application_modifier_mask.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics after rejoining a split diagnostic.
It captured 715 Atlantis warning lines (685 app lines) and 1,423 total,
with 42 distinct Atlantis narrowing sites. All 115 standalone tests,
the numeric alias check, and all 76 Intel hosted smoke tests passed.

Batch 49 covers the legacy toolbar icon picker's modal response in
`ToolbarUserEvent.m`. The panel returns `NSInteger`, and Atlantis now
compares it at the full `NSModalResponse` width. The focused probe
verified that ordinary OK changes the selected icon and directory,
and Cancel and an abort preserve them. Two synthetic responses with
low bits equal to OK changed both values at `4f38af9`. Both now follow
the existing non-OK path.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_toolbar_icon_response.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 713 Atlantis warning lines
(683 app lines) and 1,421 total, with 41 distinct Atlantis narrowing
sites. All 116 standalone tests, the numeric alias check, and all 76
Intel hosted smoke tests passed.

Batch 50 covers action counts in the alias and hotkey event descriptions.
At `a97a772`, a synthetic count of 2³² selected the empty description
and 2³² + 1 selected the single-action description. Both methods now
use the array's native `NSUInteger` count. The focused probe verifies
each branch and the exact text, including punctuation for multiple
actions, without allocating a large array.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_description_counts.py -v
```

The fresh universal Debug build removed both sites on arm64 and x86_64
with no new source diagnostics. It captured 709 Atlantis warning lines
(679 app lines) and 1,417 total, with 39 distinct Atlantis narrowing
sites. All 117 standalone tests, the numeric alias check, and all 76
Intel hosted smoke tests passed.

Batch 51 covers the stacked-command parser. Its length, position and
range start now use `NSUInteger`, and decimal repeat counts saturate
at `INT_MAX` before either multiplication or addition can overflow.
The focused probe verifies command order, zero counts, UTF-16 offsets,
the start of a synthetic wide scan and exact repeat-count boundaries.
The baseline fails signed-overflow sanitization. Practical send limits
and partial execution are [deferred](DiscoveredBugs.md#evaluate-stacked-command-send-limits-and-partial-execution).

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_stacked_command_counts.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 707 Atlantis warning lines
(677 app lines) and 1,415 total, with 38 distinct Atlantis narrowing
sites. All 118 standalone tests, the numeric alias check, and all 76
Intel hosted smoke tests passed.

Batch 52 widens the transient `RDStringPattern` highlight cursor to
`NSUInteger`, matching the Foundation ranges assigned at all four
sites. The focused probe checks exact-match predicates, per-occurrence
highlighting, and whole-line highlighting when a pattern is contained.
It also checks synthetic wide ranges for the prefix, literal, and
regular-expression iterator branches. The literal iterator lost the
high bits of a synthetic match endpoint before the fix. The archived
pattern and type use the existing coding contract.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_pattern_cursor.py -v
```

The fresh universal Debug build removed all four sites on arm64 and
x86_64 with no new source diagnostics. It captured 699 Atlantis warning
lines (669 app lines) and 1,407 total, with 34 distinct Atlantis
narrowing sites. All 119 standalone tests, the numeric alias check,
and all 76 Intel hosted smoke tests passed.

Batch 53 widens `WorldCollection.count` to match its backing array.
At `79af4f0`, a synthetic count of 2³² wrapped to zero and entered the
default-world seeding path. The focused probe verifies the method's
return width, ordinary counts, and the actual startup emptiness check
with synthetic wide counts. Archive validation is a
[separate follow-up](DiscoveredBugs.md#validate-world-archive-roots-before-startup-sorting).

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_world_collection_count.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 697 Atlantis warning lines
(667 app lines) and 1,405 total, with 33 distinct Atlantis narrowing
sites. All 120 standalone tests, the numeric alias check, and all 76
Intel hosted smoke tests passed.

Batch 54 widens the AML parser's cursor to match Foundation's UTF-16
range offsets. The focused probe verifies decoded text for valid tags
and entities, plus advancement past a synthetic tag endpoint beyond
2³². The baseline truncates that endpoint. The
[unterminated-tag exception](DiscoveredBugs.md#handle-unterminated-aml-tags-without-throwing)
and [status-text API contract](DiscoveredBugs.md#clarify-whether-the-spawn-status-text-api-accepts-aml)
are separate follow-ups.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_aml_parser_cursor.py -v
```

The fresh universal Debug build removed all three sites on arm64 and
x86_64 with no new source diagnostics. It captured 691 Atlantis warning
lines (661 app lines) and 1,399 total, with 30 distinct Atlantis
narrowing sites. All 121 standalone tests, the numeric alias check,
and all 76 Intel hosted smoke tests passed.

Batch 55 preserves the full Foundation length when applying both
scripted routing attributes to a line. At `03e3407`, a synthetic
line of 2³² + 9 UTF-16 units received attributes on its first nine
units. The focused probe also verifies the existing destination and
last-call flag behavior in both orders. See the
[JavaScript reproduction](JavaScriptScripting.md#routing-one-line-to-multiple-spawns).

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_script_line_routing.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 689 Atlantis warning lines
(659 app lines) and 1,397 total, with 29 distinct Atlantis narrowing
sites. All 122 standalone tests, the numeric alias check, and all 76
Intel hosted smoke tests passed.

Batch 56 uses native-width prefix lengths in both Grab and FugueEdit.
The focused probe verifies the existing range calculations for
terminated, unterminated and prefix-only text and detects truncated
prefix offsets beyond 2³². The
[newline and read-boundary follow-up](DiscoveredBugs.md#review-newline-and-read-boundaries-in-grab-and-fugueedit)
records the behavior preserved by this batch.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_edit_grab_ranges.py -v
```

The fresh universal Debug build removed both sites on arm64 and x86_64
with no new source diagnostics. It captured 685 Atlantis warning lines
(655 app lines) and 1,393 total, with 27 distinct Atlantis narrowing
sites. All 123 standalone tests, the numeric alias check, and all 76
Intel hosted smoke tests passed.

Batch 57 widens the open-spawn count returned by the world. It still
includes the main spawn and every additional open spawn. The log
opener compares the count with one when deciding whether to combine
scrollback from multiple spawns. The focused probe checks ordinary counts and
synthetic counts that used to wrap to zero or one.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_open_spawn_count.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 683 Atlantis warning lines
(653 app lines) and 1,391 total, with 26 distinct Atlantis narrowing
sites. All 124 standalone tests, the numeric alias check, and all 76
Intel hosted smoke tests passed.

Batch 58 widens the email link filter's initial search length and match
endpoint to match Foundation ranges. The focused probe verifies ordinary
advancement and a match at the end of a line. It also checks a wide
match and a match near the start of a synthetic wide line. The pattern
and link construction use their existing behavior.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_email_search_ranges.py -v
```

The fresh universal Debug build removed both sites on arm64 and x86_64
with no new source diagnostics. It captured 679 Atlantis warning lines
(649 app lines) and 1,387 total, with 24 distinct Atlantis narrowing
sites. All 125 standalone tests, the numeric alias check, and all 76
Intel hosted smoke tests passed.

### Incoming links at the end of a string

Between batches 58 and 59, the incoming URL filter's exclusive end
offset was corrected. Without a delimiter, the old offset dropped the
last UTF-16 unit from both the link range and destination. The focused
probe reproduces the truncation on the baseline and checks the full
range and destination after the fix, including whitespace, punctuation,
and CRLF boundaries.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_incoming_url_ranges.py -v
```

The [outgoing autoshrink and rewriting review](DiscoveredBugs.md#review-outgoing-url-autoshrink-and-command-rewriting)
is deferred.

The fresh universal Debug build matched the batch 58 diagnostics,
including 24 distinct Atlantis narrowing sites. All 126 standalone
tests, the numeric alias check, and 76 hosted smoke tests on Intel
passed. Artifacts are in `/tmp/atlantis-incoming-url-build.QIwQmn`.

### Batch 59, incoming tab expansion

The incoming URL filter now keeps its tab expansion cursor at Foundation
range width. The focused probe verifies the existing UTF-16 tab stops
for ASCII and multibyte text and the resume range after expanding a
tab beyond 2³². The original cursor resumed at offset 8 instead of
2³² + 8.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_url_tab_offsets.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 677 Atlantis warning lines
(647 app, 30 test target), 698 Lemuria lines, and 1,385 total, with
23 distinct Atlantis narrowing sites. All 127 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed.

### Batch 60, outgoing stream writes

`sendCurrentBuffer` narrowed both the queued byte count and the signed
write result to `int`. A write returning `-1` passed the old nonzero
check and produced an invalid buffer slice. The production method
raised `NSRangeException` in the baseline probe with four queued bytes.

The flush now uses Foundation's native-width types and consumes bytes
only after a valid positive write. A synchronous write error takes the
same status, disconnect, and reconnect path as a stream error event.
Late error events from detached streams are ignored. The existing
certificate-error policy and disconnect-time discard of queued bytes
still apply. Error reporting and disconnect can now happen during the
send that encounters the failure.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_stream_writes.py -v
```

The probe checks exact bytes after full, partial, and zero-byte writes,
native-width results, an out-of-contract oversized result, and one
disconnect for each error even after a late callback.

The fresh universal Debug build removed both sites on arm64 and x86_64
with no new source diagnostics. It captured 673 Atlantis warning lines
(643 app, 30 test target), 698 Lemuria lines, and 1,381 total, with
21 distinct Atlantis narrowing sites. All 128 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed.

### Batch 61, incoming stream reads

The world stream reader now stores the signed Foundation read result
in `NSInteger`. The request stays capped at 4,999 bytes. The same
focused probe passed on both revisions, exercising zero, an ordinary
read, the full requested count, and `-1`. It checks exact payload bytes,
the one-time login trigger, and the existing error disconnect message.
The [HTTP proxy parser work](DiscoveredBugs.md#buffer-http-proxy-responses-and-resolve-the-legacy-proxy-type)
is deferred.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_stream_reads.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 671 Atlantis warning lines
(641 app, 30 test target), 698 Lemuria lines, and 1,379 total, with
20 distinct Atlantis narrowing sites. All 129 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed.

### MCCP2 catch-up delivery

Between batches 61 and 62, the MCCP2 catch-up timer was corrected to
deliver its output. A compressed read can fill the inflate output
buffer while unread compressed input remains. The timer previously
inflated that input and released the resulting data without sending
it to the world. This also discarded any plain bytes delivered by the
same pass after the compressed stream ended.

The timer now resumes the regular receive pipeline immediately after
the compression filter. The remaining filters and line processing
therefore see the bytes in order, and the timer does not count as a
new socket read for idle tracking. The regression probe feeds a
compressible burst and a trailing uncompressed line, then compares
all delivered bytes after timer catch-up without another read.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_mccp_catchup.py -v
```

The fresh universal Debug build matched the batch 61 diagnostics.
All 130 standalone tests, the numeric alias check, and 76 Intel
hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-mccp-catchup-build.UdNqnb`.

### Batch 62, zlib buffer sizes

The MCCP2 filter now offers at most 64 KiB of queued compressed bytes
per inflate pass. Its existing 200:1 output allocation rule then fits
zlib's `uInt` fields. The filter removes only the input that zlib
consumes, so bytes beyond the current batch stay queued for the next
read or catch-up tick. A stream ending within a batch still passes
trailing plain bytes to the world.

The focused sizing probe checks an empty queue, the socket read limit,
the batch boundary, and a synthetic queue above 2³². The catch-up probe
also compares exact delivered bytes for compressed input spanning
multiple batches.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_mccp_buffer_sizes.py -v
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_mccp_catchup.py -v
```

The fresh universal Debug build removed both sites on arm64 and x86_64
with no new source diagnostics. It captured 667 Atlantis warning lines
(637 app, 30 test target), 698 Lemuria lines, and 1,375 total, with
18 distinct Atlantis narrowing sites. All 131 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed.

### Batch 63, default HTML log stylesheet names

The default stylesheet filename now uses an `NSUInteger` offset when
replacing the final extension. The same change checks whether that
extension is empty so extensionless logs use `session.css` instead of
`sessioncss`. Explicit stylesheet names and ordinary extension
replacement retain their existing behavior.

The focused probe covers ordinary, extensionless, dotfile, and Unicode
names plus a synthetic offset past 2³². The old range started at offset
36 instead of 2³² + 36.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_html_css_filename.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 665 Atlantis warning lines
(635 app, 30 test target), 698 Lemuria lines, and 1,373 total, with
17 distinct Atlantis narrowing sites. All 132 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed.

### MCP required tokens

The incoming MCP parser previously indexed the second space-delimited
token before ensuring it existed. A short protocol line could raise an
array bounds exception before authentication or multiline dispatch.
The parser now checks for a command and for a session key or multiline
tag where required. It discards the malformed input before any packet
state change and leaves the connection open. For a newline-terminated
line it logs the missing field with `NSLog`, excluding the line and its
credentials.

MUD mode can send an unterminated read remainder to the text filters
for prompt display. The required-token check discards an incomplete
fragment without logging it as malformed. Preserving a valid MCP line
across such a split remains separate receive-buffer work.
The buffering design needs a release rule for ordinary prompts that
end in a partial MCP prefix, as well as a size limit and disconnect
cleanup for pending protocol data.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_mcp_required_tokens.py -v
```

The focused probe reproduced the original bounds exception and now
verifies discard, log text, and acceptance of later valid tokens.
The fresh universal build retained 17 distinct narrowing sites and
introduced no source diagnostics. All 133 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed.
Artifacts are in `/tmp/atlantis-mcp-tokens-build.hYUR4w`.

### Batch 64, MCP parser offsets

The MCP parser now keeps namespace lengths, the scan cursor, and
parameter start offsets at Foundation range width. The same focused
probe verifies ordinary namespace length and multiline value offsets
and synthetic offsets above 2³². The original parser truncated the
wide namespace length and parameter start.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_mcp_parser_offsets.py -v
```

The fresh universal Debug build removed both sites on arm64 and x86_64
with no new source diagnostics. It captured 661 Atlantis warning lines
(631 app, 30 test target), 698 Lemuria lines, and 1,369 total, with
15 distinct Atlantis narrowing sites. All 134 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed.

### Batch 65, MCP attribute serialization count

The outgoing MCP serializer now keeps the count of space-separated
components at Foundation width. The focused probe compares exact
UTF-8 output for a plain value, spaces, quotes, an empty value,
Unicode, and a space-only value. The ordinary bytes match the
baseline. A synthetic count of 2³² + 1 previously became one and
bypassed the quoting branch.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_mcp_serialization_counts.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 659 Atlantis warning lines
(629 app, 30 test target), 698 Lemuria lines, and 1,367 total, with
14 distinct Atlantis narrowing sites. All 135 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed.

### Batch 66, command history counts and cursor

The history array count now keeps its Foundation width. Trimming
starts at index 150, so the array retains the newest 150 entries.
The old range started at 149 and preserved the oldest command while
removing a newer one. Cursor normalization returns `-1` explicitly
for an empty array or negative request and only converts a clamped
index after showing it fits the existing signed cursor type.

The focused probe checks retention order, duplicate input, the
empty and negative sentinels, a high cursor request, and a synthetic
array count beyond 2³².

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_command_history_counts.py -v
```

The fresh universal Debug build removed both sites on arm64 and x86_64
with no new source diagnostics. It captured 655 Atlantis warning lines
(625 app, 30 test target), 698 Lemuria lines, and 1,363 total, with
12 distinct Atlantis narrowing sites. All 136 standalone tests, the
numeric alias check, and 76 Intel hosted smoke tests passed.

### Invalid world XML import

An empty `.axworld` file previously raised an array bounds exception
when the importer tried to unwrap its empty dictionary. A live
Launch Services import confirmed that AppKit caught the exception,
the app stayed running, and no world archive was written.

The importer now checks for a dictionary before reading a world
record. The open-file handler shows an informational alert when a
recognized world XML file cannot be imported. The alert offers opening
a corrected file or creating a world in the Address Book. The focused
hosted Address Book test exercises the empty-file alert and a
subsequent valid import.

The universal Debug build retained 12 distinct narrowing sites.
All 77 Intel hosted smoke tests passed, including the import test.
Artifacts are in `/tmp/atlantis-invalid-world-build.ieezwn`.

### Batch 67, legacy XML tag offsets

The legacy parser now keeps its slash offset in `CFIndex`, matching
`CFStringGetLength`. The negative sentinel still identifies tags with
no slash. The focused probe verifies ordinary paired and self-closing
tags, entity decoding, and a synthetic offset beyond 2³² that
previously truncated to 3.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_xml_tag_offsets.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 653 Atlantis warning lines
(623 app, 30 test target), 698 Lemuria lines, and 1,361 total, with
11 distinct Atlantis narrowing sites. All 137 standalone tests, the
numeric alias check, and 77 Intel hosted smoke tests passed.

### MUSH editor Unicode export

The MUSH exporter previously used `%c` for UTF-16 text. That only
preserved the low byte of each code unit. For example, `猫` exported
as `+` even in plain-text mode. Export now preserves UTF-16 units
and copies surrogate pairs together, while retaining the existing
MUSH escapes and repeat formatting. The focused format test checks
accented text, CJK, emoji, combining marks, and repeated characters
in all four configured export modes.

The fresh universal Debug build matched the batch 67 diagnostics.
All 137 standalone tests, the numeric alias check, and 77 Intel
hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-mush-unicode-build.ZL0Kub`.

### Batch 68, MUSH export offsets and repeat counts

The MUSH exporter now keeps attributed-run offsets, character positions,
and repeat counts at Foundation width. A synthetic run endpoint above
2³² previously wrapped to 11. The repeat formatter now emits the full
decimal count. The existing format probe continues to check ordinary
and Unicode output across the configured modes.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_mush_export_offsets.py -v
```

The fresh universal Debug build removed the site on arm64 and x86_64
with no new source diagnostics. It captured 651 Atlantis warning lines
(621 app, 30 test target), 698 Lemuria lines, and 1,359 total, with
10 distinct Atlantis narrowing sites. All 138 standalone tests, the
numeric alias check, and 77 Intel hosted smoke tests passed.

### Batch 69, stored proxy selectors

Connection setup and the stream-open callback now read the stored
proxy type as `NSInteger`, matching the defaults API. The focused
probe preserves the handling of values 0 through 4 and verifies that
wide positive and negative values no longer alias the HTTP modes.
The HTTP parser, legacy type 4, and proxy modernization remain
[separate follow-ups](DiscoveredBugs.md#buffer-http-proxy-responses-and-resolve-the-legacy-proxy-type).

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_proxy_type_width.py -v
```

The fresh universal Debug build removed both sites on arm64 and x86_64
with no new source diagnostics. It captured 647 Atlantis warning lines
(617 app, 30 test target), 698 Lemuria lines, and 1,355 total, with
8 distinct Atlantis narrowing sites. All 139 standalone tests, the
numeric alias check, and 77 Intel hosted smoke tests passed.

### Batch 70, incoming decoded-line offsets

The decoded receive loop keeps its UTF-16 length and cursor as
`NSUInteger`, matching Foundation ranges. When there is no next
newline, it saves the remainder and exits without advancing the cursor
using the `NSNotFound` result. Stream decoding and MCP framing remain
separate work.

The focused probe passed on both revisions for complete lines, empty
lines, multibyte text, and unterminated remainders. With a synthetic
string of length 2³² + 8, the original code searched only eight UTF-16
units and resumed at offset four. The revised code searches the full
range, resumes at 2³² + 4, and saves the remaining four units.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_decoded_line_offsets.py -v
```

The comparison against `508af2a` removed all three sites on arm64
and x86_64 with no new source diagnostics. The fresh Debug build
captured 641 Atlantis warning lines (611 app, 30 test target), 698
Lemuria lines, and 1,349 total, with five distinct Atlantis narrowing
sites. All 140 standalone tests, the numeric alias check, and 77
Intel hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-decoded-lines-build.1o2bv8`.

### Batch 71, SOCKS proxy port settings

The SOCKS setup keeps the saved port as `NSInteger` through boxing
for the stream settings dictionary. `NSUserDefaults` supplies
`NSInteger`, and the Foundation SDK declares the dictionary port
value as `NSNumber`. Both SOCKS versions retain their configuration
at ordinary ports and the range endpoints 1 and 65535. The original
boxing aliased both synthetic wide values in the probe to 1080.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_socks_proxy_port_width.py -v
```

Connection handling for missing or invalid SOCKS settings is deferred.
A loopback probe with SOCKS5 selected and a saved port of zero
delivered bytes directly to the destination. The zero port skipped
stream configuration. The narrowing in the original code produced
the same result for a synthetic port of 2³². A separate change can
decide how to handle invalid settings and failed stream configuration.
Probe artifacts are in `/tmp/atlantis-socks-routing.wBeeSz`.

The comparison against `22839ca` removed the site on arm64 and
x86_64 with no new source diagnostics. The fresh Debug build
captured 639 Atlantis warning lines (609 app, 30 test target), 698
Lemuria lines, and 1,347 total, with four distinct Atlantis narrowing
sites. All 141 standalone tests, the numeric alias check, and 77
Intel hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-socks-port-build.XnRTKv`.

### Batch 72, MUSH editor palette indexes

The MUSH editor uses native-width AppKit tags and palette indexes
through color selection, attributed-text metadata, and export. A
missing palette color now reaches the existing `NSNotFound` checks
intact, so the exporter retains its default foreground and background
for that run. The [ANSI function run wrapper issue](DiscoveredBugs.md#preserve-color-across-mush-ansi-function-export-runs)
remains separate.

The focused probe verifies actual palette lookup and picker dispatch
with ordinary and synthetic tags above 2³². It also compares exact
export bytes. A normal red run exports the same bytes on both
revisions. The original inserted a redundant white code when a
missing palette color preceded a default white run. The revised
export retains the default color throughout.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_mush_palette_indexes.py -v
```

The comparison against `d6ba5bc` removed the three sites on arm64
and x86_64 with no new source diagnostics. The fresh Debug build
captured 633 Atlantis warning lines (603 app, 30 test target), 698
Lemuria lines, and 1,341 total, with one distinct Atlantis narrowing
site. All 142 standalone tests, the numeric alias check, and 77
Intel hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-mush-palette-build.jgttUL`.

### Batch 73, outgoing URL scheme offsets

The outgoing URL scanner uses a Foundation-width cursor for the
backward scan from the scheme separator. A separator at offset zero
needs no backward scan. The focused probe preserves ordinary ranges
with an ASCII or Unicode command prefix, verifies the range at zero,
and exercises a synthetic offset above 2³². The original code read
before the start of the string at zero and produced a range starting
at 8 instead of 2³² + 4 in the wide case.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_outgoing_url_offsets.py -v
```

The comparison against `5d4b7d9` removed the last Atlantis narrowing
site on arm64 and x86_64 with no new source diagnostics. The fresh
Debug build captured 631 Atlantis warning lines (601 app, 30 test
target), 698 Lemuria lines, and 1,339 total. The comparison against
batch 69 accounts for all eight sites and their 16 architecture-specific
warning lines. All 143 standalone tests, the numeric alias check, and 77
Intel hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-outgoing-url-build.xzfqNy`.

Review each batch before taking on more AppKit indexes and counts. Keep
networking, compression, and other byte-level conversions in separate
batches.

## Fourth-increment batches

### Batch 74, rendered link wrapper ownership

The attributed-string AML renderer and HTML log renderer now wrap
links in their existing mutable buffer. The old assignment stored an
immutable string in a mutable variable and lost the owned buffer.
The same focused probe verifies exact UTF-8 output before and after
the edit, with plain and linked text containing escaped markup and CJK.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_rendered_link_wrappers.py -v
```

The comparison against `006c96c` removed both incompatible-pointer
sites on arm64 and x86_64 with no new source diagnostics. The fresh
build captured 627 Atlantis warning lines, 698 Lemuria lines, and
1,335 total. All 144 standalone tests, the numeric alias check, and
77 Intel hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-link-contract.pQkJNS`.

### Batch 75, file-open validation and world persistence

The single-file delegate returns AppKit's `BOOL` result. A world
import succeeds after the archive is written and the world is added
to the collection. Malformed worlds and storage failures display
distinct modal alerts. The importer encodes the existing archive
format and writes atomically before publishing the world.

Reject empty top-level XML tags before indexing the token. Validate
world and shortcut field types and check the legacy wrapper before
reading its first key. A shortcut succeeds when a saved world resolves
and Atlantis starts the connection attempt. The multi-file delegate
continues processing files individually.

The parser probe runs the legacy parser against empty and whitespace-only
tags, missing input, and a valid world. The original implementation
crashed on the empty tag. The hosted Address Book tests cover malformed
field types, malformed legacy wrappers and shortcuts, and the archive
write failure and successful retry with a temporary storage directory.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_xml_empty_tag.py -v
```

The fresh arm64 and x86_64 Debug build removed the delegate return
type and archive API warnings. It captured 623 Atlantis warning lines,
698 Lemuria lines, and 1,331 total, with no new source diagnostics
against `1453259`. All 145 standalone tests, the numeric alias check,
and 80 Intel hosted smoke tests passed. Build and hosted artifacts are
in `/tmp/atlantis-file-open-verified.N64cb9`. The initial smoke run
passed the Address Book tests and hit the intermittent Spawn input
test failure documented in the handoff. Its smoke artifacts and the
standalone logs are in `/tmp/atlantis-file-open.0GBEhy`.

### Batch 76, multi-file open replies

The multi-file delegate attempts every file in input order and sends
one AppKit reply after processing the batch. It reports failure if any
file fails. Successful imports and connection attempts take effect
as each file is processed.

The same focused probe verifies order and reply timing for all-success,
all-failure, and mixed batches. The original loop attempted every file
and sent no reply. The hosted Address Book test exercises the delegate
with temporary input files and captures the AppKit reply. It also
checks that a valid file following a failed one imports successfully.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_open_files_reply.py -v
```

The fresh universal Debug build matched the batch 75 diagnostics,
with 623 Atlantis warning lines, 698 Lemuria lines, and 1,331 total.
All 146 standalone tests, the numeric alias check, and 81 Intel
hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-open-files.7pCceq`.

### Batch 77, Spawn editor path contract

The Spawn editor's dictionary builder accepts an immutable
`NSString` path. The root caller passes a string literal, and
recursive calls append each component to a mutable copy. The same
probe verifies an empty root, siblings, nested paths, and a Unicode
component on both revisions.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_spawn_save_paths.py -v
```

The fresh universal Debug build removed the pointer type warning on
arm64 and x86_64, with no new diagnostics against `a69741b`. It captured
621 Atlantis warning lines, 698 Lemuria lines, and 1,329 total. All 147
standalone tests, the numeric alias check, and 81 Intel hosted smoke
tests passed. Artifacts are in `/tmp/atlantis-spawn-save-build.dgmh50`.

### Batch 78, mutable event line reset

The state reset accepts the mutable attributed string passed by the
world's receive path. It retains that object so actions can edit the
same line later used for logging and display. The focused probe checks
identity after reset, the plain and script text updates, and mutation
of the caller's line on both revisions.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_state_line.py -v
```

The fresh universal Debug build removed the warning on arm64 and
x86_64 with no new source diagnostics against `57612ae`. It captured
619 Atlantis warning lines, 698 Lemuria lines, and 1,327 total. All 148
standalone tests, the numeric alias check, and 81 Intel hosted smoke
tests passed. Artifacts are in `/tmp/atlantis-event-line-build.tclN5e`.

### Batch 79, Event Editor delegate ownership

The delegate's `actions` selector is sent through an untyped receiver.
Clang resolves it to an incompatible declaration when checking the
argument to the action picker. The World Events and Aliases tabs each
own their `EventEditor`, and the editor retains those tabs as delegates.
The Swift Hotkey and Toolbar editors hand their delegates to the editor
for ownership, with weak references back to it.

A probe using the production setter and the Objective-C owners'
ownership pattern observed neither object deallocating after releasing
the owner. Both deallocated after detaching the delegate and releasing
the probe's editor reference. The probe is in
`/tmp/atlantis-event-line-build.tclN5e/delegate-cycle.m`.
The editor now uses a typed, zeroing weak delegate. The Swift panes
own their delegates directly. A forwarding target breaks the retained
link from the Lemuria chain views to the editor, and the editor owns
its nib's top-level objects explicitly. The World Events and Aliases
tabs commit their collections while those collections are still alive.
See the [bug record](DiscoveredBugs.md#event-editor-delegate-retain-cycle)
for the ownership and teardown details.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_event_editor_delegate_ownership.py -v
```

The standalone probe reproduced the old delegate retain and now
verifies zeroing and menu setup. The baseline hosted tests reproduced
the retained world tabs, editors, and Swift delegates. The final hosted
tests release the world tabs directly and verify final commits, and
exercise the Swift panes' picker actions and delegate teardown.
The separate [configuration container leak](DiscoveredBugs.md#world-configuration-retains-its-tabs-after-teardown)
remains open.

The clean arm64 and x86_64 Debug build removed the picker argument
and nib loader warnings with no new source diagnostics against
`3dc03e8`. It captured 615 Atlantis warning lines, 698 Lemuria lines,
and 1,323 total. All 149 standalone tests, the numeric alias check,
and 84 Intel hosted smoke tests passed. The final build and hosted
artifacts are in `/tmp/atlantis-editor-complete.e06cDg`. Standalone
logs are in `/tmp/atlantis-editor-lifecycle.F1sXlR` and the baseline
hosted run is in `/tmp/atlantis-editor-baseline.mwMhbw`.

### Batch 80, global world editor bridge

The World Defaults pane's Swift initializer takes a nonoptional editor.
The Objective-C bridge creates that editor using `initWithGlobalWorld`,
which initializes its tab view and configuration pages without a
recoverable failure path. The bridge now declares a nonnull result so
Swift imports the contract explicitly. Its retained return and the
legacy initializer are unchanged.

The existing hosted World Defaults tests exercise the production
factory through the pane initializer and check the shared tab order,
the selected tab, and the view's size and identity.

The regenerated batch 79 build reproduced its 615 Atlantis warning
lines, 698 Lemuria lines, and 1,323 total. The fresh arm64 and x86_64
Debug build with Xcode 26.6 (17F113) removed all 66 occurrences of the
bridge warning, including diagnostic echoes. The intervening removal
confirmation commit added 10 actor isolation warnings in its hosted
tests. The resulting capture has 559 Atlantis warning lines,
698 Lemuria lines, and 1,267 total. All 149 standalone tests and the
numeric alias check passed after the independent chain removal probe
fixture repair at `6a32f3d`.
The regenerated baseline passed 84 Intel hosted smoke tests and the
final build passed 87. Artifacts are in `/tmp/atlantis-batch80.ubjA0P`.

### Batch 81, Swift actor isolation

The General Preferences form uses an immutable string as the shared
coordinate-space name in the view and its sendable geometry transform.
The string is explicitly nonisolated so the transform can read it
without accessing actor-isolated state.

The hosted AppKit helpers in General Preferences, World Defaults, and
Event Removal now declare the main-actor requirement of the view,
window, and text-field operations they perform. Their callers already
run on the main actor. Existing hosted assertions cover scroll layout,
world tab interaction, and removal confirmation.

Compared with `ff5451a`, the fresh arm64 and x86_64 Debug build
removed 22 actor-isolation warning lines and added no source
diagnostics. It captured 537 Atlantis warning lines, 698 Lemuria
lines, and 1,245 total. All 149 standalone tests, the numeric alias
check, and 87 Intel hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-batch81.EOuxgG`.

### Batch 82, toolbar search command callback

The toolbar search field returned `void` from an AppKit command
callback that expects `BOOL`. The controller now uses the public
control text-editing delegate and handles only `insertNewline:` for
its configured search field. It still passes the field to the
focused spawn's `searchForString:` entry point. The search field's
runtime class and nib wiring are unchanged.

The hosted `testToolbarSearchFindsOneMatchPerReturnInFocusedSpawn`
loads the actual toolbar item's nib, types into its field editor, and
checks the result in a real spawn's output selection. It verifies an
ordinary cursor move, sequential matches on repeated Return, and
field editor focus after each search. The same assertions passed
against `8cff750` before the fix.

The fresh arm64 and x86_64 Debug build removed both callback
diagnostics on each architecture and added no source diagnostics.
It captured 533 Atlantis warning lines, 698 Lemuria lines, and
1,241 total. All 149 standalone tests, the numeric alias check,
and 88 Intel hosted smoke tests passed. Artifacts are in
`/tmp/atlantis-batch82.ulDazg`.

### Batch 83, hotkey notification symbol visibility

The hotkey broadcaster defines `PTKeyBroadcasterKeyEvent` and posts
it as a notification name. The key capture panel uses the same
symbol to observe that notification. Both files are linked into the
app. An `extern` declaration with hidden visibility replaces the
deprecated `__private_extern__` spelling while preserving linkage.

The symbol check uses `nm -arch <architecture> -m` on each
architecture's broadcaster object, panel object, and linked app.
It compares the definition, reference, and linked visibility
with `36967ea`. All three matched on arm64 and x86_64. The
fresh Debug build removed four visibility warning lines and added
no source diagnostics. It captured 529 Atlantis warning lines,
698 Lemuria lines, and 1,237 total. All 149 standalone tests,
the numeric alias check, and 88 Intel hosted smoke tests passed.

Review paused before batch 84 after a probe confirmed the
[scripted global hotkey initializer failure](DiscoveredBugs.md#registering-a-scripted-global-hotkey-calls-a-missing-initializer).
Artifacts are in `/tmp/atlantis-batch83.Qp7Jil`.

### Batch 84, scripted global hotkey registration

The scripting bridge used an initializer absent from the bundled
`PTHotKey`. Script actions now configure the supported initializer with
a unique name, the key combination, and the existing callback. The
action owns its registration only after the center accepts it.
Rejected combinations leave the existing registration alone and
never enter the scripted event list. Script unload and action teardown
release the owned registration. Local script hotkeys still bypass the
registration center.

The focused standalone test compiles the production action and controller
methods with the bundled key and combination classes and a deterministic
registration center. The baseline at `957003f` passed the local test and
raised the missing-selector exception in the global test. With the fix
both tests pass, covering success, conflict, invalid combinations,
duplicate disable calls, retry, and teardown.

The fresh arm64 and x86_64 Debug build removed two missing-selector
warning lines and added no source diagnostics. It captured 527 Atlantis
warning lines, 698 Lemuria lines, and 1,235 total. All 151 standalone
tests, the numeric alias check, and 88 Intel hosted smoke tests passed.
Artifacts are in `/tmp/atlantis-batch84.uSGnWN`.

### Batch 85, spawn input delegate dispatch

The spawn input view sends `textView:committedInput:` after checking
whether its AppKit delegate responds to the selector. The call now
uses the existing private protocol, which declares the callback's
void return and inherits the AppKit delegate protocol. The runtime
selector and the Return and Shift-Return handling are preserved.

The hosted `testCommittedInputAddsPrefixOnce` and
`testEnterSubmissionDependsOnCurrentEventAndDelegate` exercise the
actual spawn and input view. The fresh universal Debug build removed
two selector warning lines with no new diagnostics. It captured
525 Atlantis warning lines, 698 Lemuria lines, and 1,233 total.
All 151 standalone tests, the numeric alias check, and 88 Intel
hosted smoke tests passed. Artifacts are in `/tmp/atlantis-batch85.C4IP0b`.

### Batch 86, blocking outline click delegate

The outline view checks whether its delegate handles
`outlineView:clickedItem:inColumn:` and uses the Boolean result
to decide whether to forward the click to AppKit. The private
callback declaration now lives in a delegate protocol, and the
guarded call uses that protocol so Clang sees the correct return
type. The selector and runtime capability check remain the same.

The four focused outline assertions passed before and after the
change. They cover both Boolean results, drag forwarding, missing
row and column indexes, and wide indexes. The hosted World Defaults
test checks the actual item and column sent from the spawn outline.
The fresh universal build removed two selector warning lines and
added no source diagnostics. It captured 523 Atlantis warning lines,
698 Lemuria lines after rejoining a split diagnostic, and 1,231 total.
All 151 standalone tests, the numeric alias check, and 88 Intel
hosted smoke tests passed. Artifacts are in `/tmp/atlantis-batch86.ftJQix`.

### Batch 87, Play Sound file picker

Accepting an audio file used an `NSMovie` initializer that is absent
on the current runtime. The action's picker completion now uses
the same `AVAudioPlayer` initializer as archive loading and playback.
The picker, selected path, and stored directory are unchanged.

The focused probe ran the production completion against a disposable
WAV file and an isolated defaults suite. Cancel preserved the old
selection before and after the change. Accept raised an unrecognized
selector exception on the baseline and loaded a nonempty audio
player afterward. The probe exercises file loading without sending
audio to the system. The fresh universal Debug build removed four
warning lines and added no source diagnostics. It captured 519 Atlantis
warning lines, 698 Lemuria lines, and 1,227 total. All 153 standalone
tests, the numeric alias check, and 88 Intel hosted smoke tests passed.
Artifacts are in `/tmp/atlantis-batch87.csfhpq`.

### Batch 88, Address Book configuration removal

The world and character confirmation callbacks remove the affected
configuration tabs and cached editors before deleting preferences.
Configuration ownership now lets the pages release and finish committing
while the preferences still exist. The callbacks share the selection
update with the outline delegate, replacing both calls that passed nil
as the selection-change notification.

The [hosted Address Book regressions](../Tests/AtlantisTests/AddressBookTests.swift)
reproduced stale tabs on `5111347`. They cover removal of the last world,
cancellation and removal with another world present, and removal of a
character. The existing add, focus, and tab-switch tests cover normal
editor use.
Last-world coverage uses weak references to check release of the
preferences, editors, configuration views, and pages after AppKit's
autorelease pool drains. It also checks that the archive remains
absent after closing the Address Book. The editor finishes committing
and detaches its pages from preferences before archive deletion, even
when AppKit temporarily keeps a page alive. The universal Debug build
comparison removed four warnings and left 515 Atlantis warning lines
and 698 Lemuria lines. The final app and tests compiled for arm64 and
x86_64. All 91 Intel hosted smoke tests, 153 standalone tests, and the
numeric alias check passed. The build and smoke logs are listed in
the [handoff](WarningResolutionHandoff.md#batch-88-checkpoint).

### Batch 89, editor selection refresh

Spawn reload and rename, inline Highlight pattern edits, and World
Event and Alias picker completions now refresh selection directly.
The AppKit selection delegates call the same refresh methods.
EventEditor retains its existing redraw suppression during row moves.

The 15 focused hosted tests passed on `95547ba`. The Highlights test
checks that an inline edit refreshes the details field while the row
is selected. The first probe attempted deselection while the nib
disallowed an empty selection. The final probe exercises inline
refresh and the existing removal flow. The standalone Spawn and
Highlights probes retain their existing checks for indexes and
missing selections and now include the extracted methods.

The fresh Debug build with Xcode 26.6 (17F113) and the macOS 26.5 SDK
compiled for arm64 and x86_64. It removed both architecture copies of
all seven nil callback diagnostics and added no source warnings.
The comparison has 501 Atlantis warning lines and 698 Lemuria lines.
The logs and test artifacts are listed in the
[handoff](WarningResolutionHandoff.md#batch-89-checkpoint).

### Batch 90, parent directory creation

The main controller, file-manager extension, log writer, and world
collection now use the Foundation directory creation API that accepts
nil attributes. Each existing loop still checks and creates one path
component at a time. A file blocking a parent path still returns
failure. Relative log path resolution was handled separately in
`097ee3c`.

`Tests/WarningResolution/test_directory_creation.py` executed all four
production loops on the baseline and revised implementations. It
verified nested creation, repeat calls when the parents already exist,
and failure without altering an existing file that blocks a parent.

The fresh universal Debug build removed eight nil-argument lines and
eight deprecation lines, with no new source diagnostics. It captured
485 Atlantis warning lines and 698 Lemuria lines.

### Batch 91, Address Book selectors

The connection status column uses AppKit's typed no-resizing mask.
Font actions look up the selected page through the configuration
`NSTabView` and forward the action to a page that handles it.
The focused hosted suite at `6355bde` covered the zero resizing
mask and forwarding to the currently selected page. All 13 tests
passed before editing.

The fresh universal Debug build removed four warnings and added no
source diagnostics. It captured 481 Atlantis warning lines and 698
Lemuria lines. This closes the tracked API contract diagnostics for
increment 4. See the [handoff](WarningResolutionHandoff.md#increment-4-review-gate)
for the review gate and artifacts.

## Fifth-increment batches

### Batch 92, date expansion

`NSStringExtensions.m` now formats the twelve `datetime.*` tokens in
`expandWithDataIn:` with `NSDateFormatter`. The Gregorian calendar and
`en_US_POSIX` locale preserve numeric padding, English weekday and
month names, and the calendar year. Each token uses the default time
zone and the current time when it is expanded.

The same focused assertions passed against the original implementation
at `d3d63fd` and against the revised code. The date probe checks every
token with fixed UTC and Denver times, a French locale preference, an
ISO week-year boundary, and a summer daylight time offset. It also
checks supplied values, truncation, and unknown tokens. The existing
lookup and length probe passed in both runs.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 Tests/WarningResolution/test_expansion_short_variables.py -v
```

The fresh arm64 and x86_64 Debug comparison against the increment 4
review capture removed 30 warning lines from the Atlantis app target.
The 15 diagnostics are at lines 167–203 in the original source and
cover the `NSCalendarDate` references, the `calendarDate` call, and
the twelve `descriptionWithCalendarFormat:` calls. Atlantis dropped
from 481 to 451 lines and Lemuria stayed at 698. The comparison found
no new warning sites. See the [handoff](WarningResolutionHandoff.md#batch-92-checkpoint)
for captures and test results.

### Batch 93, Event Editor row selection

`EventEditor.m` uses `selectRowIndexes:byExtendingSelection:` with
a one-index set when selecting an event or reselecting it after a move.
The existing bounds checks, focus request, reload, and redraw
suppression still surround the same operations.

All 19 focused assertions passed both at `d02559c` and after the edit.
The collection and reorder probes check selection replacement, missing
and out-of-range rows, synthetic wide indexes, and focus and redraw
ordering. The hosted Toolbar Events tests exercise row selection,
reordering in both directions, and condition-tab updates.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  python3 -m unittest discover -s Tests/WarningResolution -p 'test_event_*_indexes.py' -v
```

The fresh universal Debug comparison removed six warning lines at the
three deprecated calls on original lines 205, 559, and 583 in the
Atlantis app target. Atlantis dropped from 451 to 445 warning lines,
Lemuria stayed at 698, and the comparison found no new warning sites.
See the [handoff](WarningResolutionHandoff.md#batch-93-checkpoint) for artifacts.

### Batch 94, Highlights and User Variables row selection

The Highlights and User Variables editors select new entries with a
one-index set. Highlights still skips selection if the new event
cannot be found. User Variables still begins editing the selected
row's name after adding it.

All nine focused checks passed before the edit at `8e0ef2a` and after
the edit. The probes check selection replacement, ordinary and wide
indexes, a missing highlight, and adding the first user variable. The
hosted `EventRemovalTests` exercise adding and selecting rows in both
real editors and verify the highlight details update.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p 'test_highlight_indexes.py' -v
python3 -m unittest discover -s Tests/WarningResolution -p 'test_user_variable_indexes.py' -v
```

The fresh universal Debug comparison removed four lines from the
Atlantis app target at the deprecated calls in
`WorldHighlightEditor.m:244` and `WorldUserconfEditor.m:149`. Atlantis
dropped from 445 to 441 warning lines, Lemuria stayed at 698, and the
comparison found no new warning sites. See the
[handoff](WarningResolutionHandoff.md#batch-94-checkpoint) for artifacts.

### Batch 95, Plain-text pasteboard types

Input Copy, Output Copy, and the MUSH Text Editor use
`NSPasteboardTypeString` to declare and write plain text. The three
copy paths still write the same Unicode text. MUSH also publishes
the same styled-text archive bytes under `RDTextType`.

The standalone probe compiles the production pasteboard writes and
runs them against a uniquely named pasteboard in the current user
session. On the rebased baseline at `11afd02` and after the change,
both type names read the same text after writes with either name.
The probe also verifies exact MUSH archive bytes and round-trips the
attributed text through the existing reader.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p 'test_pasteboard_string_types.py' -v
```

The universal Debug comparison removed two deprecation sites per file
in the Atlantis app target on both architectures. Atlantis dropped
from 455 to 443 warning lines, and Lemuria stayed at 694. No new
warning sites appeared. All 106 hosted smoke tests passed on Intel
before and after the change. See the
[handoff](WarningResolutionHandoff.md#batch-95-checkpoint) for artifacts.

### Batch 96, I-beam cursor compositing

The input view and the MUSH Text Editor use
`NSCompositingOperationSourceAtop` when recoloring the I-beam cursor.
The SDK defines `NSCompositeSourceAtop` as the same compositing
operation. The numeric alias check verified the type and value before
and after the edit at `cc0ae4d`.

The universal Debug comparison removed two Atlantis app warning
sites on both architectures. Atlantis dropped from 443 to 439
warning lines. Lemuria stayed at 694, and no new warning sites
appeared after rejoining the split XIB diagnostic. All 106 Intel
hosted smoke tests passed. See the
[handoff](WarningResolutionHandoff.md#batch-96-checkpoint) for artifacts.

### Batch 97, MUSH single underline

The MUSH Text Editor compares the underline attribute against
`NSUnderlineStyleSingle`. The SDK specifies it as the replacement
for `NSSingleUnderlineStyle`, and the standalone alias check
verified equal values before and after the edit at `c30c752`.

The fresh universal Debug build removed the comparison warning on
arm64 and x86_64. Atlantis dropped from 439 to 437 warning lines
with no new sites, and Lemuria stayed at 694. All 106 hosted smoke
tests passed on Intel. See the
[handoff](WarningResolutionHandoff.md#batch-97-checkpoint) for artifacts.

### Batch 98, Carbon hotkey signature

The hotkey center uses a shared `OSType` constant for registration and
dispatch validation. The standalone probe compiles the production
expressions and verifies the exact bytes `PTHk`, acceptance of the
registered signature, and rejection of zero, a case mismatch,
reversed bytes, and the maximum unsigned 32-bit value. It passed
before and after the change at `7e9f2bf`.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p 'test_hotkey_signature.py' -v
```

The fresh universal Debug build removed both Atlantis app warning
sites on arm64 and x86_64. Atlantis dropped from 437 to 433 warning
lines, with no new sites, and Lemuria stayed at 694. The 106 hosted
smoke tests passed on Intel before and after the edit. See the
[handoff](WarningResolutionHandoff.md#batch-98-checkpoint) for artifacts.

### Batch 99, I-beam cursor color space

The input view and the MUSH Text Editor convert background colors
using the generic RGB color space. AppKit's SDK identifies this
space as the counterpart of `NSCalibratedRGBColorSpace`. A focused
probe compiles both production tint expressions and compares the
resulting colors to the legacy conversion in Aqua and Dark Aqua.
Both versions agreed for generic RGB, sRGB, Display P3, grayscale,
device RGB and CMYK, a pattern, and a system background color.
The baseline was `bf1cdf9`.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p 'test_cursor_color_space.py' -v
```

The universal Debug build removed both Atlantis app warning sites
on arm64 and x86_64. Atlantis dropped from 433 to 429 warning lines
with no new sites. Lemuria stayed at 694, and all 106 Intel hosted
smoke tests passed. See the
[handoff](WarningResolutionHandoff.md#batch-99-checkpoint) for artifacts.

### Batch 100, I-beam cursor registration

The input view and MUSH Text Editor dropped the unused AppKit
`setOnMouseEntered:` calls. Their recoloring methods install the
custom I-beam on the scroll view and register a cursor rectangle.
The focused probe compiles both production methods against AppKit
text and scroll views. The checks for the document cursor, visible
rect, image size, hotspot, and cursor reuse passed before and after
the edit at `4f1a472`.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p 'test_cursor_registration.py' -v
```

The universal Debug build removed both Atlantis app warning sites
on arm64 and x86_64. Atlantis dropped from 429 to 425 warning lines
with no new sites. Lemuria stayed at 694, and all 106 Intel hosted
smoke tests passed. See the
[handoff](WarningResolutionHandoff.md#batch-100-checkpoint) for artifacts.

### Batch 101, HTML color conversion

HTML logging and scripted HTML use AppKit's device RGB color space
object to convert colors before formatting them as CSS hex values.
The focused probe compiles both production methods and compares
their exact output to the legacy device RGB conversion. It passed
before and after the edit at `b2bc760` for ten color fixtures in
Aqua and Dark Aqua, plus explicit truncation and missing color checks.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p 'test_html_color_space.py' -v
```

The universal Debug build removed both Atlantis app warning sites
on arm64 and x86_64. Atlantis dropped from 425 to 421 warning lines
with no new sites. Lemuria stayed at 694, and all 106 Intel hosted
smoke tests passed. See the
[handoff](WarningResolutionHandoff.md#batch-101-checkpoint) for artifacts.

### Batch 102, World Spawn editor row selection

The World Spawn editor uses one-index sets to restore outline
selection and select newly added spawns, patterns, and exceptions.
The focused fixtures check replacement selection, wide indexes,
missing rows, and the row passed to inline editing. The baseline
was `5e10e88`.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p 'test_spawn_*_indexes.py' -v
```

All 14 focused checks passed before and after the edit. The fresh
universal Debug build removed four app warning sites on arm64 and
x86_64. Atlantis dropped from 421 to 413 warning lines with no new
sites. Lemuria stayed at 694. All 106 hosted smoke tests passed on
Intel, including spawn rename and the pattern and exception tables.
See the [handoff](WarningResolutionHandoff.md#batch-102-checkpoint) for artifacts.

### Batch 103, Address Book row selection

The Address Book uses one-index sets to restore outline selection
and select newly added or imported records. All 12 focused checks
passed before and after the edit at `cd44cbf`, including wide indexes,
missing rows, and replacement selection.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p 'test_address_book_*_indexes.py' -v
```

The fresh universal Debug build removed four app warning sites on
arm64 and x86_64. Atlantis dropped from 413 to 405 warning lines
with no new sites. Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-103-checkpoint) for artifacts.

### Batch 104, log command filename declaration

`LogsCommand.m` saw only a forward declaration of `RDLogType`. Clang
resolved the compile-time declaration of `filename` to the deprecated
AppKit selector. Importing `RDLogType.h` gives Clang the actual method
signature and preserves the existing Objective-C message and status text.

The fresh universal Debug test build removed the warning on arm64 and
x86_64. Atlantis dropped from 405 to 403 warning lines with no new sites.
Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-104-checkpoint) for artifacts.

### Batch 105, file removal

Startup preferences reset and world archive deletion use
`NSFileManager.removeItemAtPath:error:` for the same expanded file paths.
The two standalone tests passed at `271d20b` and after the edit. The
removal test exercises both call sites with disposable files and checks
that repeated deletion leaves neighboring file contents intact. The
startup test covers the version and profile guard. The
[startup reset policy review](DiscoveredBugs.md#investigate-the-zero-version-startup-preferences-reset)
remains a separate follow-up.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p test_file_removal.py -v
python3 -m unittest discover -s Tests/WarningResolution -p test_startup_version.py -v
```

The fresh universal Debug test build removed two warning sites on arm64
and x86_64. Atlantis dropped from 403 to 399 warning lines with no new
sites. Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-105-checkpoint) for artifacts.

### Batch 106, world archive loading

The startup loader accepts existing keyed world archives, checks decoded
root types before sorting, and collects rejected file paths. Startup
shows a modal alert for each rejected path and continues when the user
clicks OK. Valid worlds load from mixed directories, rejected files stay
on disk, and the existing built-in fallback applies when no worlds load.

The legacy archive probe passed on `572296b` and after the edit.
The rejection probe and hosted tests covered wrong root types, corrupt
data, mixed directories, the all-rejected fallback, and the actual alert.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p test_world_archive_loading.py -v
```

The fresh universal Debug test build removed one warning site on arm64
and x86_64. Atlantis dropped from 399 to 397 warning lines with no new
sites. Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-106-checkpoint) for artifacts.

### Batch 107, log timestamps

Plain, formatted, and HTML logs share the log clock formatter. It
extracts Gregorian clock components in the default time zone and writes
the existing 24-hour format. The focused probe checked the actual text
and HTML fragments against the legacy formatter across three time zones,
including daylight-saving transitions and a fractional UTC offset.
It passed at `9bc16f0` and after the edit.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p test_log_timestamps.py -v
```

The fresh universal Debug test build removed three warning sites on arm64
and x86_64. Atlantis dropped from 397 to 391 warning lines with no new
sites. Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-107-checkpoint) for artifacts.

### Batch 108, Close Logs sheet

The sheet keeps a snapshot of the logs it displayed when it opened.
An event or other action can close logs while the sheet is attached.
Confirming the selection now resolves rows against the snapshot and
skips logs that have already closed. A probe at `6402775` reproduced
`NSRangeException` when the active list emptied after selection.

The updated nib loading retains the top-level objects for the sheet's
lifetime. The sheet completion clears the table data source and releases
its hold on the owner. The four focused table checks passed before and
after the edit.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 -m unittest discover -s Tests/WarningResolution -p test_log_closer_indexes.py -v
```

The hosted test opened the actual sheet, selected two rows, closed one
selected log outside the sheet, and confirmed the selection. The other
selected log closed and the unselected log stayed open. The fresh
universal Debug test build removed both warning sites on arm64 and
x86_64. Atlantis dropped from 391 to 387 warning lines. Lemuria stayed
at 694. See the [handoff](WarningResolutionHandoff.md#batch-108-checkpoint) for artifacts.

### Batch 109, HTML logfile options

Clicking the red close button in HTML Logfile Options used to hide the
window while its AppKit modal loop kept running. The window delegate
now invokes the existing Cancel action, which exits the loop and
returns the original options. The logger retains the top-level objects
from the supported nib-loading API for the lifetime of the options UI.

The probe loaded the compiled nib and exercised the production modal
method. At `fd031f9`, a watchdog had to release the modal loop. After
the edit the loop exited before the watchdog and returned the original
options. The hosted test exercises the standard window close button.

The fresh universal Debug test build removed the HTML options nib warning
on both architectures, leaving 385 Atlantis warning lines and 694 Lemuria
lines. See the [handoff](WarningResolutionHandoff.md#batch-109-checkpoint) for artifacts.

### Batch 110, main toolbar items

Removed the deprecated separator and customize identifiers from the
main toolbar delegate. The AppKit SDK documents both as ignored on macOS
10.7 and later. The toolbar still offers regular space and flexible
space items.

`Tests/WarningResolution/test_main_toolbar_items.py` loads the production
default item list into an AppKit toolbar and verifies the installed
items and their order. The same assertion passed at `fba1bbd` and after
the edit.

```sh
python3 -m unittest discover -s Tests/WarningResolution -p test_main_toolbar_items.py -v
```

The fresh universal Debug test build removed three Atlantis app warning
sites on arm64 and x86_64. Atlantis dropped from 385 to 379 warning
lines. Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-110-checkpoint) for artifacts.

### Batch 111, toolbar view sizing

Toolbar Search and World Status now use a width constraint set to the
nib width and a height constraint capped at the nib height. AppKit
still chooses the effective toolbar height. An exact height constraint
made both views taller in the standalone window, so the final change
uses an upper bound.

At `f30fbce` and after the edit, the standalone check compared both
production setup paths with the former item sizing in AppKit windows.
The rendered sizes agreed at widths of 850 and 550 points in both
icon-only and icon-and-label modes. The hosted test uses the real
toolbar items and checks attachment and width before and after resize.

```sh
python3 -m unittest discover -s Tests/WarningResolution -p test_toolbar_view_sizing.py -v
```

The fresh universal Debug build removed four Atlantis app warning sites
on both architectures. Atlantis dropped from 379 to 371 warning lines
and Lemuria stayed at 694. The log wrapped one existing World Formatting
XIB warning, which was rejoined for the comparison. See the
[handoff](WarningResolutionHandoff.md#batch-111-checkpoint) for artifacts.

### Batch 112, toolbar nib loading

The [toolbar lifecycle fix](DiscoveredBugs.md#closed-windows-leave-toolbar-views-cached)
landed separately in `95eb9de`. It established that each controller
releases the legacy nib view when the window closes.

Toolbar Search and World Status now use the supported bundle loader
and retain their view outlets explicitly. The focused standalone test
runs the production setup and teardown methods against the ownership
contracts of both loaders. At `95eb9de` and after the migration, both
views survived the load pool and deallocated with their controllers.
The hosted regression exercises the compiled nibs and the window close
path.

```sh
python3 -m unittest discover -s Tests/WarningResolution -p test_toolbar_nib_ownership.py -v
```

The fresh universal Debug build removed two Atlantis app sites on
both architectures. Atlantis dropped from 371 to 367 warning lines,
and Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-112-checkpoint) for artifacts.

### Batch 113, quit confirmation alert

The quit confirmation now builds its two-button AppKit alert directly
and disconnects worlds only for `NSAlertFirstButtonReturn`. The alert
keeps the existing wording, Return default, and Escape cancellation.

At `7959305` and after the edit, the focused test verified the prompt,
button order, Escape shortcut, and termination behavior with and without
connected worlds. It exercises Cancel, abort, and wide values that would
alias a confirmation response if narrowed to 32 bits.

```sh
python3 -m unittest discover -s Tests/WarningResolution -p test_quit_confirmation.py -v
```

A real AppKit probe confirmed matching alert styles and key equivalents.
The legacy button actions returned 1 and 0. The current button actions
returned 1000 and 1001.

The fresh universal Debug build removed two Atlantis app warning sites
on both architectures. Atlantis dropped from 367 to 363 warning lines,
and Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-113-checkpoint) for artifacts.

### Batch 114, spawn removal sheet

The [record identity fix](DiscoveredBugs.md#keep-spawn-removal-bound-to-the-confirmed-record)
landed separately in `db8db8a`. The sheet now uses the AppKit completion
handler and captures the selected record until the sheet finishes. Only
the exact first-button response removes it. The heading, message, Yes
and No buttons, and Escape shortcut are preserved.

The standalone probe passed at `db8db8a` and after the migration. It
covers cancellation, unexpected responses, moved and hidden records,
wide row indexes, and detached editors. The hosted tests exercise Yes
and No and confirm that collapsing a folder leaves an unrelated sibling
in place.

```sh
python3 -m unittest discover -s Tests/WarningResolution -p test_spawn_removal_indexes.py -v
```

The fresh universal Debug build removed all three Atlantis app sites
on both architectures. Atlantis dropped from 363 to 357 warning lines,
and Lemuria stayed at 694. The general format probe no longer extracts
the retired spawn formatter. The focused sheet probe checks the exact
message. See the [handoff](WarningResolutionHandoff.md#batch-114-checkpoint) for
artifacts.

### Batch 115, spawn divider background

Atlantis supplies the named divider background to Lemuria's
`setDividerBackground:`. Lemuria already copies an unflipped image
and flips its copy. Atlantis now relies on that contract for the
same drawing orientation.

The standalone probe exercises the production setup and both Lemuria
image setters. The assertions passed at `0597486` and after the edit.
They verify the flipped background, exact TIFF representations, divider
thickness, and absent assets.

```sh
python3 -m unittest discover -s Tests/WarningResolution -p test_spawn_divider_image.py -v
```

The fresh universal Debug build removed the Atlantis app warning on both
architectures. Atlantis dropped from 357 to 355 warning lines and
Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-115-checkpoint) for artifacts.

### Batch 116, About box credits

The About box reads the bundled credits with the supported attributed
string URL initializer. The standalone probe compares the real RTF's
text and attributes with the legacy reader and checks that a missing file
returns nil. It passed at `b9288ec` and after the edit.

```sh
python3 -m unittest discover -s Tests/WarningResolution -p test_about_credits.py -v
```

The fresh universal Debug build removed the Atlantis app warning on both
architectures. Atlantis dropped from 355 to 353 warning lines and Lemuria
stayed at 694. See the [handoff](WarningResolutionHandoff.md#batch-116-checkpoint)
for artifacts.

### Batch 117, Play Sound file picker

The Play Sound action now uses the open panel's completion handler, file
URLs, and allowed content types. AppKit's conversion of the legacy
extension list matched the current content type list. The standalone
probe ran the production panel methods against valid and invalid WAV
fixtures. Cancel, valid selection, and invalid selection produced the
same results at `834a4c7` and after migration. The probe also verifies
that a second Browse request is ignored while the sheet is open.

The [decode failure](DiscoveredBugs.md#preserve-the-working-sound-when-a-selected-file-cannot-decode)
and [format expansion](DiscoveredBugs.md#expand-play-sound-to-modern-audio-file-formats)
are tracked independently.

```sh
python3 -m unittest discover -s Tests/WarningResolution -p test_sound_file_panel.py -v
```

The fresh universal Debug build removed three Atlantis app warning sites
on both architectures. Atlantis dropped from 353 to 347 warning lines,
and Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-117-checkpoint) for artifacts.

### Batch 118, Sound action configuration lifecycle

The approved lifecycle fix landed separately in `1fa4c35`. Play Sound
uses the supported nib loader and owns the top-level configuration view.
Discarded action rows clear both content references, and closing an
editor cancels its open Browse sheet.

The hosted baseline showed a detached view outliving its action and an
open picker keeping the action alive after window close. The final
hosted tests cover detached ownership, selection changes and confirmed
removal in the Event Editor, and closing the editor with Browse open.
The [shared action creation audit](DiscoveredBugs.md#event-creation-skips-initialization-and-loses-the-world-idle-default)
remains separate.

A fresh universal Debug build at `1fa4c35` removed the Sound action nib
warning on both architectures. Atlantis dropped from 347 to 345 warning
lines and Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-118-checkpoint) for artifacts.

### Batch 119, formatted uploader text

The [upload startup fix](DiscoveredBugs.md#open-an-upload-file-before-starting-its-timer)
landed separately in `5eb1094`. Its fresh build removed both deprecated
filename conversions, leaving 341 Atlantis warning lines.

Formatted Code now passes the default C string encoding explicitly.
The standalone probe compares the emitted bytes with the legacy
conversion for non-ASCII byte sequences. The same test passed at
`5eb1094` and after migration. The baseline also reproduced a
stack-buffer underflow under AddressSanitizer when trimming a blank
line. The bounded trim passes with CRLF and LF blank lines and keeps
the same command block boundaries.

```sh
python3 -m unittest discover -s Tests/WarningResolution -p test_uploader_file_startup.py -v
```

The fresh universal Debug build removed the formatted conversion warning
on both architectures. Atlantis dropped from 341 to 339 warning lines
and Lemuria stayed at 694. See the
[handoff](WarningResolutionHandoff.md#batch-119-checkpoint) for verification.

### Batch 120, upload panel ownership

The upload action at `ade465c` leaked its allocated opener even when
opening returned No. The action now releases its initial reference.
A successful sheet keeps the opener alive through its completion.
Completion clears the delegate and accessory, and parent-window close
cancels the pending sheet. The opener uses the supported nib loader and
keeps the options view until teardown.

The standalone test checks the caller's reference on both open results.
The hosted tests check startup rejection, Cancel, and closing the parent
window. The fresh build removed four Atlantis API warning sites on
both architectures, leaving 331 Atlantis warning lines and 694 Lemuria
lines. See the [handoff](WarningResolutionHandoff.md#batch-120-checkpoint).

### Batch 121, About window nib loading

The About controller uses the supported bundle nib loader and explicitly
owns the top-level window. The main controller keeps the reference it
already owns from allocation. The About window stays available for reuse
after close.

The same hosted test passed at `b05b476` and after migration. It checks
build information and credits on the real window, then verifies that closing
and reopening uses the same window. The standalone credits probe also passed.
The fresh universal Debug build removed one deprecated loader site on both
architectures. Atlantis dropped from 331 to 329 warning lines, and Lemuria
stayed at 694. See the [handoff](WarningResolutionHandoff.md#batch-121-checkpoint)
for verification artifacts.

### Batch 122, outgoing punctuation encoding

`RDAtlantisWorldInstance` now passes Foundation's default C-string
encoding explicitly when decoding the six punctuation literals in the
outgoing input path. The deprecated method used the same encoding.
The ellipsis replacement still runs before command handling. The five
remaining substitutions still run only when the outgoing encoding
cannot represent the input.

The standalone punctuation probe compiles the production replacements
and compares exact ASCII and UTF-8 bytes. It passed against the original
source at `706120f` and the replacement. See the
[handoff](WarningResolutionHandoff.md#batch-122-checkpoint) for build and test captures.

### Batch 123, canceling scrollback exports

Scrollback export writes to a temporary file in the destination directory.
Cancel discards that file. On success, Atlantis publishes it atomically and
then registers the live logger. Staged Append copies the original under an
exclusive advisory lock and checks the original's identity, size, and
modification date before publication. Those checks can detect changes from
writers that ignore the lock, with a race remaining for such writers.

HTML export defers stylesheet creation until scrollback writing succeeds.
It rejects a stylesheet path that resolves to the log destination.
Hosted tests cover exact destination bytes, cancellation and publication
in all three modes, a competing Atlantis logger, a writer that ignores
the lock, and deferred stylesheet creation and collision handling.
See the [handoff](WarningResolutionHandoff.md#batch-123-checkpoint) for captures.

### Batch 124, log dialog and progress sheet parent

Opening the log save dialog requires an active world and a key Lemuria
window showing a spawn in that world. A missing or unrelated window
is rejected before loading the dialog. The save panel passes its
validated parent through to the scrollback progress sheet.

The progress controller retains the top-level objects from the modern
bundle nib loader and presents the sheet through its parent window.
The focused hosted baseline established the parented flow and reproduced
the legacy no-key-window exception. The updated probes cover the dialog
guard, progress presentation with an explicit parent, and Cancel.

### Batch 125, log save dialog nib ownership

The log opener retains the top-level objects from the supported bundle
nib loader. The action releases its initial opener reference after
attempting to present the dialog. On a successful open, the save-sheet
completion keeps the opener alive and clears the accessory when the
sheet finishes.

The hosted guard test still verifies the valid and invalid window cases.
Its weak reference now verifies the opener survives while the sheet is
attached and releases after Cancel. See the
[handoff](WarningResolutionHandoff.md#batch-125-checkpoint) for the verification.

### Batch 126, formatted log options nib ownership

`RDFormattedText` retains the formatted options nib's top-level objects
for the logger's lifetime. If the nib cannot load, the dialog returns the
original options. The log save dialog releases its temporary logger after
retaining any accepted options. This also releases the temporary HTML
options logger through the same path.

The hosted test opens the formatted options dialog, clicks Cancel, and
reopens it to accept the displayed values. The standalone response probe
checks that only the exact accept code replaces the options. See the
[handoff](WarningResolutionHandoff.md#batch-126-checkpoint) for verification.

### Batch 127, per-window Rename Window sheets

The legacy AppKit probe showed that a second window could take over the
shared rename sheet. Each window now retains its own pending controller.
AppKit attaches the immovable sheet to that window, and the completion
applies a name only when Lemuria still registers the same window for
its UID. Parent close cancels the sheet and releases the controller.

The hosted check opens two sheets, confirms an independent draft,
cancels the other draft, and checks release after parent close. See the
[handoff](WarningResolutionHandoff.md#batch-127-checkpoint) for verification.

### Batch 128, save and close world Notepads

World shutdown removes the Notepad through Lemuria before removing
spawns and saving the world archive. This saves the current draft from
both docked and detached Notepads. The supported nib loader retains
the top-level objects for the controller's lifetime.

The hosted regression checks registry and window removal, the reopened
archive's exact text, and a surviving unrelated world. Controller release
remains part of the deferred Lemuria lifecycle work. See the
[handoff](WarningResolutionHandoff.md#world-notepad-teardown-review).

### Batch 129, Open Specific Logfile defaults

The action uses the selected log format's profile defaults and no longer
offers temporary per-action options. Existing archives already omit
overrides. The save-log dialog continues to offer format options. The
action retains its configuration nib's top-level objects through the
supported bundle loader.

The hosted regression checks the format picker and opens a real log
using a customized profile default. See the
[handoff](WarningResolutionHandoff.md#batch-129-checkpoint) for verification.

### Batch 130, line class configuration

New Mark Line as a Specific Class actions start with an empty string.
The action also uses an empty string when decoding an archive without
a class or executing with an unset value. Existing saved classes still
populate the editor and are written to matching lines. The action and
condition both retain their configuration nibs' top-level objects.

The Foundation probe exercises unset, empty, and nonempty writes. The
hosted test covers a new action, a legacy archive without a class, a
saved class, and the matching condition. See the
[handoff](WarningResolutionHandoff.md#batch-130-checkpoint) for verification.

### Batch 131, Focus on Specific Spawn configuration

The action uses the supported configuration nib loader and retains the
top-level objects while it owns the editor view. Teardown clears the
text field's delegate before releasing the view. The hosted test
reopens the configuration and exercises relative target lookup against
a real spawn. See the [handoff](WarningResolutionHandoff.md#batch-131-checkpoint).

### Batch 132, Set Spawn Prefix defaults

New actions and archives without a spawn name or prefix use empty
strings. An empty spawn name leaves the world alone. An empty prefix
for a named spawn clears the prefix, including when the action runs
before the spawn opens. The action retains the top-level objects from
the supported configuration nib loader.

The Foundation probe exercises missing, blank, and configured values.
The hosted test covers both fields, a pending prefix, and updating a
live spawn. See the [handoff](WarningResolutionHandoff.md#batch-132-checkpoint).

### Batch 133, Computer Idle configuration

Computer Idle retains the configuration nib's top-level objects and
clears the interval field's delegate on teardown. The editor test
verifies the initial value and reopens the view after a fractional edit.
The registry initialization bug remains deferred. See the
[handoff](WarningResolutionHandoff.md#batch-133-checkpoint).

### Batch 134, Active Spawn configuration

The configuration restores the original Active Spawn choices and keeps
the existing archive key and default. The condition uses the supported
nib loader, owns the top-level objects, and clears the pop-up's target
and action on teardown. The hosted test covers both choices, archive
round trips, matching, and release. See the
[handoff](WarningResolutionHandoff.md#batch-134-checkpoint).

### Batch 135, Specific Spawn configuration

The condition uses the supported nib loader and retains the top-level
objects. It clears the path field's delegate on teardown. The hosted test
checks the blank default, reopens the edited path, and verifies exact
matching and release. See the [handoff](WarningResolutionHandoff.md#batch-135-checkpoint).

### Batch 136, Delete All Scrollback configuration

The action uses the supported nib loader, retains its top-level objects,
and clears the target field's delegate on teardown. The hosted test
verifies the existing relative-name and full-path behavior with disposable
scrollback. The lookup fix remains deferred. See the
[handoff](WarningResolutionHandoff.md#batch-136-checkpoint).

### Batch 137, Display Notification configuration

The action owns its configuration nib's top-level objects and clears
both text field delegates on teardown. The hosted test verifies that the
editor restores the title and body and that the view releases. See the
[handoff](WarningResolutionHandoff.md#batch-137-checkpoint).

### Batch 138, Copy or Move to Spawn configuration

The action owns its configuration nib objects and clears the control
connections on teardown. An unset destination skips routing and shows
a modal explanation at most once per launch. Existing explicit
destinations keep their copy and move behavior. See the
[handoff](WarningResolutionHandoff.md#batch-138-checkpoint).

### Batch 139, Timer and World Idle configuration

Both conditions retain their configuration nib objects and clear the
interval field's delegate on teardown. The hosted test covers editing,
archive restoration, and view release. Condition creation remains
deferred. See the [handoff](WarningResolutionHandoff.md#batch-139-checkpoint).

### Batch 140, Set Variable configuration

The action retains its configuration nib objects and clears the field
delegates and scope pop-up connection on teardown. Hosted coverage
checks the reopened editor and view release. Variable validation is
deferred. See the [handoff](WarningResolutionHandoff.md#batch-140-checkpoint).

### Batch 141, String Match and Variable Match configuration

A separate commit, `59e0643`, put the Variable Match menu options in the
order used by the saved match values. Exact and substring matching keep
their existing behavior when loading saved conditions.

Both conditions retain their nib-owned objects and clear their editor
connections on teardown. Discarded Event Editor condition rows release
their references to the reusable view. Hosted tests cover reopening with
edited fields, archive round trips, and row refresh, cancellation, and
confirmed removal. See the [handoff](WarningResolutionHandoff.md#batch-141-checkpoint).

### Batch 142, Complex and Negated Condition configuration

Commit `7bdeef6` records the hosted test that reproduces a missing child
in a newly created Complex Condition. The loader migration preserves
the current initialization behavior. Both editors own their top-level
nib objects, detach their nested rows, and release the views they own.
See the [handoff](WarningResolutionHandoff.md#batch-142-checkpoint).

### Batch 143, Highlight Text configuration

The action owns the editor nib objects and clears its color control
connections on teardown. Replacing or disabling a color releases the
previous value. The hosted test checks both rendered attributes,
reopening the editor, disabling foreground color, and view release.
See the [handoff](WarningResolutionHandoff.md#batch-143-checkpoint).

### Batch 144, Action and Condition Pickers

Both picker controllers own their top-level nib objects. The hosted
test checks that both panels survive the loader's autorelease pool
and release with their owners. The current menus still call the event
editor directly. [Batch 163](#batch-163-legacy-picker-sheets) removed
the legacy sheets. See the [handoff](WarningResolutionHandoff.md#batch-144-checkpoint).

### Batch 145, Speak Text configuration

The action owns its configuration nib objects and clears the text
field delegate on teardown. The hosted test checks reopening, archive
round trips, and editor release. See the
[handoff](WarningResolutionHandoff.md#batch-145-checkpoint).

### Batch 146, Substitute Text configuration

Commit `1f14bcf` records the standalone cases for an unset, empty, and
populated replacement. The loader migration owns the top-level editor
objects and clears both field delegates on teardown. The hosted test
checks restoration and view release. See the
[handoff](WarningResolutionHandoff.md#batch-146-checkpoint).

### Batch 147, Display Status Text configuration

The action owns its editor nib objects and clears both field delegates
on teardown. The hosted test covers the default destination, edited
text and target restoration, and view release. See the
[handoff](WarningResolutionHandoff.md#batch-147-checkpoint).

### Batch 148, World Main and Info configuration

World Main and Info load their configuration nibs through the base tab.
The base tab owns the top-level objects through the final preference
commit. Hosted tests cover persistence and view release. The reconnect
and status bar characterization tests record the deferred Info draft
loss. See the [handoff](WarningResolutionHandoff.md#batch-148-checkpoint).

### Batch 149, World Variables and Highlights configuration

Both tabs use the shared loader and complete their final preference
commit before releasing their model and editor objects. Hosted coverage
checks saved edits and view release. The test for restored world
variables records the deferred behavior in commit `6c1bb17`. See the
[handoff](WarningResolutionHandoff.md#batch-149-checkpoint).

### Batch 150, script action configuration

The action owns its editor nib objects and clears its text and pop-up
callbacks on teardown. Hosted coverage checks restoring the source and
language, preserving an unavailable language, and releasing the view.
See the [handoff](WarningResolutionHandoff.md#batch-150-checkpoint).

### Batch 151, World Spawn configuration

The Spawn tab uses the shared loader and commits before detaching table
and outline callbacks and releasing its model. Hosted coverage verifies
that an edited record saves and that the view and editor record release.
The status bar reset remains deferred and is covered by the
characterization in `da1f071`. See the
[handoff](WarningResolutionHandoff.md#batch-151-checkpoint).

### Batch 152, World Formatting configuration

The Formatting tab owns the nib objects through the last preference
commit and detaches its color controls on teardown. Hosted coverage
checks saving an explicitly selected codepage and releasing the view.
Commit `54fe2c7` records the deferred high-bit codepage overwrite.
See the [handoff](WarningResolutionHandoff.md#batch-152-checkpoint).

### Batch 154, untouched preference commit characterization

Batch 154 adds tests only. It fills a world, a character and the global
world with non-default values for every key the configuration tabs
write, commits each editor without edits and compares every saved key.
The tests record the
[untouched commit rewrites](DiscoveredBugs.md#untouched-commits-rewrite-other-saved-preferences)
for review with the other stale preference editor writes. Batch 153
remains paused. See the [handoff](WarningResolutionHandoff.md#batch-154-checkpoint).

### Batch 155, saved encoding read

Connection setup reads `atlantis.encoding` with `unsignedIntValue`
instead of `intValue`, so Core Foundation encodings with the high bit
set are no longer sign-extended. A hosted loopback test covers exact
Big 5 bytes in both directions, telnet CHARSET preferring the saved
encoding and a value archived signed. See the
[handoff](WarningResolutionHandoff.md#batch-155-checkpoint).

### Batch 156, saved codepage restore

The World Formatting editor restores the codepage menu with
`unsignedIntValue` and saves nothing when no menu item is selected, so
untouched commits keep high-bit codepages and IDs missing from the
menu. Tests cover UTF-16BE stored as unsigned, `NSUInteger` and signed
numbers, an unknown ID, and the World Defaults and Address Book commits.
See the [handoff](WarningResolutionHandoff.md#batch-156-checkpoint).

### Batch 157, Spawns loader

The World Spawn editor loads the main spawn's weight, activity, line
limit and status bar whether or not a spawn dictionary exists, and
copies each child's status bar from its saved record. Tests cover
opening the editor, runtime status bar toggles, the World Defaults and
Address Book commits, and untouched world, character and global
commits. See the [handoff](WarningResolutionHandoff.md#batch-157-checkpoint).

### Batch 158, Address Book rebuild

`setWorldCollection:` reloads the outline as soon as it releases its
records, so a world update posted while it builds editors, such as a
lazily assigned UUID, no longer reaches released records. A hosted test
rebuilds with a selected row and a world without a UUID. See the
[handoff](WarningResolutionHandoff.md#batch-158-checkpoint).

### Batch 159, tab-switch commits

The world configuration editor commits the outgoing tab inside a sync
update, as `commitAll` does. The Info tab reads its website,
description and icon before saving any of them, because a save outside
a sync update reloads the tab and its description string is live.
Tests cover a tab switch and a direct commit with all three changed.
See the [handoff](WarningResolutionHandoff.md#batch-159-checkpoint).

### Batch 160, adopt external removals

World Variables, Events and Aliases remember whether they loaded their
value from the store. When another writer removes that value, the tab
switches to an empty dictionary or collection instead of saving the
old one back at commit. A world that never had the value keeps the
first draft through unrelated updates. See the
[handoff](WarningResolutionHandoff.md#batch-160-checkpoint).

### Batch 153, MCP Local Editor loader

The MCP Local Editor loads its nib with
`loadNibNamed:owner:topLevelObjects:` and releases the retained
top-level objects in `dealloc`. The edit handler discards the
initializer result explicitly and keeps the creation reference, which
holds the editor open as before. Hosted tests record the editor's
contents, Send response, Close and lifetime, including staying open
after its world closes. The ownership change is proposed in
[Discovered Bugs](DiscoveredBugs.md#mcp-local-editor-remains-open-when-its-world-closes).
See the [handoff](WarningResolutionHandoff.md#batch-153-checkpoint).

### Batch 161, Address Book loader

The Address Book loads its nib with `loadNibNamed:owner:topLevelObjects:`
and releases the retained top-level objects in `dealloc`. The deprecated
loader never released its retain on the window, so a released Address
Book left its window alive; the window is now freed with its controller
unless AppKit still holds it because it has been on screen. The main
controller keeps its Address Book for the life of the app, so the app's
behavior is unchanged. Hosted tests record the window, outlets,
delegates and inserted connection column, and the window's release.
See the [handoff](WarningResolutionHandoff.md#batch-161-checkpoint).

### Batch 162, MUSH editor ruler

`RDMonospaceRulerView` fills the ruler with `textBackgroundColor`
alongside the editor's text view. The system color can change the
exact dark-mode shade. The production drawing check verifies the
background and a visible tick in light and dark appearances.
Run it with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 Tests/WarningResolution/test_monospace_ruler_drawing.py -v`.
See the [handoff](WarningResolutionHandoff.md#batch-162-checkpoint).

### Batch 163, legacy picker sheets

The Action and Condition Picker classes retain their menu builders.
This batch removed the old modal entry points in the World Events,
World Aliases and application preferences delegates, the picker
callbacks, and both sheet nibs. The Event Editor and nested conditions
continue to build menus with the same classes, titles, targets and
selectors.

The standalone menu test checks choice order, titles, target, selectors,
represented classes and empty menus. Run it with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 Tests/WarningResolution/test_event_picker_menus.py -v`.
The hosted Events editor test dispatches both menus to the selected
event and checks that no sheet opens.

A hosted probe on `376d70a` invoked the legacy World Events method
directly and confirmed that Add Action could modify an event after
its collection was replaced. The patch and log are under
`/tmp/atlantis-batch162.HsmIV9`. See the
[handoff](WarningResolutionHandoff.md#batch-163-checkpoint).

### Batch 164, hotkey capture sheet lifecycle

Commit `3f34bb1` removed `PTKeyComboPanel.xib` from the app's Resources
phase. A hosted probe through Add Hotkey reproduced the resulting
missing-nib exception. With the compiled nib restored in a disposable
app, the sheet attached, but closing the parent left the callback
target alive. The probes are under `/tmp/atlantis-batch164.kv1rHp`.

Commit `0307b0d` restores the existing XIB to Resources and exercises
Cancel and OK through the hosted Hotkeys pane. The lifecycle change
uses the parent window's sheet completion block to own the callback
target and hotkey for the pending capture. It cancels on parent close
and prevents a second presentation from overwriting a pending capture.

The standalone test checks that both callback objects release on parent
close. Run it with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 Tests/WarningResolution/test_hotkey_sheet_lifecycle.py -v`.
See the [handoff](WarningResolutionHandoff.md#batch-164-checkpoint).

### Batch 165, MUSH styled paste

`RDMUSHTextView` uses AppKit's validated attributed replacement when
pasting `RDTextType`. It replaces marked text or the first selection,
then moves the insertion point after the pasted text. AppKit validates
the edit, registers Undo, and posts text-change notifications. The
pasteboard archive and plain-text copy formats retain their existing
representations.

The standalone test covers styled Unicode, a vetoed edit, selection,
Undo and marked text with an isolated pasteboard. Run it with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 Tests/WarningResolution/test_mush_styled_paste.py -v`.
The hosted test copies and pastes through the actual MUSH editor in the
disposable app profile. See the
[handoff](WarningResolutionHandoff.md#batch-165-checkpoint).

### Batch 166, Address Book confirmation sheets

The Address Book's shared Yes and No helper now presents an `NSAlert`
with a window completion handler. It replaces the legacy delegate sheet
that passed an unretained `AddressBookRecord` through `contextInfo`. The
handler retains its record until the sheet ends and performs the
confirmed action only for `NSAlertFirstButtonReturn`. Duplicate
connection, world removal and character removal each use a named action
on the record: `connectAnotherCopyOfRecord:`, `removeWorldRecord:` and
`removeCharacterRecord:`. Return still selects Yes and Escape selects No.

Under the [recorded decision](WarningResolutionHandoff.md#decision-cancel-pending-confirmations-on-collection-replacement),
`setWorldCollection:` ends any pending confirmation with the No result
before it releases the old records. The Address Book tracks one pending
confirmation. A second request while one is attached is ignored, so it
cannot replace the confirmation the user is answering.

The hosted tests cover Yes and No for both removals and a second
connection to the loopback fixture. They also replace the collection
while each confirmation is attached. Before the change, all three
replacement checks failed with the sheet still attached. Afterward, the
sheet closes, nothing is removed or connected, and the old record is
released. A later confirmation on the replacement collection still
works. See the [handoff](WarningResolutionHandoff.md#batch-166-checkpoint).

### Batch 167, profile archives

`Core/AtlantisProfile.m` adds `RDAtlantisReadArchive` and
`RDAtlantisWriteArchive`, which the main controller now uses for
`hotkeys.akb`, `toolbarEvents.atb` and `globals.awd`. They follow the
[secure coding non-goal](WarningResolutionWorkplan.md#non-goal-secure-coding-for-archives).
The writer encodes with `archivedDataWithRootObject:requiringSecureCoding:NO`
and writes atomically, as `archiveRootObject:toFile:` did, producing the
same bytes. A failed write is logged and leaves the existing file in place.
The reader decodes with secure coding off and the
set-error-and-return failure policy. It returns nil for a missing,
corrupt or empty file, and for a root of the wrong class, and logs
everything except a missing file.

One behavior changes. The deprecated reader returned a wrong-class root,
which the controller would then message as a collection. The new reader
rejects it, and the controller falls back to defaults as it does for a
missing file. The deprecated reader already returned nil for a corrupt
file without raising. The hosted test fixtures for the hotkey and
toolbar panes now decode with `NSKeyedUnarchiver` directly.

The standalone test records the deprecated calls' behavior and compares
the helpers with them in the same run. Run it with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 Tests/WarningResolution/test_profile_archives.py -v`.
A hosted smoke test saves all three archives through the controller in
the disposable profile and decodes them independently of the app's
reader. See the [handoff](WarningResolutionHandoff.md#batch-167-checkpoint).

### Batch 168, world archive writers

`saveAllWorlds`, `saveDirtyWorlds` and `saveWorld:` in
`Worlds/WorldCollection.m` write through `RDAtlantisWriteArchive`. Which
worlds each writer selects is unchanged. The archive bytes match
`archiveRootObject:toFile:`. A failed write is logged and keeps the
existing file. As before, a world clears its dirty flag while it is
encoded, so a failed write still clears the flag. Saving all worlds at
quit writes it again. The ANSI color test decodes its world fixture with
`NSKeyedUnarchiver` directly.

The standalone test extracts the three writers from the source and runs
them against stub worlds before and after the change. Run it with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 Tests/WarningResolution/test_world_archive_saving.py -v`.
The world loading test has no `__main__` block. Run it with
`python3 -m unittest -v Tests/WarningResolution/test_world_archive_loading.py`.
See the [handoff](WarningResolutionHandoff.md#batch-168-checkpoint).

### Batch 169, MUSH clipboard format

`RDMUSHTextView` copies styled text as a keyed archive, with secure coding
off, under the private type `net.riverdark.atlantis.attributed-text`,
alongside the plain-text copy. It no longer writes `RDTextType`. Paste
reads the new type first through `RDAtlantisDecodeArchive`, which
`Core/AtlantisProfile.m` now shares with the profile archive reader.
Then it reads legacy `RDTextType` data through `NSUnarchiver`, because
Lemuria's `RDTextView` copy and earlier Atlantis builds still write it.
Otherwise it falls back to the default paste. The legacy call is the
effort's first [warning suppression](DiscoveredBugs.md#warning-suppressions).

Malformed styled data, or a root that is not an attributed string,
falls back to the plain-text copy. Before the change, a malformed
`RDTextType` payload decoded to nil, which `paste:` passed to
`performValidatedReplacementInRange:`, raising an exception. Older
builds see only the plain-text copy from new builds.

The standalone paste test runs the batch 165 replacement checks with
legacy and keyed fixtures and covers three malformed cases. Before the
change, only the legacy fixture passed. The pasteboard type test now
checks that copy writes the keyed type and not `RDTextType`. Run them with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 -m unittest -v Tests/WarningResolution/test_mush_styled_paste.py Tests/WarningResolution/test_pasteboard_string_types.py`.
See the [handoff](WarningResolutionHandoff.md#batch-169-checkpoint).

### Batch 170, toolbar icon picker

The custom toolbar icon picker in `Toolbar System/ToolbarUserEvent.m`
sets the panel's `directoryURL`, calls `runModal` and reads `URL`. It
still references the selected file with `initByReferencingURL:`, so
archived icons keep their old form. It accepts the selection only if
the image is valid, then saves the selected file's directory. Otherwise
it keeps the current icon and the last saved directory and beeps. This
fixes [#57](DiscoveredBugs.md#preserve-the-toolbar-icon-when-a-selected-file-is-invalid).

`testIconPickerKeepsTheIconWhenTheFileIsNotAnImage` in
`ToolbarEventPreferencesTests` stubs both the current and the deprecated
panel calls. It selects a generated PNG and then a text file named
`notes.png`. It runs only under `Tests/Smoke/run.py` with a disposable
profile, and it restores the saved image directory afterward. See the
[handoff](WarningResolutionHandoff.md#batch-170-checkpoint).

### Batch 171, Sparkle update feed

This fork has no update feed, so the app no longer starts Sparkle.
`applicationDidFinishLaunching:` no longer calls `resetUpdateCycle`, and
`Info.plist` no longer has `SUFeedURL` or `SUPublicEDKey`. Builds can't
check the original Atlantis feed or install an upstream release. Check
for Updates stays in the Atlantis menu. It now runs the alert from
`updatesUnavailableAlert`, which says the fork is pre-production and can
only be built from source. `Sparkle.framework` stays embedded and linked
until removing it is reviewed as a packaging change. A fork feed is
tracked in [#65](https://github.com/jimcheng256/Atlantis/issues/65).

`testUpdateFeedIsDisabledAndCheckForUpdatesExplainsWhy` checks the
bundle's feed keys, the menu item's target, and the alert's style, text
and button. It doesn't run the modal alert. The verification also lists
the binary's undefined symbols and the built `Info.plist`. With no
updater class referenced and no nib creating one, launch has no path
that contacts a feed, with or without `--profile-directory`. See the
[handoff](WarningResolutionHandoff.md#batch-171-checkpoint).

### Batch 172, speech synthesis

The Speak Text action (`Event System/Actions/Action-TextSpeak.m`) and
`ScriptBridge speakText:` now use `AVSpeechSynthesizer`. Each keeps one
synthesizer alive for its lifetime. A new request stops the current
speech at `AVSpeechBoundaryImmediate`, then speaks an
`AVSpeechUtterance` with `prefersAssistiveTechnologySettings` set, so
the Spoken Content voice and rate apply. The action no longer speaks
when the expanded text is nil, and its `initWithString:` no longer
creates a second synthesizer over the one from `init`. Saved Speak Text
actions encode only their text, so the archive format is unchanged.

The planned voice probe rendered the same sentence with the setting on,
with no voice set, and with Samantha set explicitly. All three gave
identical audio, but Samantha is both the Spoken Content voice and the
en-US default on the test Mac, so the probe couldn't tell the cases
apart. On 2026-12-05 the user accepted the change without that proof.
Checking with a non-default Spoken Content voice remains a manual
listening check.

`testSpeakTextActionAndScriptBridgeSpeakAndInterrupt` plays brief
audio. On either implementation, it checks that both paths start
speaking. With `AVSpeechSynthesizer`, it also checks that each path
keeps one synthesizer, and that the long first request ends before the
second starts, within two seconds. Utterances queue, so the second
request can start that soon only if the first was stopped. macOS
reports the stopped utterance through `didFinish` rather than
`didCancel`, so the test treats either as the end. The existing
`testSpeakTextEditorKeepsItsConfiguredText` still round-trips a saved
action. See the [handoff](WarningResolutionHandoff.md#batch-172-checkpoint).

### Batch 173, incoming link schemes

`RDURLFilter filterInput:` links a URL from world output only if its
scheme is `http`, `https` or `mailto`, compared case-insensitively.
Bare `www.` text still links as `http://`. `telnet`, `file` and every
other scheme stay plain text. The fixed allowlist replaces the
deprecated `LSGetApplicationForURL` lookup, along with the application
URL it leaked. Finding where a link starts and ends, and trimming its
trailing punctuation, are unchanged. This resolves
[#32](DiscoveredBugs.md#limit-clickable-schemes-in-incoming-links). The
broader link policy remains in
[#63](https://github.com/jimcheng256/Atlantis/issues/63).

`test_incoming_url_ranges.py` keeps its end-of-string check and adds a
scheme check. It stubs the application lookup so the old code's output
doesn't depend on installed applications. Run it with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 -m unittest -v Tests/WarningResolution/test_incoming_url_ranges.py`.
See the [handoff](WarningResolutionHandoff.md#batch-173-checkpoint).

### Batch 174, shared URL shortener

`Misc/RDURLShortener.h` and `.m` are new app sources in the Misc group.
They replace the `shrinkURL:` copies in the outgoing URL filter, the
input view's Shrink URL menu item and the Shrink URL action.
`RDShortenURL` escapes the address with the same delimiters as the old
`CFURLCreateStringByAddingPercentEscapes` call, builds the request with
`NSURLComponents`, and fetches `https://tinyurl.com/api-create.php`
through an ephemeral `NSURLSession`. The request times out after five
seconds, plus one second of grace if the session never calls back. The
helper returns nil unless the response is a 200 whose trimmed body is
one `https://tinyurl.com/` URL. Its result is autoreleased, which fixes
the leaked results in [#33](DiscoveredBugs.md#fix-small-leaks-in-url-shortening-and-the-script-action).

On nil, the outgoing filter sends the address as typed, and the menu
item and the action beep without changing the input. Before, a failed
request returned an empty string that removed the address from the
command. The outgoing filter now rewrites only addresses that begin
with `http://` or `https://`, including bare `www.` text, which it
prefixes with `http://`. Softcode and other text containing `://` is
sent unchanged. The request still blocks command submission until it
finishes or times out. The end-of-command off-by-one is unchanged and
remains queued.

`test_url_shortening.py` runs the helper against a stub URL protocol
covering success, an `http` body, HTML, another host, an empty body,
HTTP 500 and a stalled request. It also checks that the request URL
matches the old escaping byte for byte. A second test extracts
`filterOutput:` and runs it against a stub shortener. Set
`ATLANTIS_URL_FILTER_TEST_SOURCE` to run it against an older revision.
Run both with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 -m unittest -v Tests/WarningResolution/test_url_shortening.py`.
See the [handoff](WarningResolutionHandoff.md#batch-174-checkpoint).

### Batch 175, MUSH Text Editor ownership

This batch implements the owner's reduced plan for `Misc/MUSHTextEditor.m`:

- `init` loads the nib with `loadNibNamed:owner:topLevelObjects:` and
  keeps the top-level objects until `dealloc`. It no longer clears the
  font, ruler and layout manager that `awakeFromNib` creates, so the
  first open reuses them instead of installing a second ruler.
- `dealloc` releases the world, font, layout manager, ruler and nib
  objects, then calls `[super dealloc]` last.
- `RDMUSHTextView recolorCursor` releases its copied I-beam image.

`testMUSHTextEditorKeepsStartupObjectsAndReleasesThem` creates a
disposable editor and opens it for a temporary world. It converts draft
text, reopens, closes, and checks weak references after the autorelease
pool drains. The old code failed the startup-object, ruler-reuse and
window-release checks. After the change, the controller, window and
startup ruler are released.

The editor's text view, storage, container and layout manager still
outlive a disposable editor. This is
[logged and deferred](DiscoveredBugs.md#mush-editor-text-system-outlives-a-disposable-editor),
and the layout manager check is a strict expected failure. The first
version of the test also used a bare `RDAtlantisWorldInstance`, whose
teardown raised on a nil base path. The test now uses the temporary-world
fixture.

An x86_64 analyzer run before and after the change confirmed that the
`_rdWorld` read after deallocation and the `iBeamImg` leak are gone.
Only the existing dead-store reports remain in these files. As the
reduced plan allows, AddressSanitizer and Instruments tracing were
skipped. See the [handoff](WarningResolutionHandoff.md#batch-175-checkpoint).

### Batch 176, outgoing URL end offset

`RDURLFilter filterOutput:` now ends a URL that reaches the end of the
command at `[searchString length]`, matching the incoming fix in
`f767a42`. Before, it used `length - 1`, so it shortened the URL without
its last character and left that character after the replacement. This
resolves [#64](DiscoveredBugs.md#outgoing-urls-lose-their-last-character-at-the-end-of-a-command).

`test_url_shortening.py` passes its cases to the `filterOutput:` probe
as arguments and adds `test_filter_keeps_the_last_character_at_the_end_of_a_command`.
It covers a URL at the very end of the command, a URL followed by a
delimiter, trailing punctuation, and a failed request at the end. See
the [handoff](WarningResolutionHandoff.md#batch-176-checkpoint).

### Batch 177, sidebar test main actor isolation

This change is test-only. In `Tests/AtlantisTests/SpawnListSidebarTests.swift`,
the nested `color(at:)` helper in `testSidebarDrawsAboveContentPane` and
the private `assertContentsFill(_:_:line:)` helper are now `@MainActor`.
All their callers were already main-actor tests, so no caller changed.
This removes the 12 warning lines from main-actor view properties used
in nonisolated contexts. See the [handoff](WarningResolutionHandoff.md#increment-5-review-gate).

## Sixth-increment batches

The XIB warnings come from deployment versions older than the app's
macOS 13.5 minimum, most of them 10.7. ibtool reports each such file,
and two other warnings follow from the old target: automatic preferred
width for wrapping text before 10.11, and leading or trailing image
positions before 10.12. Raising a XIB's deployment version to 13.0
(`130000`, as [batch 134](#batch-134-active-spawn-configuration) did for
`CondConf_ViewActive.xib`) clears all three.

With an old target, ibtool writes a nib package that holds a legacy
`keyedobjects.nib` and versioned variants such as
`keyedobjects-101300.nib`. AppKit loads the newest variant the system
supports. A probe confirmed this on macOS 26: a package whose legacy
file was corrupt still loaded, and a package whose 10.13 variant was
corrupt did not. With the 13.0 target, ibtool writes one flat nib. For
most XIBs that nib is byte-identical to the variant the app loaded
before, so the change has no runtime effect.

`Tests/WarningResolution/test_xib_deployment_targets.py` verifies each
migrated XIB. It compiles the XIB with the build's ibtool flags and
asserts that no warnings remain. It then rebuilds the original nib from
the same XIB with its recorded deployment version and edits restored,
and compares the original's 13.5 runtime variant with the new nib. If
the bytes differ, it hosts both nibs in windows, lays them out at their
own size and 150 points larger, and compares the view tree, the key view
links and a digest of the rendered pixels. Each batch adds its XIBs to
the test's `MIGRATED` table. Run it with
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 -m unittest -v Tests/WarningResolution/test_xib_deployment_targets.py`.

### Batch 178, event action configuration views

The nine action configuration XIBs in `Event System/Actions` now target
macOS 13.0: `ActionConf_ClearSpawn`, `ActionConf_FocusSpawn`,
`ActionConf_HighlightText`, `ActionConf_LogOpen`,
`ActionConf_Notification`, `ActionConf_SendStatus`, `ActionConf_SendText`
(previously 10.8), `ActionConf_SpawnPrefix` and `ActionConf_TextSpawn`
(previously 10.7). Before the edit, both XIB test assertions failed for
all nine files. Afterward, all nine compiled without warnings to nibs
byte-identical to the 10.13 variants the app loaded before. See the
[handoff](WarningResolutionHandoff.md#batch-178-checkpoint).

### Batch 179, event condition configuration views

The seven condition configuration XIBs in `Event System/Conditions` now
target macOS 13.0: `CondConf_Collection`, `CondConf_LineClass`,
`CondConf_Negate`, `CondConf_StringMatch`, `CondConf_Timer`,
`CondConf_VariableMatch` and `CondConf_ViewName`, all previously 10.7.
Before the edit, both XIB test assertions failed for all seven files.
Afterward, all seven compiled without warnings to nibs byte-identical
to the 10.13 variants the app loaded before. See the
[handoff](WarningResolutionHandoff.md#batch-179-checkpoint).

### Batch 180, log options

The log save options panel, `English.lproj/LogOptionPanel.xib`, and the
formatted log options, `Log System/LogConf_Formatted.xib`, now target
macOS 13.0 instead of 10.7. Before the edit, both XIB test assertions
failed for both files. Afterward, both compiled without warnings to
nibs byte-identical to the 10.13 variants the app loaded before. See
the [handoff](WarningResolutionHandoff.md#batch-180-checkpoint).

### Batch 181, world preference panes

The five world preference pane XIBs in `Preferences/World` now target
macOS 13.0 instead of 10.7: `WorldConf_Formatting`, `WorldConf_Highlights`,
`WorldConf_Main`, `WorldConf_Spawns` and `WorldConf_UserConf`. Before the
edit, both XIB test assertions failed for all five files. Afterward, all
five compiled without warnings.

Formatting and Main compile to nibs byte-identical to the 10.13 variants
the app loaded before. Highlights, Spawns and UserConf contain tables,
and their old packages also held a macOS 11 variant, which the app
loaded. The new nibs differ from it in one archived size: the initial
frame of the private `NSHardPocketView` behind each table header. AppKit
replaces that frame during layout. After hosted layout at the panes'
own sizes and 150 points larger, the view trees, key view links and
rendered pixels match. A one-point change to a frame in the original
Highlights pane failed the same comparison, which confirmed that the
comparison detects layout changes. See the
[handoff](WarningResolutionHandoff.md#batch-181-checkpoint).

### Batch 182, event editor

`Event Configuration Kit/EventEditor.xib` now targets macOS 13.0
instead of 10.7. With the 10.7 target, ibtool reported three warnings.
Raising the target cleared them but reported that the old-style box
type is deprecated since macOS 10.15. That box has no border or title.
It only groups the New Event and Remove Event buttons and the condition
and action tabs, so a borderless custom box replaces it. ibtool then
reported no warnings.

The new nib is not byte-identical to the variant the app loaded before.
The XIB test records the box edit and rebuilds the original nib with
the old-style box. It ignores the box type value and the private
`_NSBoxCustomView` that AppKit adds inside custom boxes. After hosted
layout at the editor's own size and 150 points larger, the view trees,
key view links and rendered pixels match. Before the edit, the test
could not rebuild the original because the recorded custom box was not
yet in the XIB. See the
[handoff](WarningResolutionHandoff.md#batch-182-checkpoint).

### Batch 183, remaining windows and the main menu

The last six XIBs with old deployment versions now target macOS 13.0:
`English.lproj/MainMenu.xib`, `Misc/AboutBox.xib`,
`Misc/RenameWindowPicker.xib`, `MCP System/MCPLocalEditor.xib` and
`Worlds/AddressBook.xib` were 10.7, and `Misc/MUSHTextEditor.xib` was
10.10. Before the edit, both XIB test assertions failed for all six
files. Afterward, all six compiled without warnings to nibs
byte-identical to the variants the app loaded before. For the Address
Book, that was the macOS 11 variant.

All 48 XIBs now target 13.0, except `English.lproj/PTKeyComboPanel.xib`.
Its deployment element names no version, so it follows the project
target and never produced a warning. The XIB test covers all 30 files
this increment changed. See the
[handoff](WarningResolutionHandoff.md#batch-183-checkpoint).

## Seventh-increment batches

Increment 7 covers Atlantis project and build settings. At its start,
the build had five Atlantis warning lines: one bundle identifier line
and four hosted-test linker lines. Two project diagnostics without a
path also apply to the Atlantis target: the traditional headermap
style and a Run Script phase without outputs. The two
`appintentsmetadataprocessor` lines come from Xcode, and the Lemuria
headermap line belongs to Lemuria's settings, so both stay outside the
workplan.

### Batch 184, hosted test deployment target

The `AtlantisTests` target now targets macOS 14.0 instead of 13.5 in
both configurations. Xcode's `XCTest.framework` and
`libXCTestSwiftSupport.dylib` are built for 14.0, so linking them into a
13.5 test bundle produced one warning per library and architecture.
The app, the project-level settings and Lemuria stay at 13.5, as the
owner decided. Raising the whole project is tracked in
[#67](https://github.com/jimcheng256/Atlantis/issues/67). The built app
binary still declares a 13.5 minimum, and the test bundle declares 14.0,
for both architectures. No test code uses availability checks. See the
[handoff](WarningResolutionHandoff.md#batch-184-checkpoint).

### Batch 185, app bundle identifier

The app target now sets `PRODUCT_BUNDLE_IDENTIFIER` to
`net.riverdark.Atlantis` in both configurations, and `Info.plist` reads
`CFBundleIdentifier` from `$(PRODUCT_BUNDLE_IDENTIFIER)`. Before, the
plist named the identifier directly and the build setting was empty, so
Xcode warned that the two differ. The identifier selects the preferences
domain, so it must not change. The built `Info.plist` is byte-identical
to batch 184's. Only the build reads the source `Info.plist`: the
version script writes `InfoPlist.strings`, and `Info.template` is not
part of the project. The smoke runner still rewrites the built
identifier for its disposable copy. The test target keeps
`org.riverdark.AtlantisTests`. See the
[handoff](WarningResolutionHandoff.md#batch-185-checkpoint).

### Batch 186, header search mode

The app target now sets `ALWAYS_SEARCH_USER_PATHS` to NO in both
configurations. Unset, it defaulted to YES, and Xcode warned that the
traditional headermap style it implies is no longer supported. With NO,
angle-bracket imports no longer search the project's own headers. No
source relies on that: every angle-bracket import names a system
framework, Lemuria or OgreKit, and no two project headers share a file
name. The fresh build compiled all 426 objects. Their dependency files
list the same headers as in batch 185, covering 3,672 project-header
references. Lemuria's own headermap warning stays with Lemuria's
settings. See the [handoff](WarningResolutionHandoff.md#batch-186-checkpoint).

### Batch 187, version check link script

The app target's Run Script phase replaces the `Atlantis-SystemVersionCheck`
symlink in `Contents/MacOS` with a link to `Atlantis`. It declares no
outputs, so it ran on every build, and Xcode warned about that. The
phase is now marked `alwaysOutOfDate`, which is Xcode's "Based on
dependency analysis" option unchecked. It keeps running on every build
and reports a note instead of a warning, like the `GenerateVersionInfo`
script. A fresh build created the link, and an incremental rebuild ran
the phase again.

The link dates from 2007, when Atlantis checked for Mac OS X 10.3.9.
`Package/Atlantis-SystemVersionCheck` is a PowerPC and i386 binary that
no build phase copies, and nothing in `Info.plist` or the source names
the link. Removing them is a packaging change for the owner to decide,
so this batch keeps them. See the
[handoff](WarningResolutionHandoff.md#batch-187-checkpoint).

### Batch 188, reconnect test wait

`testLiveReconnectDiscardsWorldInfoDraft` waited for the world's
connection statistic to reach two and then asserted that the loopback
fixture had recorded two connections. The fixture records connections in
a handler on the main queue, so its count can trail the statistic. That
happened once in the batch 187 smoke run. The wait now also requires the
fixture's count, as the other loopback tests already do. This is a
test-only change. A fresh build ran the smoke suite three times, and all
198 tests passed each time. See the
[handoff](WarningResolutionHandoff.md#batch-188-checkpoint).

### Batch 189, version check removal

The owner approved removing the version check leftovers that batch 187
kept. The app target's Run Script phase, which linked
`Atlantis-SystemVersionCheck` to the executable, is gone. So are the
project's file reference to `Package/Atlantis-SystemVersionCheck` and
that 2007 PowerPC and i386 binary. No build phase copied the binary, and
the compiled DMG script in `Package` does not name it. `Changelog.txt`
keeps its 2007 entry as history.

Fresh builds before and after the change used the same source and
Derived Data paths. The app bundles had 475 and 474 entries. The only
difference was the missing `Contents/MacOS/Atlantis-SystemVersionCheck`
symlink. The other 474 entries, including the executable and the
embedded test bundle, were byte-identical. Anything outside the
repository that launched Atlantis by that path would now fail. Launch
Services uses `CFBundleExecutable`, which names `Atlantis`. See the
[handoff](WarningResolutionHandoff.md#batch-189-checkpoint).
