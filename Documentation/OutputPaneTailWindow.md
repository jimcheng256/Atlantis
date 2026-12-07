# Output tail window (option)

Status: an option, not a plan. Nothing is scheduled. Memory use is
acceptable for current use, so this may never be needed.

This document describes a way to bound the memory of the current output
pane without replacing it. `RDTextView` keeps drawing the output, but its
text storage holds only the newest lines. A journal holds the full
scrollback, and older lines are loaded into the view when the player
scrolls back to them.

It is an alternative to waiting for the cell-grid pane in
[SpawnOutputPane.md](SpawnOutputPane.md), not a step that pane requires.

## Background

`RDTextView` keeps all scrollback in one `NSTextStorage`. A line limit of
0, the default for most spawns, keeps everything. The spawn output uses
non-contiguous layout (`d335547`), so a resize no longer rewraps the
whole buffer, and Lemuria's trimming and search fixes (`67a9eba` in
Lemuria) keep trimming correct with it. These costs remain on long
sessions:

- memory for the attributed string and its layout data,
- search, which copies the whole string each time,
- `scrollbackData`, which builds a paragraph array over the whole storage.

## How it would work

- **Journal.** The controller records each line in a journal, as in step 3
  of the [output pane migration order](SpawnOutputPane.md#migration-order).
  `scrollbackData`, log backfill, and search read the journal. With a
  session journal, the spawn reads its
  [projection](ProposedJournalModel.md#projections) instead, and the tail
  window is the adapter that appends the projection to the text storage.
- **Tail window.** The text storage holds at most N lines from the end of
  the journal, for example 5,000 to 10,000.
- **Loading older lines.** When the visible area comes near the top of the
  storage, the view inserts the next older chunk from the journal above
  it. The character anchor that trimming uses keeps the reader on the
  same line while text is inserted above.
- **Returning to the end.** When the player returns to the end and
  following resumes, the view trims the storage back to N lines with the
  existing trimming code.
- **Search.** Search runs over the journal. A match outside the window
  loads the chunk that contains it, then selects and reveals the match. It
  keeps today's toolbar behavior: ignore case, continue from the last
  match, and beep if there is no match.

## Trade-offs

- **The scroller covers only the loaded lines.** The thumb jumps when a
  chunk loads, as in chat apps and Codex's paged history. An exact
  scroller over the whole journal would need a fully virtualized window
  and per-line height estimates. That is close to the cost of the grid
  viewport, so it is out of scope here.
- **Selection is limited to loaded lines.** Selecting into older history
  loads it first. Selection and copying otherwise behave as today.
- **Line limits change meaning.** The spawn line limit would bound the
  journal, not the view. A limit of 0 keeps the whole journal.
- **Accessibility.** VoiceOver sees only the loaded lines. Speech and
  review in the design document read the journal instead.
- **Collapsible sections are not a good fit.** Collapsing would replace
  text in the storage with a summary. Selection and search across
  collapsed text would be awkward. Leave sections to the grid pane.

## Tasks

- Add the journal and route `scrollbackData`, log backfill, and search to
  it. This work is shared with the grid pane.
- Keep the text storage as a window over the journal, with mappings
  between journal line numbers and storage offsets.
- Load older chunks near the top of the storage, holding the reading
  position with the character anchor.
- Trim back to N lines when following resumes.
- Move search to the journal, and load and reveal matches outside the
  window.
- Add hosted tests for loading chunks, keeping the reading position,
  search across chunks, and trimming after returning to the end.

## What carries over to the grid pane

- The journal, journal-based search, and `scrollbackData` from the
  journal.
- The anchor and the separate following state of the viewport.

Only the code that moves lines in and out of `NSTextStorage` would be
discarded.

## When to consider it

- Memory use on long sessions becomes a problem before the grid pane is
  ready.
- Search or log backfill becomes slow on large buffers.
