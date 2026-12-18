# World session ownership model

This note is a discussion checkpoint, not an approved design. It records
how Atlantis currently owns an open world, why closing windows and views
leaves inconsistent state, one candidate model, and alternatives still to
be compared. It complements the lifecycle research on the local
`fix/mush-editor-lifetime` branch (`c532921`,
`Documentation/LifecycleHardening.md` on that branch), which reproduces
several of the defects referenced here.

Findings below come from reading Atlantis at `2aa0997` and Lemuria at
`67a9eba`. The source sites cited in
[How a session begins today](#how-a-session-begins-today) and the line
routing in `handleOutput:` were rechecked against `f38fb4d` on
2026-12-06. Unless a section says otherwise, the findings are source
traces and have not been reproduced by hosted tests.

## Terms

- **World definition**: the saved `RDAtlantisWorldPreferences` record.
  It is persisted through the main controller and is already canonical.
- **World session**: an open `RDAtlantisWorldInstance`. It owns the
  connection, spawns, logs, uploaders, events and scripting state.
- **Presentation**: Lemuria's manager, windows, displays and collections,
  plus each spawn's SwiftUI host view.

## Current ownership

There is a session registry but no session owner.

- `RDAtlantisMainController` keeps sessions in `_rdConnectedWorlds`,
  keyed by lowercase base path (`addWorld:` / `removeWorld:`). Removal
  only deletes the lookup entry.
- Strong references to a session also come from:
  - each spawn: `RDAtlantisSpawn` → `SpawnController.instance`, and the
    `NSHostingView` → `SpawnView` → controller;
  - each log: `RDLogType._rdWorld`;
  - each uploader: `UploadEngine._rdWorld`, with the engine itself kept
    alive by its scheduled repeating timer;
  - indirectly, Lemuria displays, whose creation references are never
    released and which hold collections, tab items and host views.
- Unretained references to a session or its spawns are held by
  `AtlantisState` (`_rdEventWorld`, `_rdEventSpawn`), the session's
  `_rdMainView`, the log save dialog through its state, and Lemuria's
  `_rdCurView` and sheet `contextInfo` values.
- The session holds its spawns in `_rdSpawns` and its logs and uploaders
  in arrays, so each spawn, log and uploader forms a retain cycle with the
  session that only explicit teardown breaks.

Spawn membership is recorded in three places that are updated by
different code paths and can disagree:

1. the session's `_rdSpawns`, keyed by internal path;
2. Lemuria's `_rdAllViews` and UID-keyed `_rdWindowMappings`;
3. each window's collection (`_rdCachedObjects` and descriptor subviews).

## How a session begins today

Every path that creates a session calls
`initWithWorld:forCharacter:withBasePath:`:

| Path | Site | Releases its `alloc` reference |
| --- | --- | --- |
| Startup auto-open and auto-connect | `WorldCollection.m:295`, `:324` | No |
| World menu | `WorldCollection.m:381`, `:400` | No |
| Address Book | `AddressBook.m:890`, `:917` | No |
| Opening a world from a link | `RDAtlantisMainController.m:277` | No |
| Quick connect | `RDAtlantisMainController.m:1515` | Yes |
| Script `connectWorld` | `ScriptBridge.m:268` | No |

The initializer builds the main spawn before registering the session,
and Lemuria's `addView:` always places that spawn in a window. World
settings editors under `Preferences/` work only on the saved definition
and never create or look up a session; an open session picks up changes
through `RDAtlantisWorldDidUpdateNotification`.

All paths except quick connect keep their `alloc` reference, and
`addWorld:` retains the session again in `_rdConnectedWorlds`. After
`closeAndRemove`, those sessions cannot deallocate regardless of view
teardown. This is a separate leak from the Lemuria display graph, and it
also hides the `_rdOutputTimer` over-release in `dealloc`.

### Sessions without a main view

No intended workflow keeps a session loaded without its main spawn
view. A session exists exactly while its main spawn is open, and closing
the main spawn by any route calls `closeAndRemove`. Cases that can look
like a missing main window are not exceptions:

- **Open and disconnected.** Auto-open without connecting, a dropped
  connection and script disconnection all leave the main spawn open, and
  the session can reconnect.
- **Main spawn elsewhere.** Lemuria can place the main spawn in another
  window, an unselected tab, a collapsed outline, or a minimized or hidden
  window. The code has no "main window" concept, only the main spawn view.
- **Creation and teardown.** The session briefly lacks a main view during
  `init` and `closeAndRemove`. Event actions run inside both: `opened` at
  the end of initialization and `closed` during teardown.

Every way a session outlives its main view is a defect: uploads that keep
running, logs opened by a `closed` event action, log save sheets that
complete after closure, leaked Lemuria displays and the unreleased
creation references above.

## How a session ends today

The session's lifetime is driven by presentation. Closing the main
spawn's view, by any route, calls `RDAtlantisSpawn.close`, which calls
`closeAndRemove` on the session. There is no session-level close request
that presentation reflects.

`closeAndRemove` sets `_rdShuttingDown`, closes all logs, disconnects,
fires the `closed` event, removes the notepad, removes spawns from
`_rdSpawns` while enumerating it, asks the manager to remove each spawn
(which calls `close` a second time), saves the world definition and
unregisters the session. Afterwards the object is unregistered but still
reachable through any remaining strong holder. Few callers check
`_rdShuttingDown`.

Disconnected is a valid state: the session stays registered and can
reconnect. Logs stay open across disconnection. Lemuria treats a view as
live only while connected, so a disconnected world's window closes
without confirmation.

### Closing a window that holds only a child spawn

When the main spawn is in another window, `RDNestedViewWindow -close`
calls the child's `close` (controller teardown and `spawnWasClosed:`)
and then removes it from the window's collection. Neither step reaches
the manager. The manager keeps the child in `_rdAllViews` and keeps the
closed window in `_rdWindowMappings`, so both stay alive. `viewByPath:`
and `currentFocusedView` can return the torn-down child, and a later
spawn at the same path registers a second descriptor under the same UID.
Closing the session later does not remove the stale child, because it is
neither in `_rdSpawns` nor a subview of the main spawn.

### Closing the window that holds the main spawn

`closeAllViews` closes children and then the main spawn, entering
`closeAndRemove` as described above. Two ordering hazards follow:

- Logs close before the `closed` event fires. An event action that opens
  a log adds it to a shutting-down session, where nothing closes it.
- Manager removal mutates the window's `_rdCachedObjects` while
  `closeAllViews` enumerates it. In contained window mode, where one
  window holds several worlds, a later top-level view could be skipped.

Logs opened before the close are closed and released correctly. The
session object itself is likely to survive through the leaked display
graph, as observed in the `c532921` research on a nearby revision. That
survival also prevents `dealloc` from reaching the over-released
`_rdOutputTimer`, so fixing display ownership first would expose that
crash.

## Why the Lemuria window model matters

Lemuria can move a spawn to another window, switch between source,
outline, classic-tab and tab-bar displays, collapse placeholders and
scatter views one per window. Each of these changes which window,
display and collection hold a spawn without involving the session. A
session's spawns can be spread across several windows, and one window can
hold spawns from several sessions. Any model in which a window, display
or descriptor `close` decides session or spawn lifetime has to be
correct for every combination of these operations, and each new display
or move path becomes another place to get teardown right.

## Candidate model: the session registry owns sessions

- The main controller's registry is the only long-lived strong owner of
  a session, with explicit states: opening, connected, disconnected,
  closing and closed.
- Closing is a session operation. Closing the main spawn or its window
  requests it; the session then tears down its spawns, logs, uploaders
  and events in one fixed order and finally asks presentation to remove
  its views. The `closed` event would fire before logs close.
- The session's spawn list is authoritative. Lemuria registration and
  window placement derive from it, and every removal goes through one
  path, so each descriptor closes once.
- Spawn controllers, logs, uploaders, sheets, timers and `AtlantisState`
  refer back weakly, or by session identifier, and check state before
  acting. Logs and uploaders are owned by the session.
- Presentation objects own only presentation. Closing a window that
  holds a child spawn becomes a request to the session to close that
  spawn, rather than a direct teardown.

Implications to examine:

- `RDAtlantisSpawn.close` is Lemuria's removal callback and also the
  trigger for session teardown. Separating them changes the descriptor
  contract or needs an Atlantis-side adapter.
- Weak back-references in Objective-C manual retain/release code need
  `__weak` support in those files or zeroing through explicit
  invalidation. Mixed Swift and Objective-C ownership needs a rule for
  which side owns.
- Scripting, events and delayed `performSelector:` work hold sessions
  and states across run-loop turns and need to tolerate a closed session.
- Lemuria still has its own leaks and unowned callback contexts. The
  session model narrows what those defects can damage, but does not
  remove the need to balance displays, tab items and placeholders.

## Alternatives to compare

1. **Guards on the current model.** Add an explicit closed state, check
   it at every entry point, retain where pointers are borrowed, and fix
   ordering and enumeration bugs in place. This is the smallest change,
   but every new path still needs the same care, which is the problem
   this note is about.
2. **Session registry as owner** (the candidate above).
3. **Identifier-based references.** Long-lived objects store a session
   or spawn identifier and resolve it through the registry each time.
   A stale reference fails the lookup instead of reaching a freed or
   closed object. The questions are identifier reuse, since spawn UIDs are
   currently derived from paths, and lookup cost on output paths.
4. **Presentation as a projection of session state.** Lemuria windows
   and displays are rebuilt or updated from a model that lists sessions,
   spawns and their window placement, as in a view-model design. Window
   and display changes cannot then alter session state. This needs the
   most Lemuria change and overlaps the
   [Lemuria migration plan](LemuriaMigrationPlan.md).
5. **Spawns owned by windows, sessions referenced weakly.** Make the
   current behavior explicit: windows own spawns, and a session lives
   while any of its spawns is open. This matches today's presentation
   but makes session lifetime depend on window operations, which the
   re-windowing features make hard to reason about.

## Line identity and log ownership

Logs belong to the session, not to spawns, and nothing identifies an
incoming line across the spawns that receive it.

`handleOutput:` makes one working copy and one `AtlantisState` per
incoming line, then checks each spawn configuration. Each matching spawn
gets a delivery through `text:toSpawn:processEvents:withState:`, which
makes a fresh copy, calls `fireEventsForString:onSpawn:withState:` and
appends the line. That method resets the shared state to the spawn, fires
line events and then offers the line to every log in `_rdLogfiles`. A log
with no spawn path accepts every delivery. A spawn log accepts a delivery
only when the state's spawn path equals its own path string. If no
pattern matches, the main spawn receives the only delivery.

The closest thing to a line identifier is the `RDTimeStamp` attribute.
`RDAnsiFilter` sets it each time it filters an attributed string
(`RDAnsiFilter.m:549`). `handleData:afterFilter:` runs that pass once per
complete line, and once per flushed partial line on MUD worlds (see
[Current line intake](#current-line-intake)), so each delivered fragment
gets its own `NSDate`. Each delivery's copy shares that object, but
nothing makes it unique across fragments, and it carries no sequence.
Logs format it as text, and the scrollback export sorts by it, so object
identity is lost.

Consequences, from source tracing:

- A line that matches N spawn patterns is written N times to every
  world log, and line events fire N times. Each spawn log writes it once.
- Lines copied or moved through `RDExtraSpawns` are appended to their
  target spawns without events or log writes, so those spawns' logs miss
  them. A moved line is logged under the original spawn's path.
- The combined scrollback export merges each spawn's scrollback and
  sorts by `RDTimeStamp`. A line routed to two spawns appears twice and
  cannot be reliably deduplicated. Lines with equal timestamps have no
  defined order, because `sortUsingFunction:` is not documented as stable.

A session-owned model could assign each incoming line an identifier,
such as a per-session sequence number, when it arrives. Routing would
then be recorded once per line. Logs could write each line once, or once
per spawn by explicit choice, and exports could deduplicate and preserve
arrival order.

## Candidate extension: a session journal with spawn views

This extends the candidate model. As of 2026-12-06 it is the preferred
direction for scrollback: one journal per session, read through
filtered projections, with no event sourcing. Nothing rebuilds
application state by replaying the journal. The output view may become a
virtualized view over a projection instead of owning its own
`NSTextStorage`. The open questions below still need answers before
implementation.

The session would keep a journal of inbound, outbound and locally generated
lines: server output, typed commands and local slash commands, upstream
sends, script output and status messages; see
[Kinds](ProposedJournalModel.md#kinds) and
[Shape](ProposedJournalModel.md#shape). The main spawn's output pane and
every other spawn would show
filtered views of that journal instead of keeping their own copies.

This differs from the [output-pane design](SpawnOutputPane.md#journal).
That design gives each spawn
its own journal, trimmed by the spawn's `setMaxLines:`. Here the journal
moves up to the session, and each spawn's display model becomes a
projection of it. The layout, viewport, frame builder and grid renderer
layers stay per spawn and do not change:

```
World output → filters, triggers, scripts
  → Session journal: entries with recorded routing
  → Per-view projection: routing filter, start, retention
  → Display model, layout, viewport, frame builder, grid renderer
```

### Routing is recorded at arrival

A line's destination depends on spawn patterns in configuration order,
`RDExtraSpawns` copies and moves, display and log omit flags, event
actions such as line class and highlights, gags, and the grab and Fugue
lines taken before routing. Re-evaluating patterns when a view is drawn
would reinterpret history after a pattern edit and could not reproduce
script-driven copies. Each entry therefore stores its routing result:
receiving spawn paths, whether a move hid it from the original spawn, and
its omit flags. A view's filter is mostly "entries routed to this spawn".

Filtering by a spawn's current pattern is still useful, but as an
explicit query rather than the way a spawn shows its history. Examples
are backfilling a newly opened spawn, or an ad hoc view such as "every
line matching this pattern". Both kinds of filter use the same
[read API](ProposedJournalModel.md#reading-the-journal).

The main spawn shows entries with no other route or routed to it,
matching the `if (!spawned)` fallback in `handleOutput:`.

### Entries and indexing

[ProposedJournalModel.md](ProposedJournalModel.md) sketches the entry
type, its invariants and the choices it forces. Its
[Prior art](ProposedJournalModel.md#prior-art) section compares
projects that serve several views from one ordered record.

- Each entry has a per-session sequence number, its own arrival time,
  a [kind](ProposedJournalModel.md#kinds) (received text, typed input,
  local commands, typed and automatic sends, status messages and text
  written to a spawn; local echo is a recorded delivery) and styled
  text with the attributes logs and tooltips use (`RDTimeStamp`,
  `RDLineClass`, `RDOmitSpan`, `RDTooltips`).
- The sequence number is the line identity asked about in
  [Line identity and log ownership](#line-identity-and-log-ownership).
- Views, logs and exports store sequence numbers, not array positions.
  Scroll anchors, selections and search results survive trimming, and a
  start position that has been trimmed clamps to the oldest entry.
- Entries never change. Prompts (`RDPromptMarker`, `_rdMudPrompted`),
  ANSI holdover and partial lines are held by the session until the line
  is finished, and only then become an entry. See
  [The unfinished line](#the-unfinished-line).

### Current line intake

From source tracing of `handleData:afterFilter:`
(`RDAtlantisWorldInstance.m`):

1. Each network read passes through the byte-level input filters, such
   as telnet and compression. The telnet filter turns `IAC GA` and
   `IAC EOR` into the private sequence `ESC [ 1 a` followed by a newline,
   so a GA- or EOR-terminated prompt arrives as a complete line.
2. Any held-over bytes from the previous read are prepended. The data is
   decoded with the world's input encoding, falling back to ISO Latin-1.
   All carriage returns are removed.
3. The text is split at each newline. Each complete line, with its
   newline restored, passes through the per-line filters, including
   `RDAnsiFilter`, and is delivered with `handleOutput:`.
4. Text after the last newline is re-encoded and held in
   `_rdHoldoverBlock` until the next read.
5. For worlds whose codebase is MUD (`AtlantisServerMud`), the held text
   is delivered at once, without a newline, through the per-line filters
   and `handleOutput:`. TinyMU and IRE worlds keep holding it. No timer
   flushes held text for any codebase.

Consequences:

- On MUD worlds, partial lines appear in the output pane as they arrive,
  as observed in use. On TinyMU and IRE worlds, a partial line is not
  shown until its newline arrives, unless it is a GA or EOR prompt.
- `RDAnsiFilter` keeps an unterminated escape sequence as its own
  holdover and prefixes it to the next string, so a displayed fragment
  contains only complete escape sequences. Its color state carries over.
- A MUD line split across reads is delivered as separate `handleOutput:`
  calls. Each fragment is routed, matched against triggers and spawn
  patterns, and written to logs on its own. A trigger or spawn pattern
  that needs the whole line can miss, and the fragments of one line can
  be routed to different spawns. They appear joined in a spawn only
  because the first fragment has no newline.
- When the ANSI filter marks a prompt, `handleOutput:` sets
  `_rdMudPrompted` and removes a newline at the start of the next
  delivery, so the server's own newline after the prompt is not shown
  twice.
- Decoding falls back to Latin-1 for the whole read whenever the input
  encoding fails. A UTF-8 character split across two reads appears to
  make the first read fail as UTF-8, so its non-ASCII text would be
  decoded as Latin-1. Because Latin-1 decoding always succeeds, the
  branch that holds undecodable data is unreachable. These are source
  findings to confirm with a test that splits a multibyte character.

### The unfinished line

The session journal is immutable. An entry is appended once its line is
finished and never changes. Earlier versions of this design kept a *live
entry*, the newest entry, which stayed mutable until it was finalized. That
is replaced by the
[unfinished line](ProposedJournalModel.md#the-unfinished-line), which the
[session prototype](../Prototypes/SessionSpike/SessionPrototypePlan.md)
tested.

This still follows the owned-transcript prior art from Codex recorded in
[SpawnOutputPane.md](SpawnOutputPane.md#prior-art-codex-owned-transcript).
In Codex, only the live cell at the end of the transcript changes while
output streams, and finished cells are immutable. Its terminal mode writes
only finished cells into the terminal's scrollback, because once written
"the terminal owns those rows", and keeps the live cell in a redrawn area.
Atlantis keeps the same split, but the changing part lives outside the
record:

- **The session holds the unfinished line.** Text still arriving, with its
  styles and the time its first character arrived, belongs to the session,
  not the journal. Other code can read it and be notified when it starts,
  changes or ends. It always ends by becoming a journal entry.
- **Display and record are separate.** Views may show the unfinished line
  after their entries. Logs, exports, speech history and line events read
  only the journal, so they never see text that could still change. A log
  is the equivalent of Codex's terminal scrollback: once a line is written,
  the file owns it.
- **Presentation is a layer above the journal.** A spawn view may present
  one entry or a group of entries as a semantic section, such as a command
  with its response, a room or a fight, and change that section as later
  entries arrive: extend, collapse, summarize, decorate or merge it. These
  sections are mutable but ephemeral. They belong to the view's
  [display model](SpawnOutputPane.md#display-model), can be rebuilt from
  the journal, and are never written back to it. Codex's activity groups
  absorbing later content correspond to these sections, not to journal
  edits.
- **Anchors, selection and search** refer to journal entries, which don't
  change. Only the unfinished line and the view's own sections need to
  account for change.

The two problems that had no Codex counterpart are settled in the
[proposed event model](ProposedEventModel.md#finished-and-unfinished-lines):

- **Routing a partial line.** Unfinished text is shown only in the main
  spawn. The line is routed once, when it's finished, and rules can still
  gag or move it then. On MUD worlds today each fragment is routed
  separately
  ([#62](https://github.com/jimcheng256/Atlantis/issues/62)), and that
  intentionally isn't preserved.
- **Finishing a line.** A newline, a GA or EOR prompt mark, the world's
  prompt check, the user sending input, disconnection or closing the
  session. There is no timeout: text that nothing recognizes as a prompt
  stays visible until the user replies, and is then recorded as a partial
  line. Every path ends in an entry, so a prompt is never kept out of the
  log indefinitely.
### Late-opened spawns

- A spawn created by a pattern match exists because an entry was routed
  to it, so that entry is where its history starts. No creation time is
  needed.
- A spawn opened manually or reopened after closing needs a policy:
  start from now (current behavior), restore entries previously routed to
  its path, or backfill retained entries that match its current pattern.
  This could be a per-spawn setting or a choice when opening.

### Retention

A single journal limit would let busy main-spawn traffic evict a quiet
spawn's history, which per-spawn trimming prevents today. The default
stays unlimited, matching `maxLines` 0. Memory falls compared with
today, because a line routed to several spawns is stored once instead of
once per text storage. A spawn's `maxLines` becomes the limit of its
view, and an entry is discarded only when no view or log position still
needs it. Moving old entries to disk is not planned; see
[Retention](ProposedJournalModel.md#retention).

### Consequences

Improvements:

- Logs become journal consumers with a position and a filter. A world
  log writes each entry once, spawn logs can include copied and moved
  lines by choice, and logs no longer depend on views or windows.
- Scrollback export becomes an ordered range query, replacing
  `scrollbackSort` and its undefined order for equal timestamps.
- Closing windows, moving spawns and switching Lemuria displays only
  drop or recreate views. Stale Lemuria registration can still occur but
  can no longer lose or fork the record.

Costs and decisions:

- **Events once per entry.** Events now fire once per receiving spawn
  with spawn-specific state and change each copy separately. The agreed
  direction is to fire once per entry, at the level of the session. This
  changes events that edit the line for one spawn; see
  [Existing events](ProposedEventModel.md#existing-events).
- **Local text.** Local echo, `handleStatusOutput:`, script echo and
  console lines each need a routing default and an export rule, including
  the current export exclusion of `console` lines. Sensitive outbound
  text adds its own rule; see
  [Sensitive entries](ProposedJournalModel.md#sensitive-entries).
- **Display cost.** Showing a large filtered history in `NSTextView` is
  expensive. The design depends on a virtualized, Atlantis-owned viewport
  like the grid renderer's. Before that exists, an adapter subscribes to
  the spawn's projection and appends to the existing `NSTextStorage`
  incrementally, with limited backfill.
- **Scripts.** Script APIs that read or change scrollback or address a
  spawn's output need to target either the journal or a view.

### Migration order

1. Assign sequence numbers and record routing in `handleOutput:` while
   keeping per-spawn appends. Compare the recorded routing with current
   output.
2. Move logs to journal positions. This removes repeated world-log lines,
   a visible change that needs approval.
3. Serve scrollback export and `scrollbackData` from the journal.
4. Render output panes from projections, together with the grid renderer
   work. Until then, an adapter appends each projection's updates to the
   existing `NSTextStorage`.

Steps 1 to 3 do not depend on Lemuria or the renderer, and follow the
session ownership changes. Recording only finished lines in step 1, as
[the unfinished line](#the-unfinished-line) describes, also addresses
partial-line matching on MUD worlds
([#62](https://github.com/jimcheng256/Atlantis/issues/62)).

These steps cover the journal model within its
[scope](ProposedJournalModel.md#scope): what Atlantis needs for correct
views and logs.

## Decisions

Agreed by 2026-12-13:

- Closing the main spawn closes the session, as it does now. A session
  doesn't survive without its main view, so any model can treat closing
  the main spawn as a session close request, and any remaining holder of
  a closed session as a defect.
- Line events fire once per line, for the session. See the
  [proposed event model](ProposedEventModel.md).
- A world log records each line once, not once per receiving spawn.

## Open questions

- Should a disconnected session with no open views remain registered?
- Which layer owns spawn identity when a path is reused after close?
- Should the session assign line identifiers at ingest? If so, should
  copied and moved lines reach their target spawns' logs?
- Should the journal belong to the session, as in the extension above,
  or to each spawn, as in [SpawnOutputPane.md](SpawnOutputPane.md#journal)?
- What should a manually opened or reopened spawn show from earlier
  entries, and should the user choose?
- How a partial line is routed, which events finish it, and whether
  triggers see whole lines are proposed in
  [Finished and unfinished lines](ProposedEventModel.md#finished-and-unfinished-lines)
  and summarized in [The unfinished line](#the-unfinished-line).
- Which of the `c532921` probes, and which new probes for the two close
  cases above, should become the acceptance tests for any model?
