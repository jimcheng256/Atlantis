# Output grid debug window (proposal)

Status: proposal for evaluation. Nothing is built, and the window is not
meant for release.

This document proposes a small first step toward the cell-grid output in
[SpawnOutputPane.md](SpawnOutputPane.md). It is a debug window that shows a
second, read-only view of a spawn's output. A SwiftTerm view draws it in
alternate-screen mode, as a canvas of character cells. Behind the window is
a model of semantic sections instead of a list of attributed strings.

The real output pane does not change. The window lets Atlantis work out the
section model, Unicode cell widths, and wrapping, and see the results next
to today's output, before committing to a renderer for the real pane.

## Scope

The first version includes:

- mirroring one spawn's output as it arrives,
- a journal of lines and a display model of sections built from that
  output,
- cell widths, wrapping, and a viewport that follows the end of the
  output,
- drawing frames into a SwiftTerm view on the alternate screen,
- debug menu commands to change the section view, such as collapsing
  sections, because the window takes no input.

The first version leaves out:

- an input pane, and any typing in the window,
- mouse handling: selection, clicking links, toggling sections, and the
  scroll wheel,
- search, copying, and the player scrolling back through history,
- speech and accessibility,
- any change to the real output pane, logging, or `scrollbackData`.

## How it fits

```
World output → filters, triggers, scripts
  → SpawnController.appendString(_:) ─→ RDTextView (unchanged)
                                     └→ output observer
  → Journal → Display model → Layout → Viewport → Frame builder
  → escape sequences → SwiftTerm view in the debug window
```

The observer is the only change to existing code. It also prepares for
step 3 of the output pane migration, where the journal becomes the source
of `scrollbackData`.

## Tasks

### Setup

- Add SwiftTerm as a Swift package dependency, pinned to an exact commit.
  It needs Xcode 26, which Atlantis already requires.
- Decide where the new code lives: a Swift package in `Prototypes/` that the
  app references, or a group in the app target. Keep the grid layers free
  of AppKit windows and SwiftTerm, so they can be tested on their own.
- Put the window behind a debug build setting or a hidden default.

### Output observer

- Add an observer to `SpawnController` that receives the same text
  `RDTextView` receives, after `RDScreenOmitLine` filtering.
- Pass the timestamp as data, not as the `[HH:mm:ss]` text prefix, so the
  window can draw timestamps in their own column.
- Report clearing (`clearScrollback`), newline handling (`ensureNewline`),
  and changes to fonts, colors, and scrollback limits.
- Keep the observer's cost low when no debug window is open.

### Journal

- Assemble lines from the appended fragments. `appendString:` delivers
  pieces that can hold several lines or part of one. A prompt without a
  newline stays a partial line until more text arrives.
- Convert each line from `NSAttributedString` into text, style runs, and a
  shared style table. Keep the timestamp, `RDLineClass`, tooltips, and
  links as line metadata.
- Remove control characters and escape sequences from world text.
- Trim the journal by line count.

### Display model

- Define sections: ID, kind, journal line range, revision, open or closed
  to new lines, collapsed state, and summary.
- Start with simple grouping rules, because triggers cannot create
  sections yet:
  - start a section at each echoed command (`localEcho` line class),
  - start a section where the line class changes, for example to
    `console`,
  - start a section at a size limit.
- Write each summary from the section's first line and its line count.
- Add debug menu commands: collapse all but the newest section, expand
  all, and collapse sections of a chosen kind.

### Layout

- Calculate cell widths per grapheme cluster, following the rules in the
  design document. Start with Atlantis's own tables or measurements, and
  record where they disagree with SwiftTerm.
- Wrap lines at the window's column count. Draw a timestamp column and a
  disclosure marker column separately from the text.
- Try both ways of measuring scroll position, since the first version
  only follows the end and can afford either:
  - **Relative to the anchor**, as Codex does. Layout wraps only the
    sections near the visible rows, keeps them in a bounded cache, and
    never measures the whole scrollback. A resize rewraps a screenful,
    whatever the size of the journal. There is no exact scroller.
  - **A row count per section**, in a prefix-sum array or Fenwick tree,
    so collapsing changes only one entry and an exact scroller is
    possible. A width change invalidates every count, so large
    scrollback should rewrap near the anchor first and the rest in the
    background, using estimates until then.
- Record what a resize costs with each approach on a long journal, to
  decide whether an exact scroller is worth it for the real pane.

### Viewport

- Follow the end of the output. That is the only scrolling the first
  version needs.
- Optionally add debug menu commands to scroll back a page and return to
  the end, to check that the scroll anchor stays put when sections
  collapse.

### Frame builder and escape-sequence output

- Build the visible rows as cells, and redraw the whole screen for every
  frame at first.
- Write escape sequences: enter the alternate screen, hide the cursor, turn
  off auto-wrap, wrap each frame in synchronized output, position each
  row, and send SGR colors and styles.
- Build at most one frame per display refresh.
- Later, send only the rows that changed, and scroll the region when
  appending at the end.

### Debug window

- Add a debug menu command that opens a window for the focused spawn, with
  a SwiftTerm `TerminalView` that fills the window.
- Use the world's font and colors.
- Rewrap and redraw when SwiftTerm reports a new size through
  `sizeChanged(source:newCols:newRows:)`.
- Discard everything SwiftTerm sends back through `send(source:data:)`,
  including keystrokes if the view is focused.
- Allow switching between SwiftTerm's Core Graphics and Metal renderers,
  to compare them.
- Optionally reserve one row for debug information, such as the section
  count, the number of rows rewrapped, and the frame time.

## What it lets us evaluate

- Whether sections built from simple rules are useful, and what triggers
  and scripts would need to create better ones.
- How collapsed sections and their summaries read, next to the full output
  in the real pane.
- Whether cell widths and wrapping agree with SwiftTerm for emoji, CJK,
  combining, and flag sequences.
- How the window keeps up with bursts of output, and how fast it rewraps
  long scrollback after a resize, with and without a row index.
- Whether the journal and display model are good enough to become the
  source of `scrollbackData`, logging, speech, and review.

## Later extensions

Each of these builds on the same layers:

- debug-only script bridge calls that let triggers start, summarize, and
  collapse sections,
- scrolling, selection, links, and toggling sections with the mouse,
- an input pane drawn on the grid,
- a replay tool that runs recorded journals through the same layers in a
  terminal, for benchmarks without a live world,
- a client that attaches to the app over a local socket and draws in a real
  terminal, to compare cell widths across terminals.

## Notes

- **The window is a second consumer of output.** It keeps its own copy of
  the lines. Memory use is acceptable for a debug window, but trim its
  journal.
- **SwiftTerm takes focus.** Clicking the view makes it first responder,
  and typing then goes to SwiftTerm, which sends bytes the window
  discards. The real input field must stay usable.
- **No change to existing behavior.** With no debug window open, output,
  logging, and the real pane must behave exactly as before. The existing
  hosted tests should still pass.
- **Not a renderer decision.** The window uses SwiftTerm because it is the
  leading candidate. The layers above the escape-sequence output do not
  depend on it, so another renderer can replace it later.
