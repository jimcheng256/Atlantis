# Engineering learnings

Record verified findings here when they are likely to save time in a future
session. Include the affected code path, what was observed, and how it was
verified. Update entries when the implementation changes. Use feature docs
for detailed design and test instructions.

## Objective-C and Swift interoperability

- Nib loading invokes the owner's `awakeFromNib` before returning.
  Clearing owning ivars afterward can discard objects created during that
  callback. The MUSH editor's first-open hosted probe found detached startup
  rulers and layout managers still alive after autorelease pool drainage.
  Check both the controller's references and AppKit's installed objects.
  Closing a reusable window keeps its controller alive, so teardown coverage
  must explicitly drop a disposable controller's final references.
  The [MUSH editor handoff](WarningResolutionHandoff.md#mush-text-editor-ownership-review)
  records the runtime and static-analysis evidence and remaining release check.

- Check the actual Objective-C selector behind a Swift initializer or
  factory call. During the preferences migration, the importer suggested
  `RDAtlantisMainController()` for `+controller`, but the compiled call
  allocated an instance and sent `-init`. Likewise, plain
  `WorldConfigurationEditor()` did not call `-initWithGlobalWorld`.
  The typed bridges in `Atlantis-Bridging-Header.h` preserve both calls.
  Hosted tests verify the application singleton identity and the real
  global editor's tabs.
- `EventEditor` borrows its typed delegate through a zeroing weak
  reference. Swift panes keep their delegates alive and world tabs
  act as their own delegates. Lemuria's chain views retain a forwarding
  target with a weak editor reference. When breaking a retain cycle,
  exercise teardown as well as live callbacks. The world tabs need
  their event collections available during the final commit. When teardown
  first became reachable, hosted tests exposed that the editor released a
  collection its setter had only borrowed. Retain the replacement before
  releasing the previous collection so reassignment is safe.
- AppKit can keep an editor or page alive until an autorelease pool drains.
  For destructive removal, explicitly finish editing and detach preference
  observers before deleting the underlying data. `WorldConfigurationEditor`
  commits its pages while their preferences still exist, then detaches them.
  Standalone formatting and spawn pages keep the inputs to their final
  commit alive through superclass teardown. The
  [hosted Address Book test](../Tests/AtlantisTests/AddressBookTests.swift)
  checks immediate tab and cache removal, archive deletion, and eventual
  release of the model, editors, views, and pages with weak references.
- A legacy sheet's raw `contextInfo` pointer does not retain its
  Objective-C target record. An attached sheet also does not prove the
  record still belongs to the active model. Use a weak reference after
  draining an autorelease pool to check lifetime, and exercise collection
  replacement during the confirmation to check target validity. The
  [Address Book probe](WarningResolutionHandoff.md#address-book-confirmation-review)
  observed the record deallocate while the sheet stayed attached.
  The probe canceled the sheet, so it established a lifetime issue
  without exercising the stale pointer on confirmation.
- An AppKit view hosted in SwiftUI can carry field-editing state, selection,
  scrollback, and responder relationships. Retain the native view instance
  across SwiftUI updates when those behaviors matter. The spawn tests
  exercise this across status changes and window moves.

## Preferences layout and window sizing

- For vertically scrollable forms, give the section stack its natural
  height. The General pane uses a vertically fixed-size stack inside its
  scroll view. Its hosted test measures section frames relative to the
  scroll viewport. Window-relative coordinates include offsets such as
  the title bar and can give misleading clipping assertions.
- Attaching the native toolbar can change the AppKit content size. Apply
  the default size after installing the toolbar. Preferences uses the
  World Defaults content size and a fresh frame autosave key because the
  former key could contain an automatically resized pane frame. Hosted
  tests cover first open, resizing, pane switching, and frame restoration.

## Legacy AppKit drawing

- Since the macOS 14 SDK, `NSView.clipsToBounds` defaults to `NO`. Legacy
  views that fill their whole dirty rect can then paint over neighboring
  views. Lemuria's split view panes did this, and the content pane covered
  the whole sidebar in gray. Lemuria's `RBSplitSubview` now clips to its
  bounds.
- To find what covers a view, render the parent and the child separately
  with `cacheDisplay(in:to:)` and compare pixels. A child that renders
  correctly alone but not in its parent is being overdrawn. Check layer
  frames that are larger than their views.
- `RDTextView` keeps all scrollback in one `NSTextStorage` and uses TextKit
  1. With contiguous layout, a resize rewraps all of it on the main thread.
  A hosted test with 100,000 lines measured about 6 seconds per resize, and
  about 12 ms with `allowsNonContiguousLayout`. The spawn output turns it
  on in `SpawnTerminal.swift`.
- With non-contiguous layout, heights above the visible text are estimates.
  Code that scrolls by a measured height, as trimming once did, lands in
  the wrong place. Anchor on a character instead and scroll to its line
  fragment. Clip views round scroll positions to pixels, so tests should
  check the line in the middle of the view, not at its top edge.

## Logging and file replacement

- Keep the formatted-log margin and string offsets in UTF-16 units.
  Break at Foundation composed-character boundaries. A hyphen takes
  space in the output without consuming a source character. If the
  prefix leaves no usable width, write the remaining text unwrapped.
  Check exact bytes for narrow margins, timestamps, and Unicode.
- Wait for a confirmed destination before modifying an existing log.
  Prepare and flush replacement output in a sibling file, publish it
  atomically, and keep the open descriptor. Validate the destination's
  identity and preserve any displaced file if a race prevents recovery.
  Append in place with append semantics and reject operations on active
  logs. Exercise the real filesystem with disposable fixtures, including
  a failed swap after successful preparation.

## Network streams and text processing

- Keep stream byte counts unsigned and read or write results signed
  until checking for errors. A writable stream can still fail on the
  write itself. Consume only bytes confirmed written, and route failures
  through the connection's existing error handling. Ignore callbacks
  from streams detached by a synchronous disconnect.
- Preserve the position in the receive pipeline when feeding data from
  a timer. MCCP2 catch-up output resumes after the decompressor and
  includes any plain bytes following the compressed stream. Bound zlib
  input and output counts before converting to `uInt`, and test the
  delivered bytes when draining with no further socket reads.
- A stream read can end in the middle of a protocol message. Separate
  framing from validation. Ordinary MUD prompts can be emitted without
  a newline, so MCP framing requires a rule for partial protocol
  prefixes. For complete malformed messages, validate tokens before
  touching packet state and keep credentials out of diagnostics.
- Keep UTF-16 offsets and counts at Foundation width. In MUSH export,
  `%c` truncates UTF-16 units. Use Unicode formatting for individual
  units and preserve surrogate pairs when copying supplementary
  characters. Test exact output for combining marks, CJK, emoji, and
  repeated characters as well as ASCII.
- Guard both ends of a Foundation string scan. Check for `NSNotFound`
  before advancing past a delimiter and check for offset zero before
  stepping backward. Exercise empty lines, unterminated remainders,
  and synthetic offsets above 32 bits.
- Keep a proxy setting at its defaults API width when boxing it for
  Foundation. The SOCKS stream dictionary takes an `NSNumber`.
  Cover transport validation separately from the stored-value conversion.

## Building, testing, and publishing

- An AppKit menu tag can represent an ID whose archived type is narrower
  than AppKit's native-width tag. The World Formatting editor builds tags
  from `NSStringEncoding` and saves them as unsigned 32-bit values.
  Reading a high-bit ID with `intValue` on 64-bit makes the lookup tag
  negative. AppKit clears the selection for an unmatched tag, and the
  editor's save expression then writes zero. Verify the complete round
  trip with real high-bit IDs such as UTF-16BE as well as synthetic tags,
  and distinguish an explicit zero from a missing item. The restoration
  and stream-decoding paths are tracked in the
  [codepage follow-up](FixedBugs.md#restore-saved-codepages-with-high-bit-ids).
- A thrown exception in a file-open delegate can abort the import while
  AppKit keeps the process running. Verify both the user-visible outcome
  and persistence, then open a valid file in the same disposable
  instance to confirm recovery.
- A length limit needs a documented unit. Template expansion counts
  grapheme clusters, while formatted-log wrapping budgets UTF-16 units
  and breaks on composed-character boundaries. Test exact output for
  combining marks, flags, and joined emoji as well as ASCII.

- Direct calls to an AppKit text command can still consult
  `NSApp.currentEvent`. In the Spawn input view, Shift on an unrelated
  current event and a missing delegate both send `insertNewline:` down
  the newline-only path. Control the event and delegate independently
  in hosted probes, and capture both when diagnosing an intermittent
  missing input callback.
- A narrowing warning inside an AppKit callback can expose a protocol
  signature mismatch. In `RDLogCloser`, an Intel probe calling the legacy
  row-count method through `NSTableViewDataSource` observed the expected
  wide count despite its `int` return declaration. Runtime type encodings
  exposed the mismatch, and a wide row separately showed truncation in the
  label and metadata lookup. Check the Objective-C signature alongside
  the returned values when testing these callbacks.
- The Close Logs sheet keeps the logs it displayed when it opened.
  Background actions can still close logs while a sheet is attached.
  Resolve selected rows against the displayed list and check that
  each log is still open before closing it.
- AppKit row selections and Foundation object lookups have different
  index contracts. Event Editor table callbacks take signed `NSInteger`
  rows and check the collection bounds before passing an unsigned index
  to `EventCollection`. A hosted test verifies that a row above the
  32-bit range cannot rename a valid event through truncation. In the
  Address Book connection column lookup, check Foundation's `NSNotFound`
  before converting the array index for AppKit.
- Carry palette tags and indexes through selection and export at native
  width. In the MUSH editor, truncating `NSNotFound` caused export to
  treat an unmatched palette color as a color change. Test the missing
  sentinel and compare exact export output across attributed runs.
- When a popup index maps to a persisted choice, validate the signed
  AppKit index against the supported choices before converting it to the
  archive's numeric type. In Set Variable, a wide synthetic index
  previously wrapped to a valid scope. Test invalid selections and
  round-trip existing archives through the same coding methods.
- When a popup writes preferences both from its action and from the
  editor's final save, share the selection check. Validate stored values
  at native width when restoring the selection. Preserve the established
  default and keep action-only side effects scoped to a valid choice.
  The Server Type popup applies the MUD scrollback default only when
  the user selects a valid MUD row and has no scrollback override.
- Compare AppKit modal responses at their full width before accepting
  settings or authorizing a destructive operation. Legacy and modern
  `NSAlert` initializers use different button return codes. Test the
  exact acceptance code, cancellation, and wide values that would alias
  an accepted code after truncation.
- A fresh Atlantis build can report the same diagnostic for arm64 and
  x86_64 and include warnings from the Lemuria project reference. The
  warning-resolution baseline contained 2,182 captured lines, of which
  1,421 had Atlantis paths and 698 had Lemuria paths. Keep the raw log with
  repeats, then group diagnostics by owner and source site for comparison.
  Count pathless build settings by target and record Xcode environment
  diagnostics separately.
- Warning count alone can hide a behavior bug. The initial audit found an
  ineffective length guard in `HIDIdleTime.m` and an `NSLog` call in
  `RDStringPattern.m` that treats a constructed message as its format.
  Review those as correctness changes with explicit expected results. For
  equivalence claims on API or numeric changes, run the same characterization
  assertions on both implementations and include malformed input and byte
  boundaries where relevant.
- A runtime nib lookup can resolve to a resource compiled from a same-named
  XIB. After removing the unreferenced legacy nib packages, a clean build
  contained all 47 replacement nibs compiled from the XIBs in the Resources
  build phase.
- A XIB with an old deployment version compiles to a nib package with a
  legacy `keyedobjects.nib` and versioned variants, and AppKit loads the
  newest variant the system supports. Raising the version to 13.0 makes
  ibtool write one flat nib. To show the change is safe, compare the new
  nib with the variant the app loaded before. When the bytes differ, host
  both nibs and compare the view tree, key view links and rendered pixels
  at two sizes, in the light and dark appearances. See the
  [sixth-increment batches](WarningResolutionArchive.md#sixth-increment-batches).
- Prove a build setting change with the build's own outputs. For
  `ALWAYS_SEARCH_USER_PATHS`, every object's dependency (`.d`) file listed
  the same headers before and after. To compare app bundles byte for byte,
  build both revisions from fresh Derived Data at the same checkout path,
  because build paths are embedded in the products.
- Scripts that call `xcodebuild` or `xcrun`, including the smoke runner,
  need `DEVELOPER_DIR` exported to full Xcode when the selected developer
  directory is the Command Line Tools. Otherwise they fail before
  building or testing anything.
- A test fixture that records events in a main-queue handler can trail
  the app's own counters. Wait for both values before asserting, as the
  loopback reconnect test does since
  `dbd7e4b`.
- Xcode group membership, target membership, and on-disk location are
  independent. `LogsCommand` and `RDMultibyteFilter` were already in their
  respective Xcode groups. Moving the files into those directories required
  updating their file-reference paths while keeping the existing Sources
  entries. The Debug build compiled both implementations from their new
  paths on arm64 and x86_64.
- The `GenerateVersionInfo` build phase rewrites
  `English.lproj/InfoPlist.strings` in the source tree on every build, with
  the version, copyright year, and build date. The file is not tracked and
  is ignored. A fresh checkout gets it on its first build only because the
  script phase declares the file as its output. Without that, the first
  build failed with "Build input file cannot be found", although the
  `Atlantis` target depends on `GenerateVersionInfo`. The phase is marked
  to run on every build, so the date stays current.
- A hosted build can succeed while XCTest execution is blocked from reaching
  macOS GUI or test-manager services. In the migration session,
  `build-for-testing` ran separately from `test-without-building`, which
  needed access to the host session. A universal build verifies that both
  architectures compile. The preferences migration tests ran on Intel.
- Hosted smoke tests run in the current user context. The smoke runner
  copies the Debug products and gives the copy a disposable bundle identifier
  and an Atlantis profile directory. The bundle identifier separates AppKit
  and Lemuria's standard defaults. The profile separates Atlantis preferences
  and archives. Verify the runtime profile and retain the XCTest result
  bundle. The smoke suite covers in-session layout and focus and excludes
  macOS integrations and saved window positions.
- A loopback test using a real Atlantis world waits for the listener to
  publish a nonzero port. For a prompt without a trailing newline, send
  Telnet Go Ahead after the final chunk so Atlantis releases the buffered
  prompt. Use the hosted spawn to verify visible text and color, then assert
  exact command bytes and CRLF at the server on both connections.
- A hosted test app launched without the smoke runner can launch against the user's live
  `~/Library/Application Support/Atlantis` data and the
  `net.riverdark.Atlantis` defaults domain. A debug instance running at the
  same time writes to the same files. Three blank, unnamed worlds once
  crashed every test launch in `-[WorldCollection worldMenu]`. If the host
  exits before any test starts, check that data and the newest
  `~/Library/Logs/DiagnosticReports/Atlantis-*.ips` report.
- Git SSH push access and GitHub PR creation permissions are independent.
  The GitHub integration returned HTTP 403 for PR creation on the fork
  even though the branch push succeeded. If that recurs, verify the
  integration's access to the intended fork. A comparison URL in the fork
  can preselect `main` and the feature branch for a signed-in maintainer.
