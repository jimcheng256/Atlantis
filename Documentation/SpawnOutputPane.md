# Spawn output pane design (draft)

Status: draft. Nothing in the app adopts this design yet.

Each spawn's output pane is a Lemuria `RDTextView` inside an `RDScrollView`.
`SpawnTerminal.swift` creates them. This document covers two stages:

1. **A transitional protocol** between `SpawnController` and the output
   view, first implemented by an adapter around `RDTextView`. It lets the
   view change without changing Objective-C callers.
2. **The target design.** A terminal-like grid of character cells draws
   the output. Atlantis owns an append-only journal of lines and a
   changeable display model of sections on top of it. See
   [Target design: cell grid](#target-design-cell-grid).

For the surrounding architecture, see [RDAtlantisSpawn.md](RDAtlantisSpawn.md).
For the wider Lemuria plan, see [LemuriaMigrationPlan.md](LemuriaMigrationPlan.md).

## Boundary

There are two layers, and the protocol covers only the inner one.

1. **Spawn facade (unchanged).** `RDAtlantisSpawn` keeps its Objective-C
   runtime name and selectors. World output, scripts, events, logging, and
   the toolbar call these selectors. No code outside `Worlds/Spawn/`
   reaches the output view directly.
2. **Output pane (this protocol).** `SpawnController`, `RDAtlantisSpawn`,
   and `RDAtlantisSpawnInterop.m` are the only code that touches
   `RDTextView`. The protocol replaces those uses.

The controller keeps the policy that does not depend on the view:
`RDScreenOmitLine` filtering, timestamp prefixes, the last-newline state
used by `ensureNewline`, the activity patterns in `wantsActiveFor:`, the
row and column calculation, and the resize tooltip.

### Facade selectors that reach the output

| Selector | Callers | Pane operation |
| --- | --- | --- |
| `appendString:`, `appendStringNoTimestamp:`, `ensureNewline` | `RDAtlantisWorldInstance.m`, `ScriptBridge.m`, `AtlantisState.m`, `ClearCommand.m`, `Action-ClearScreen.m` | `append(_:)` |
| `scrollbackData` | `RDLogOpener.m`, `Action-OpenLog.m` | `scrollback()` |
| `clearScrollback` | `Action-ClearSpawn.m` | `clear()` |
| `stringFromOutputSelection` | `ScriptBridge.m`, `AtlantisState.m` | `selectedText` |
| `searchForString:`, `clearSearchString:` | `ToolbarSearchController.m` | `findNext(_:)`, `resetSearch()` |
| `screenWidth`, `screenHeight` | `RDAtlantisWorldInstance.m`, `ClearCommand.m`, `Action-ClearScreen.m` | `metrics`, `viewportDidChange` |
| `setFont:`, `setParagraphStyle:`, `setLinkStyle:` | `RDAtlantisWorldInstance.m` | Style properties |
| `viewWasFocused`, `viewWasUnfocused`, `shouldShowTooltipFor:` | Lemuria and `RDTextView` | `paneWasFocused()`, `paneWasUnfocused()`, `canShowTooltip` |

## Draft protocol

This protocol describes what the controller needs from today's pane. In
the target design, the journal supplies scrollback, so `scrollback()`
leaves the protocol, and the grid renderer protocol replaces the rest
below the viewport.

```swift
import AppKit

/// Measurements the controller uses to calculate rows and columns.
struct SpawnOutputMetrics: Equatable {
    /// The size of the visible text area, in points.
    var visibleSize: NSSize
    /// Text container inset plus line fragment padding, on both sides.
    var horizontalPadding: CGFloat
    /// The layout manager's default line height for `font`.
    var lineHeight: CGFloat
}

@MainActor
protocol SpawnOutputPane: AnyObject {
    // MARK: Hosting

    /// The view placed in the first pane of the spawn's split view. It
    /// stays the same object for the life of the spawn.
    var containerView: NSView { get }

    /// The responder that receives focus, selection, and copy commands.
    var responder: NSResponder { get }

    // MARK: Content

    /// Adds attributed text to the end of the output. It may buffer text.
    func append(_ text: NSAttributedString)

    /// Writes any buffered text to storage now.
    /// Returns true if there was buffered text.
    @discardableResult func flush() -> Bool

    /// Removes all output, including buffered text.
    func clear()

    /// The maximum number of lines to keep. 0 means unlimited.
    var scrollbackLimit: Int { get set }

    /// The output as an array of paragraphs, each with its attributes and
    /// trailing newline.
    func scrollback() -> [NSAttributedString]

    /// The selected text, or nil if nothing is selected.
    var selectedText: String? { get }

    // MARK: Style

    var font: NSFont { get set }
    var textColor: NSColor { get set }
    var backgroundColor: NSColor { get set }
    var selectionAttributes: [NSAttributedString.Key: Any] { get set }
    var linkAttributes: [NSAttributedString.Key: Any]? { get set }
    var paragraphStyle: NSParagraphStyle? { get set }

    // MARK: Search

    /// Selects and reveals the next match of `query`, ignoring case.
    /// Each search starts after the previous match. A new query starts
    /// again from the top. Returns false if there is no match.
    func findNext(_ query: String) -> Bool

    /// Starts the next search from the beginning.
    func resetSearch()

    // MARK: Geometry

    /// Current measurements. Reading them flushes buffered text first.
    var metrics: SpawnOutputMetrics { get }

    /// Called after the visible area changes size because of a window
    /// resize, a divider drag, or SwiftUI layout.
    var viewportDidChange: (() -> Void)? { get set }

    // MARK: Focus, tooltip, and keyboard routing

    func paneWasFocused()
    func paneWasUnfocused()

    /// Asked before the timestamp tooltip appears.
    var canShowTooltip: (() -> Bool)? { get set }

    /// Where typing, pasting, and Return go, since the output is read-only.
    var keyRedirectTarget: NSResponder? { get set }

    /// Runs a scroll command forwarded from the input view:
    /// `scrollPageUp:`, `scrollPageDown:`, `scrollToBeginningOfDocument:`,
    /// or `scrollToEndOfDocument:`.
    func performScrollCommand(_ selector: Selector)

    /// Removes observers, delegates, routes, and pending work.
    func tearDown()
}
```

### Mapping to the current code

The first adopter is a thin adapter around the existing views. It describes
the current behavior rather than changing it.

| Protocol member | Current implementation |
| --- | --- |
| `containerView` | The `RDScrollView` from `SpawnTerminal` |
| `responder` | The `RDTextView` |
| `append(_:)` | `appendString:` |
| `flush()` | `commit` |
| `clear()` | `clearTextView`, which Swift imports as `clear()` |
| `scrollbackLimit` | `setMaxLines:`. It has no getter, so the adapter stores the value. |
| `scrollback()` | `textStorage.paragraphs` through `RDSpawnScrollback` |
| `selectedText` | `SpawnController.selectedText(in:)` |
| `backgroundColor` | Toggles `isEditable` around `setBackgroundColor:`, as `refreshWorldPreferences()` does |
| `selectionAttributes`, `linkAttributes`, `paragraphStyle` | `selectedTextAttributes`, `linkTextAttributes`, `defaultParagraphStyle` |
| `findNext(_:)`, `resetSearch()` | `searchForString:` and `clearSearchString:`. The adapter turns the string into a sender. See open questions. |
| `metrics` | `visibleRect`, `textContainerInset`, `lineFragmentPadding`, `defaultLineHeight(for:)` |
| `viewportDidChange` | The controller's split resize and scroll view frame notifications |
| `paneWasFocused()`, `paneWasUnfocused()` | `testForCustomTooltip`, `hideCustomTooltip` |
| `canShowTooltip` | `setTooltipDelegate:` and `shouldShowTooltipFor:` on the spawn |
| `keyRedirectTarget` | The `_rdRedirectFocusOnKeyTo` ivar, set by KVC in `RDSpawnSetEditorRouting` |
| `performScrollCommand(_:)` | `doCommandBySelector:`. The input reaches it through `passInputsTo`, set by KVC. |
| `tearDown()` | The output half of `SpawnController.tearDown()` |

Kerning and ligatures stay off on the output. That is set once in the
adapter and is not a protocol member.

## Behavior an implementation must keep

Pin these down with characterization tests before replacing anything. In
the target design, the frame builder replaces the buffering, and following
the end replaces autoscroll. The rest still applies.

- **Buffering.** `appendString:` collects text and writes it 5 ms after the
  last append, or right away once a burst has lasted more than one second.
  Layout and geometry queries, frame and bounds changes, mouse events, focus
  changes, copy, search, and `doCommandBySelector:` flush first, so they
  never see stale text. `RDLayoutManager` is never instantiated, so it is
  not part of this.
- **Autoscroll.** After a flush the view scrolls to the end only if
  `RDScrollView.autoScroll` is true. Page and scroll-to-end commands
  recalculate it. If you have scrolled back, new output does not move the
  view.
- **Scrollback trimming.** When the line count reaches the limit, the view
  removes the overflow plus a quarter of the limit from the top. It keeps
  the selection where it can and, when not following the end, keeps the
  scroll position by subtracting the height it removed.
- **Scrollback format.** Logging sorts paragraphs from several spawns by
  the `RDTimeStamp` attribute at index 0. It strips the timestamp prefix
  when the first run has `RDOmitSpan` or `RDLineClass == "console"`.
  Attributes must survive storage. `NSTextStorage.paragraphs` returns live
  proxies, so callers must use them before the next change.
- **Copy.** `copy:` writes plain text and an `RDTextType` archive of the
  attributed selection. With no selection it beeps.
- **Read-only redirection.** Typing, pasting, and Return in the output
  insert into the input and focus it. Paste stays enabled in the menu.
- **Search.** It ignores case, continues from the last match, selects and
  reveals the match, refocuses the toolbar search field, and beeps if there
  is no match. An empty query does nothing.
- **Tooltip.** Over the left 25 points, the pane shows `RDTimeStamp` and
  `RDTooltips` from the character under the mouse. It shows only while the
  app is active, no text is buffered, and the spawn has focus.
- **Cursors.** Links show a pointing hand. The I-beam is recolored to
  contrast with the background.
- **Identity.** `containerView` and `responder` stay the same objects
  through status bar changes and window moves, so the draft, selection, and
  scrollback survive. `RDAtlantisSpawnTests` checks this.

## Target design: cell grid

This section describes the replacement that the protocol above prepares
for. It is a direction for exploration, not a commitment to a schedule.

### Decisions

- **A cell-based renderer.** The output is drawn as a terminal-like grid of
  character cells. SwiftTerm with its Metal renderer is the leading
  candidate, and libghostty-spm is the fallback. Lists of row views
  (`NSTableView` or SwiftUI `List` with hosted views) were considered and
  not chosen.
- **Atlantis owns the data, layout, and interaction.** Atlantis wraps text,
  scrolls, selects, and searches. The renderer runs in alternate-screen
  mode and only draws the rows Atlantis sends. The renderer's own
  scrollback, selection, and search are not used.
- **The record is a log, but the display is not.** The saved record stays
  line-based and append-only, as logs expect. The display is a view on top
  of that record: sections can be grouped, collapsed, updated in place,
  hidden, or decorated without changing what was received.

### Requirements carried over

Nothing outside `Worlds/Spawn/` depends on the output being a text view.
No caller checks for `NSTextView` or `RDTextView`, and Lemuria only needs a
stable `NSView` from the descriptor's `view()`. A grid replacement must
still:

- keep `RDAtlantisSpawn`'s runtime name, initializer, selectors, and
  `RDNestedViewDescriptor` conformance;
- keep the attributes logging and tooltips use (`RDTimeStamp`,
  `RDLineClass`, `RDOmitSpan`, `RDTooltips`) in the journal, even though the
  renderer never sees them;
- return `scrollbackData` as attributed paragraphs in display order, with
  `RDTimeStamp` at index 0;
- send typing, `paste:`, and `insertNewline:` in the output to the input,
  and handle `copy:` and the page and scroll commands;
- open links with `NSWorkspace` on a click, as `NSTextView` does today;
- keep the behaviors listed in
  [Behavior an implementation must keep](#behavior-an-implementation-must-keep)
  that the target design does not replace.

### Layers

```
World output → filters, triggers, scripts
  → Journal: append-only lines (logs, scrollbackData, speech)
  → Display model: mutable sections over journal lines
  → Layout: grapheme clusters → cells → wrapped rows, row index
  → Viewport: scroll anchor, follow tail, collapse, selection, search
  → Frame builder: visible rows as cells, row differences
  → Grid renderer: SwiftTerm, Ghostty, or another
```

Everything above the grid renderer is plain Swift with value types. It can
be tested without a window or a GPU, for example by replaying a recorded
MUD session.

### Journal

The journal is the record of what the spawn displayed.

- Each entry is one line after filtering. It has a sequence number, a
  timestamp, styled text, a line class (`RDLineClass`), and optional
  tooltips and links.
- A completed line never changes. Only the newest line can grow until its
  newline arrives.
- It supplies `scrollbackData`, log backfill (including the merge across
  spawns by timestamp), and speech for incoming text.
- It is trimmed by line count, matching `setMaxLines:`. It could later move
  older lines to disk.

An alternative moves the journal from the spawn to the world session.
As of 2026-12-06 it is the preferred direction.
[ProposedJournalModel.md](ProposedJournalModel.md#reading-the-journal)
describes how a spawn reads it through a projection. The session would record each line once, with the spawns
it was routed to, and each spawn's display model would become a filtered
view of that journal. The display model, layout, viewport, frame builder
and grid renderer below stay per spawn. The alternative changes who owns
the record, how `setMaxLines:` trims it, how logs and the scrollback merge
read it, and when line events fire. See
[Candidate extension: a session journal with spawn views](SessionOwnershipModel.md#candidate-extension-a-session-journal-with-spawn-views).
[ProposedJournalModel.md](ProposedJournalModel.md) sketches an entry type
for that alternative that keeps the text and style storage described
below, and its [Prior art](ProposedJournalModel.md#prior-art) section
collects other projects with one record and several filtered views.

How lines arrive today matters for the newest line. From source tracing of
`handleData:afterFilter:`, complete lines are delivered at each newline.
On worlds whose codebase is MUD, the text after the last newline is also
delivered at once, without a newline, so partial lines appear as they
arrive. TinyMU and IRE worlds hold that text until a newline. The telnet
filter turns `IAC GA` and `IAC EOR` into a prompt mark and a newline, so
those prompts arrive as complete lines. `RDAnsiFilter` holds back
unterminated escape sequences, so a delivered fragment contains only
complete ones. [SessionOwnershipModel.md](SessionOwnershipModel.md)
records the details under
[Current line intake](SessionOwnershipModel.md#current-line-intake) and
[The live entry](SessionOwnershipModel.md#the-live-entry).

Lines are not stored as `NSAttributedString`. The journal converts each
attributed string once, when the line arrives:

- **Text** as a Swift `String`, with stored cluster boundaries and the
  column offset of each cluster.
- **Style runs** as a list of `(range, styleID)`. A shared table interns
  each distinct style: foreground, background, bold, italic, underline,
  strikethrough, and link.
- **Metadata** for each line: timestamp, line class, tooltips, and links.

This takes less memory than attributed strings, makes width and wrapping
calculations cheap, and lets layout run off the main thread. Callers that
need attributed strings, such as `scrollbackData` and the log writers,
get them rebuilt on demand.

### Display model

The display model is an ordered list of sections. Each section covers a
range of journal lines or holds generated content.

| Field | Purpose |
| --- | --- |
| `id` | Stable identity for anchors, bookmarks, and scripts |
| `kind` | Text, room, combat, channel, command and response, system, or generated |
| `lines` | A journal line range, or generated content |
| `revision` | Increases with each change, and invalidates cached layout |
| `isLive` | The section still receives new lines |
| `isCollapsed`, `summary` | When collapsed, the section shows only its summary row |
| `decorations` | Highlights, badges, and other changes that affect only the display |

By default, incoming lines go into the current live text section. A new
section starts when:

- a trigger or script marks a boundary,
- the player submits input, or
- the live section reaches a size limit, roughly 32 to 128 lines, to be
  set by benchmarking.

The display model supports these changes. Each one raises the section's
revision and invalidates only that section's layout.

- Append a line to the live section, or close the section to new lines.
- Start a section with a kind and a summary.
- Collapse or expand a section.
- Replace the content of a generated section, for example a status or
  progress block that updates in place.
- Add or remove decorations, such as retrospective highlighting. The
  journal does not change.
- Hide lines from the display, a gag. The journal keeps them.
- Merge neighboring sections, for example to group combat messages after
  the fact.

Triggers and scripts reach these operations through new event actions and
script bridge calls.

Grouping that is not contiguous, such as an alias's sends mixed with
unrelated server lines, is described under
[Grouping in views](ProposedJournalModel.md#grouping-in-views). It appears
in the display model as decorations and summary rows, not as sections.

### Unicode cell width

Layout and the renderer must agree on how many columns every character
takes. Otherwise wrapped rows overflow or leave gaps.

- **Unit.** The unit is the extended grapheme cluster (a Swift
  `Character`). A cluster is never split across cells or rows.
- **Width rules.**
  - East Asian wide and fullwidth characters take 2 columns.
  - Characters with emoji presentation take 2 columns.
  - VS16 makes a character 2 columns wide, and VS15 makes it 1.
  - A ZWJ sequence is one cluster and takes 2 columns.
  - A pair of regional indicators (a flag) takes 2 columns.
  - Combining marks join their base cluster and add no width.
  - Ambiguous-width characters take 1 column by default. A world setting
    can make them 2 for CJK players, and the renderer must use the same
    setting.
- **Control characters.** Control characters and escape sequences are
  removed from world text when the line enters the journal, so text cannot
  send commands to the renderer. Tabs expand to tab stops measured from the
  start of the line.
- **Agreement with the renderer.** Atlantis should use the renderer's own
  width rules.
  - SwiftTerm has `UnicodeUtil.columnWidth(of:regionalIndicatorWidth:)`,
    generated from Unicode 18 data, but it is internal to the package.
    The options are to ask upstream to make it public, to measure each
    cluster once with a headless `Terminal` and cache the result, or to
    generate Atlantis's own tables from the same Unicode version.
  - Whichever is chosen, a test should compare Atlantis's widths against
    the renderer's for a corpus of emoji, CJK, combining, and flag
    sequences.
  - The renderer's grapheme clustering mode (`?2027`) must match.
- **Containing mismatches.** The frame builder turns off auto-wrap and
  positions every row explicitly. If a width still disagrees, it clips one
  row and does not shift the rows below it.
- **Speed.** ASCII takes a fast path. Widths are computed once per line and
  stored as column offsets, which wrapping and mouse hit testing reuse.

### Wrapping and row index

- **Wrapping.** Each line wraps at the current column count, minus the
  margins. Breaks fall on cluster boundaries, preferably after a space,
  and otherwise wherever the row is full. A section kind or the world's
  paragraph style can set a hanging indent, replacing today's
  `formattingParagraphStyle` wrap indent.
- **Margins.** The timestamp column and the disclosure marker for
  collapsible sections are separate columns that Atlantis draws. They are
  not inserted into the text. `screenWidth` subtracts them, as it subtracts
  11 columns for timestamps today.
- **Cache.** Each line's wrap points are cached by line, section revision,
  column count, and wrap settings. The cache can be limited to sections
  near the visible rows, as Codex does.
- **Scrolling without a row index.** At first, scrolling moves row by row
  from the anchor and wraps only the sections it passes. This never
  measures the whole scrollback, even after a resize, but it gives no
  exact scroller position. See
  [Prior art: Codex owned transcript](#prior-art-codex-owned-transcript).
- **Optional row index.** If an exact scroller turns out to matter, a
  Fenwick tree can hold the row count of each section, so finding the
  section at a given row, or the first row of a section, stays fast with
  long scrollback. A collapsed section counts only its summary rows.
  After a resize, Atlantis would rewrap the rows near the anchor first and
  the rest in small batches, estimating one row per line until each
  section is wrapped.

### Viewport

- **Position.** The viewport is either following the end of the output,
  or reading at an anchor. Following replaces `RDScrollView` autoscroll.
  It stops when the player scrolls back and resumes after scrolling to the
  end.
- **Anchor.** An anchor is a section, a line, a cluster offset within that
  line, and a marker for generated rows. Generated rows, such as
  separators, summaries, and disclosure controls, have no text of their
  own, so the marker says whether the anchor sits before or after the
  source text. Collapsing, expanding, hiding, rewrapping, or updating
  content above the visible rows does not move what the player is
  reading.
- **Generated rows.** Separators, summaries, disclosure controls, and the
  timestamp column are drawn by layout. They are never part of selectable
  or searchable text.
- **Scroller.** The renderer has no scrollback. Without a row index,
  Atlantis can show an approximate scroller from line counts, or none at
  first. With the optional row index, it can show an exact one.
- **Selection.** Selection positions are a section, a line, and a cluster.
  They survive redraws and rewrapping. Dragging past the edge scrolls the
  view. Copying builds plain text and the `RDTextType` attributed string
  from the journal.
- **Search.** Search runs over the text of the journal lines in the
  display model. It keeps today's toolbar behavior: ignore case, continue
  from the last match, and beep if there is no match. A match inside a
  collapsed section expands or reveals that section.
- **Redraw cadence.** Every journal change updates the display model at
  once, but the viewport redraws at most about once per frame. A burst
  of lines does not cause a layout pass for each line.
- **Mouse.** Mouse reports from the renderer become actions. A click in the
  disclosure column toggles a section, a click on a link opens it, a drag
  selects, and the scroll wheel scrolls.

### Frame builder

- It draws the visible rows into a buffer of cells each frame, in immediate
  mode. Each cell holds a cluster, its width, a style ID, and a link ID.
  The selection, search matches, and decorations are applied on top.
- It compares the buffer with the previous frame's buffer and sends only
  the cells that changed, with care around wide characters and
  clear-to-end-of-line. This is simpler than tracking changed rows by
  hand. While following the end, an append can also scroll the region up
  and draw only the new rows.
- It builds at most one frame per display refresh, replacing the 5 ms
  buffer in `RDTextView`.

### Grid renderer protocol

The renderer interface is small:

```swift
struct GridSize: Equatable { var columns: Int; var rows: Int }

enum GridInputEvent {
    case mouse(kind: MouseKind, column: Int, row: Int,
               modifiers: NSEvent.ModifierFlags, clickCount: Int)
    case scroll(deltaRows: Double)
    case key(NSEvent)               // Typing in the output goes to the input.
}

@MainActor
protocol GridRenderer: AnyObject {
    var view: NSView { get }
    var size: GridSize { get }
    var sizeDidChange: ((GridSize) -> Void)? { get set }
    var input: ((GridInputEvent) -> Void)? { get set }

    /// Font, default colors, palette, and ambiguous-width setting.
    func configure(_ style: GridStyle)

    /// Changed rows, an optional scroll of a row range, and the cursor
    /// (hidden for the output pane).
    func apply(_ update: FrameUpdate)
}
```

A renderer that takes escape sequences, such as SwiftTerm or Ghostty,
turns each `FrameUpdate` into bytes:

- Enter the alternate screen (`?1049h`), hide the cursor (`?25l`), and turn
  off auto-wrap (`?7l`).
- Wrap each frame in synchronized output (`?2026h` … `?2026l`).
- Draw rows with cursor positioning, SGR colors and styles (24-bit color),
  OSC 8 links, and erase-to-end-of-line.
- Turn on mouse reporting (`?1000h`, `?1002h`, `?1006h`) and parse the
  reports the renderer sends back.

### Candidate renderers

| | SwiftTerm | libghostty-spm |
| --- | --- | --- |
| Delivery | Swift package built from source, MIT | Prebuilt XCFramework, rebuilt weekly |
| Toolchain | Xcode 26 (Swift tools 6.2) | Xcode 26 (Swift 6.2) |
| Feeding frames | `feed(byteArray:)`, safe from any thread | `InMemoryTerminalSession.receive(_:)` |
| Replies and mouse reports | `TerminalViewDelegate.send(source:data:)` | The session's `write` closure. Mouse reports here are not yet confirmed. |
| Styling | Per view, with AppKit types | Per `TerminalController`, as config text |
| Width rules | Unicode 18 tables, internal to the package | Inside the binary |
| Synchronized output | Appears supported, not yet confirmed | Appears supported, not yet confirmed |
| Typing in the output | `keyDown` is not `open`, so it needs a key event monitor | `keyDown` is `open` |
| Accessibility | None. Atlantis provides it. | None. Atlantis provides it. |

Both are pinned to exact commits if adopted. SwiftTerm's API is moving
toward 2.0, and tecolot pins it by revision.

## Prior art: Codex owned transcript

OpenAI's Codex CLI is open source under the Apache-2.0 license. Its
terminal interface is the `codex-rs/tui` crate, built with ratatui and
crossterm. These notes come from commit `c4c02a3` (December 2026).

### Two transcript modes

Codex has two modes for its transcript (`transcript_mode.rs`):

- **Terminal.** Codex keeps a small live area at the bottom of the screen
  and writes finished history into the terminal's own scrollback with
  escape sequences (`insert_history.rs`). After a resize, it clears what
  it wrote and writes all of it again at the new width
  (`transcript_reflow.rs`). Its comment states the problem: once Codex
  writes wrapped lines into the terminal, "the terminal owns those rows."
- **Owned.** This mode needs the alternate screen. A `TranscriptView`
  owns the reading position, selection, search, disclosure, bookmarks, and
  a control to return to the latest output. Code comments describe it as
  part of a newer refresh of the interface.

The owned mode is close to the target design here. The terminal mode
shows the cost of the alternative: writing into scrollback the program
does not control.

### Backing model

The app keeps an ordered list of history cells. Each cell is a typed
object that implements the `HistoryCell` trait: a user prompt, an agent
message, a command run, a patch, a tool call, or an activity group. Each
cell renders itself at a given width, with several presentations:

- rich display lines;
- plain lines for copying;
- detailed lines for the full transcript;
- compact and expanded lines for disclosure.

Cells also report stable activity IDs, which key the disclosure state,
and whether their height can be cached. Only the live cell at the end
changes while output streams, except that activity groups can absorb
later reasoning. Older history is loaded page by page from Codex's
backend. The interface keeps no separate append-only log; the backend
keeps the session record.

### Owned transcript view

- **Position.** The view is at `Latest`, following new output, or at
  `Reading(Anchor)`. An anchor is an entry, a logical line index, an
  offset, and a bias for generated rows such as separators and disclosure
  controls. Anchors survive older history being loaded above them, and
  rewrapping.
- **Scrolling.** The view moves row by row from the anchor (`move_rows`).
  It lays out only entries near the viewport, within a cache limited to
  512 entries and 8 MB. It keeps no index of total rows and draws no
  scrollbar.
- **Layout.** Each layout maps wrapped rows back to source offsets.
  Painting and selection share that map. Generated rows are never part of
  the selectable text.
- **Disclosure, search, and selection.** Collapsing is a choice of
  presentation, keyed by activity IDs. Search covers the full content
  independent of what is collapsed. It scans a bounded chunk each frame,
  and accepting a match keeps it visible. Selection takes a snapshot of
  entry order and revisions while new history keeps arriving.

### Drawing

Each frame, widgets draw into a ratatui buffer of cells. A forked
ratatui `Terminal` (`custom_terminal.rs`) compares the buffer with the
previous frame and emits only the cells that changed. It handles
clear-to-end-of-line next to wide characters carefully, and wraps each
frame in a synchronized update. Widths follow ratatui and `unicode-width`.
Wrapping keeps URLs intact. Control characters in content are filtered
before trusted OSC 8 hyperlinks are added.

Codex offers no accessibility layer to learn from. `screen_reader.rs` only
detects a screen reader so it can turn animations off by default.

### Comparison

| | Codex owned transcript | Atlantis target design |
| --- | --- | --- |
| Backing | Typed cells that render themselves | Data sections over journal lines, with a kind |
| Log of record | Backend session record, loaded page by page | Append-only journal in the app |
| Mutability | Live tail cell; activity groups absorb later content | Live section, generated content, decorations, hiding, merging |
| Disclosure | Compact or expanded presentation, keyed by activity IDs | Collapsed state and summary per section |
| Anchor | Entry, line, offset, and a bias for generated rows | Section, line, cluster offset, and a marker for generated rows |
| Scrolling | Relative to the anchor; no row index or scrollbar | Relative to the anchor at first; optional row index |
| Layout cache | Near the viewport, bounded by entries and bytes | By line and revision, which can be bounded the same way |
| Selection and search | Over source content; selection snapshots revisions | Over the journal and display model |
| Drawing | Immediate-mode cell buffer, compared with the last frame | The same approach |
| Renderer | The user's terminal, through crossterm | SwiftTerm in the app, through escape sequences |

### What Atlantis takes from it

1. **The direction holds.** Codex moved from writing into the terminal's
   scrollback toward an owned transcript on the alternate screen.
2. **Anchors with a marker for generated rows, and a separate following
   state.** The Viewport section above adopts both.
3. **Relative scrolling first.** Scrolling from the anchor, with a layout
   cache near the viewport, avoids measuring the whole scrollback,
   including after a resize. The Fenwick tree becomes optional, needed
   only for an exact scroller.
4. **An immediate-mode cell buffer and a diff as the frame builder.**
   Codex's `diff_buffers` and its tests are a useful reference for
   wide-character cases. Porting its code would require Apache-2.0
   attribution.
5. **Section kinds play the role of typed cells.** Codex's compact and
   expanded presentations correspond to a section's summary and full
   content. Atlantis sections stay data, because triggers and scripts
   create them, but each kind can have its own renderer, for rooms,
   combat, channels, or commands.

Several parts do not carry over: Markdown, streaming model output, images,
and paging history from a server. Codex keeps no journal, which a MUD
client needs for logs.

## Accessibility

Accessibility for the output lives mostly above the renderer, in the
controller. A renderer only has to meet a small minimum, which Atlantis
can supply from its own record of the output. This keeps accessibility
from deciding which rendering library Atlantis can use.

### How MUD clients serve screen reader users

Blind players rarely depend on the screen reader reading the output view.
Clients and soundpacks share a common pattern:

- **Speech that the client controls.** The client speaks each incoming line
  through a screen reader API or the system speech engine. It queues
  lines, stops speaking when the player presses Return, and lets
  triggers interrupt for urgent events. Mudlet sends text to VoiceOver by
  default, but its manual says VoiceOver "will skip to the latest line"
  under heavy output, and it recommends the mudlet-reader package, which
  speaks through the system speech engine instead.
- **Review without moving focus.** Hotkeys read the previous, current, or
  next line, or the last 1 to 10 lines. Separate history buffers, filled by
  triggers, keep channels and other categories apart.
- **Gags.** Filters hide or shorten noisy text before it is spoken.
- **Soundpacks.** Triggers or server protocols such as MSP and GMCP play
  sounds for events. Soundpacks are player or game scripts, not client
  features.
- **A history the player can browse.** An output window that is navigable
  by keyboard and readable by the screen reader is the fallback for
  reading back.

On the Mac, players often use TinTin++ in Terminal with VoiceOver, plus
soundpacks such as Macriani. That works because Terminal's text view is
accessible.

Sources: [Mudlet: Screen Readers](https://wiki.mudlet.org/w/Screen_Readers),
[mudlet-reader](https://github.com/tspivey/mudlet-reader),
[Miriani-Next](https://github.com/distantorigin/miriani-next),
[Macriani](https://github.com/ThalynLabs/Macriani), and
[Alter Aeon blind player support](http://www.alteraeon.com/alter-2.1/blind.html).

### Output record

Speech, review, buffers, and gags read from Atlantis's own data, not from
the renderer: the journal for incoming lines, and the display model for
sections, collapsed summaries, and hidden lines. None of them depend on how
a renderer stores or wraps text. See [Journal](#journal) and
[Display model](#display-model).

### Speech and review

These features belong in the controller. Existing parts of Atlantis
already cover some of them.

| Feature | Design | Existing parts |
| --- | --- | --- |
| Spoken output | Speak each line after the controller filters out `RDScreenOmitLine`, without the timestamp prefix. Queue lines rather than replacing them. | `SpawnController.appendString(_:)` |
| Interruption | Stop speaking when the player submits input. Let triggers mark a line as urgent so it interrupts the queue. | `SpawnController.submit(_:)`, the event system |
| Scope | Turn speech on or off per spawn. Optionally speak only the focused spawn. | Spawn preferences |
| Gags | Let filters and triggers mark a line as not spoken, while it still displays. | Filters, events, `RDOmitSpan` |
| Speech engine | Use the system speech engine (`AVSpeechSynthesizer`) by default, because VoiceOver drops queued announcements. Offer VoiceOver announcements as an option. `Action-TextSpeak` should use the same engine. It uses `NSSpeechSynthesizer`, which is deprecated in macOS 14. | `Action-TextSpeak` |
| Review commands | Read the previous, current, or next line, read the last 1 to 10 lines, and jump to the latest line, without moving focus from the input. Expose them as menu commands and event actions, so players can bind keys and scripts can call them. | Menus, the event system, the script bridge |
| Channel buffers | Named buffers that triggers fill, with the same review commands. | The event system |
| Sounds | Keep sound playback driven by triggers and scripts. Soundpacks stay outside the client. | `Action-SoundPlay`, the script bridge |

### Minimum for any renderer

Today the output is an `NSTextView`, so VoiceOver can read it. A
replacement must not fall below that. The minimum is:

- The output appears to VoiceOver as a read-only text area, with its
  content, line navigation, and the selected text.
- Reading back through history works from the keyboard.
- Text changes notify VoiceOver sparingly, so they do not compete with
  spoken output.

Atlantis can supply this itself, through an accessibility element backed
by the output record, without relying on the rendering library. The
renderer only has to report where each record line is drawn, so VoiceOver
can highlight the line being read. When Atlantis does its own wrapping and
scrolling, as in the alternate-screen design, it already knows where every
line is drawn.

## Migration order

1. Add `SpawnOutputPane` and an adapter for `RDTextView`. Point
   `SpawnController` and `RDAtlantisSpawn` at the protocol. Behavior stays
   the same. Write the characterization tests against the adapter.
2. Replace the KVC keyboard routing with `keyRedirectTarget` and
   `performScrollCommand(_:)`. Update the `passInputsTo` assertion in
   `RDAtlantisSpawnTests`. The input's `passInputsTo` outlet is declared as
   `NSTextView *`, so a grid renderer cannot use it.
3. Add the journal to the controller. `scrollbackData` and log backfill
   read from it, while `RDTextView` still draws the output. If the journal
   moves to the session, this step instead adds per-spawn views over the
   session journal, after the session records routing.
4. Build the display model, layout, viewport, and frame builder as code
   with no window. Test them by replaying recorded sessions.
5. Prototype the grid renderer outside the app, with SwiftTerm first, in
   `Prototypes/`. [OutputGridTestBed.md](OutputGridTestBed.md) proposes a
   read-only debug window that mirrors a spawn's output as a first step.
6. Build speech and review on the journal and display model. This can
   start any time after step 3.
7. Switch `SpawnTerminal` to the grid output once the characterization
   tests and the accessibility minimum pass. Selection across sections,
   copying, Find and link handling are the largest regressions from
   `NSTextView`, so they must work before the switch.

## Open questions

- **Search API.** `searchForString:` takes the toolbar field as its sender.
  It reads `stringValue` and makes the field first responder after a match.
  Should the controller own focus and the beep, so the pane gets only
  `findNext(_:)`, or should the pane adopt `NSTextFinder` and its find bar,
  which changes the toolbar workflow?
- **Scrollback snapshot.** Should `scrollback()` return copies instead of
  live proxies? Copies cost more for large buffers but are safer for log
  writers.
- **`appendStringNoTimestamp:`.** It has no callers in Atlantis, and it does
  not update the last-newline state. Scripts might still reach it. Check
  before removing it.
- **Generated content in the journal.** Should generated sections, such as a
  combat summary built by a script, be written to the journal and to logs,
  or only to the display?
- **Width rules.** Should Atlantis get cell widths from a public SwiftTerm
  API (to be proposed upstream), from cached measurements with a headless
  `Terminal`, or from its own tables generated from the same Unicode
  version?
- **Copying collapsed sections.** When a selection spans a collapsed
  section, should copying include the summary or the full content?
- **Wrapping defaults.** Break at spaces by default, or only where the row
  is full? The second matches today's terminal behavior.
- **Finalizing the newest line.** Which events finalize it: a newline, a
  GA or EOR prompt mark, the next data after a prompt, the player sending
  input, disconnection, or a timeout? Logs, speech history and line events
  should see only finalized lines, as Codex writes only finished cells to
  the terminal's scrollback.
- **Partial lines and routing.** On MUD worlds each fragment of a split
  line is routed and matched separately today. Should the journal route a
  partial line by its first fragment, show it provisionally and route it
  when finalized, or keep it out of routed spawns until then? Should
  TinyMU and IRE worlds show partial lines too?
- **Journal owner.** Should the journal belong to each spawn, as described
  here, or to the world session, with spawns as filtered views? The
  session journal is preferred as of 2026-12-06; this question stays
  open until its decisions are made. A session
  journal stores a line routed to several spawns once, gives logs and
  exports one ordered record, and keeps the record independent of window
  and spawn lifetime. It also requires routing to be recorded when lines
  arrive and a retention rule that keeps busy spawns from evicting quiet
  ones.
- **Section limits.** What section size, journal limit, and disk storage
  keep memory bounded? Measure with recorded sessions.
  [OutputPaneTailWindow.md](OutputPaneTailWindow.md) describes an option to
  bound the current pane's memory with a journal before the grid exists.
- **Speech defaults.** Should spoken output be on by default when VoiceOver
  is running? Should the system speech engine or VoiceOver announcements be
  the default? `AVSpeechSynthesizer` may be able to follow the user's
  assistive-technology voice settings on macOS. Confirm that before
  relying on it.
- **Player requirements.** Ask blind players who use Atlantis, Mudlet, or
  TinTin++ on the Mac which review commands, buffers, and interrupt rules
  they depend on before fixing the design.
