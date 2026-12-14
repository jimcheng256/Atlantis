# Proposed journal entry model (draft)

Status: draft for discussion. Nothing in the app adopts this model. As
of 2026-12-06 a single session journal read through filtered
projections is the preferred direction for scrollback; see
[SessionOwnershipModel.md](SessionOwnershipModel.md#candidate-extension-a-session-journal-with-spawn-views).

This sketches a journal entry for the session-owned journal described in
[SessionOwnershipModel.md](SessionOwnershipModel.md#candidate-extension-a-session-journal-with-spawn-views).
It reuses the text and style storage from the
[output pane journal](SpawnOutputPane.md#journal) and adds what a session
journal needs: identity, kind, causation, routing and completion. Field
names are placeholders.

The journal records the whole session in order, not only what the server
sends: what arrives from the server, what the user types (including local
slash commands that run scripts), what is sent upstream, text that
scripts display, and local status messages such as a dropped connection.
Where the design notes leave a question open, this document names the
question rather than settling it. How rules and scripts act on a line is
covered by the [proposed event model](ProposedEventModel.md).

## Scope

The model covers what Atlantis needs to display, route and log a session
correctly. It is one ordered record per session that views and logs
read; it is not a general event store:

- only views, logs, exports and input history read it, and nothing
  rebuilds application state by replaying it;
- it stays in memory;
- it does not record why automation acted, hold app diagnostics, or
  interpret game output beyond the grouping views need.

## Shape

- **One record, many readers.** Spawn views filter entries by route and
  kind, logs read final entries from their own positions, and exports
  read ranges. Views update synchronously on the main thread, so a pane
  never shows a state behind the journal.
- **Results recorded at intake.** Entries store routing, annotations and
  arrival styles as decided when the line arrived, not only the raw
  text, because running old lines through today's triggers would give
  different results.
- **One mutable entry.** The last inbound entry stays mutable until it is
  finalized; see [The live entry](SessionOwnershipModel.md#the-live-entry).
  Every other entry never changes.
- **State outside the journal.** Spawn configuration, window layout and
  connection objects stay where they are. The journal holds the
  session's history, not the whole app's state.

## Entry

```swift
/// Per-session, strictly increasing, never reused. Line identity for views,
/// logs, exports, anchors and scripts.
struct JournalSequence: Hashable, Comparable, Sendable {
    let rawValue: UInt64
}

struct JournalEntry: Sendable {
    // Identity and time
    let sequence: JournalSequence
    let arrival: Date                 // first fragment; replaces RDTimeStamp's role
    let connection: UInt32            // connect count within the session, so logs
                                      // and exports can mark reconnect boundaries

    // Completion of the live entry
    var revision: UInt32              // increases on every change while live
    var completion: Completion        // .live, or .final(cause, at:)

    // Content, converted once at intake
    let kind: Kind
    let causedBy: JournalSequence?    // the entry that produced this one, e.g. the
                                      // .input behind an .outbound send
    let correlation: JournalSequence? // the root entry of the chain, usually an .input;
                                      // nil for entries nothing caused
    let isSensitive: Bool             // credentials: redacted before storage
    var text: JournalText             // as received; never changes once final
    var presented: JournalText?       // as changed by rules; nil when the same as text
    var annotations: LineAnnotations? // nil for most lines

    // Routing recorded when the line arrives
    var routing: Routing
}

enum Kind: UInt8, Sendable {
    case inbound      // from the server
    case outbound     // sent upstream, after aliases and expansion
    case input        // what the user typed, including local slash commands
    case scriptOutput // text a script displays
    case status       // local messages, such as a dropped connection
}

enum Completion: Sendable {
    case live
    case final(FinalizationCause, at: Date)
}

enum FinalizationCause: UInt8, Sendable {
    case newline, promptMark /* GA or EOR */, dataAfterPrompt,
         inputSent, localEntry, disconnected, sessionClosed, timeout
}
```

`arrival` is the time of the first fragment. Today `RDAnsiFilter` sets
`RDTimeStamp` once per delivered fragment; see
[Current line intake](SessionOwnershipModel.md#current-line-intake).

### Kinds

- **Local echo is a view rule.** There is no separate echo text: a view
  that echoes input shows `.outbound` entries, or `.input` entries if
  it should show what was typed before expansion.
- **Causation.** One typed line can expand through aliases or scripts
  into several upstream sends, or none. `causedBy` links each `.outbound`
  and `.scriptOutput` entry to the `.input` or entry that produced it.
- **Only inbound text can be live.** Input, outbound sends, script output
  and status entries are complete when appended.
- **Consumers choose kinds.** Triggers and spawn routing evaluate
  `.inbound` entries, and possibly `.status`. Input events and aliases
  evaluate `.input`. Each log chooses which kinds it writes. A route
  index needs a kind dimension, or kind becomes part of every filter.
- **Readers replace separate stores.** Input history (recalling earlier
  commands) reads `.input` entries, and connection history reads
  `.status`.
- **Naming.** The kind is `.input`, not `.command`. An `.input` entry
  records that the user submitted this text; what happens next is
  decided after it is recorded.

App diagnostics stay in unified logging (`os_log`) and are not journal
entries.

### What is recorded, shown and logged

The journal records all session activity, whether or not any log includes
it. Leaving something out of a log is a filter that can be changed later.
Leaving it out of the journal can't be undone.

| Entry | In logs by default | Today |
| --- | --- | --- |
| Server line | Yes | Logged |
| Typed line, and the send it becomes | Once, when local echo is on | Logged when local echo is on |
| What an alias sends | No | Not echoed or logged |
| Local command, such as `/logs` | No | Not echoed or logged |
| Command output and other status messages | No | Shown as `%%` lines, not logged |
| Text a rule or script writes to a spawn | No | Not logged |

The defaults approximate what Atlantis does now. Each log has a setting for
each kind of entry, so a user can include or leave out any of them, which
isn't possible today. Rules can't keep a server line out of a world log.

- **Each log chooses received or presented text,** starting with received.
  Both are in the same entry, so they share its ID. Today's logs get the text
  after events have changed it, so this default is a difference.
- **A typed line is two entries,** `.input` and `.outbound`, with the same
  text. Echo and logs show the `.outbound` one, so it appears once.
- **A local command is recorded even if it prints nothing.** Its output
  points back to it with `causedBy`, so that field is needed as soon as
  local commands are recorded.
- **Rules don't run on local entries:** input, sends, status messages and
  text written by rules or scripts. This prevents loops.
- **Secrets are removed before recording,** from local commands as well as
  from what is sent; see [Sensitive entries](#sensitive-entries).
- **Only session activity is recorded.** App diagnostics stay in unified
  logging, and input isn't recorded until it's submitted.

### Input handling

When the user submits a line, the input path appends an `.input` entry
and passes it to a dispatcher, which decides what follows:

- **One entry.** An ordinary MUD command becomes an `.outbound` entry
  with the same text.
- **Several entries.** An alias or local slash command expands into
  several sends, script output or `.status` messages.
- **Nothing.** A local command that only changes state appends nothing
  more.

**Side effects run once, for new entries only.** The input path appends
the entry and calls the dispatcher directly, which sends upstream and
runs scripts. Every other reader treats the journal as read-only, so a
view backfilling or a log or export reading past an entry never sends
anything or runs a script again.

**Cascades.**

- Every resulting entry sets `causedBy` to the entry that triggered it,
  and `correlation` to the root of the chain. A view can collapse or
  highlight everything one typed line caused; see
  [Grouping in views](#grouping-in-views).
- A script that issues a command appends a new `.input` entry caused by
  the script's entry, so recursion stays visible.
- A depth or count limit on a chain stops alias and script loops. How
  Atlantis guards alias recursion today has not been checked.
- Failures are entries too. A local command error or a script exception
  becomes a `.status` or `.scriptOutput` entry caused by the input, so
  the history shows what happened.

**Sensitive input.** When a server turns off echo for a password prompt
(telnet `WILL ECHO`), the typed text is secret before it becomes
`.outbound`. The `.input` entry takes `isSensitive` from the echo state
when it is submitted, not only where credentials are sent; see
[Sensitive entries](#sensitive-entries).

**Ordering.** Inbound lines that arrive while a script runs take
sequence numbers between the script's entries, so the journal records
the order in which things happened.

Open questions:

- Is a multi-line paste one `.input` entry or one per line?
- Should an `.input` entry record which spawn or input field it came
  from, if spawns can have their own input lines?
- Do input events and aliases see text before or after expansion? With
  causation recorded, the journal holds both either way.

### Sensitive entries

Outbound text includes login commands with passwords, and logs write
journal entries. The code that sends credentials marks the entry
`isSensitive`. A local command can contain a secret too, so the same check
applies to `.input` entries. The text is replaced with `[private]` before
the entry is stored, and the entry keeps its time. Views, logs and exports
that include that kind of entry show the time and `[private]`, so the record
shows that something was entered without saying what. Atlantis decides this in the
log writers today; a shared journal has to decide it when the entry is
created.

### First version

The first version can leave out fields that only grouping needs:

- **Keep** `sequence`, `arrival`, `connection`, `kind`, `isSensitive`,
  `text`, `presented`, `annotations`, `routing`, `revision` and
  `completion`. Views, logs, exports and the live entry need these.
- **Keep** `causedBy` if local commands are recorded, to link a command to
  its output.
- **Defer** `correlation` until views group entries; see
  [Grouping in views](#grouping-in-views). It is an optional field, so
  adding it later does not change existing readers.

## Text and styles

Unchanged from the output pane design:

```swift
struct JournalText: Sendable {
    var string: String
    var clusterColumns: [UInt32]  // starting column of each grapheme cluster
    var runs: [StyleRun]          // cover the whole string, ordered, no overlap
}

struct StyleRun: Sendable {
    var clusters: Range<UInt32>   // cluster indices, not UTF-16 offsets
    var style: StyleID            // interned in a session-wide StyleTable
}

struct StyleID: Hashable, Sendable { let rawValue: UInt32 }
```

A `StyleTable` interns foreground, background, bold, italic, underline,
strikethrough and link styles. With a session journal, the table belongs
to the session and its views share it. Attributed strings are converted
once at intake; callers that need `NSAttributedString`, such as
`scrollbackData` and the log writers, get one rebuilt on demand.

## Annotations

These replace the custom line attributes used today.

```swift
struct LineAnnotations: Sendable {
    var lineClass: String?           // RDLineClass
    var isPrompt = false             // RDPromptMarker
    var omittedPrefix: UInt32?       // RDOmitSpan: clusters hidden from logs and exports
    var tooltips: [Tooltip] = []
    var links: [Link] = []
}
```

## Routing

The routing result: where the line was delivered, recorded when it
arrives.

```swift
struct Routing: Sendable {
    var spawns: [SpawnPath]          // matched spawn patterns, in configuration order;
                                     // empty means the main spawn (`if (!spawned)` today)
    var copies: [SpawnPath] = []     // RDExtraSpawns
    var movedFromOrigin = false      // RDExtraSpawnMove
    var omit: OmitFlags = []         // screen, log, activity
    var decided: RoutingPoint        // .firstFragment or .completion (open question)
}

struct OmitFlags: OptionSet, Sendable {
    let rawValue: UInt8
    static let screen   = OmitFlags(rawValue: 1 << 0) // RDScreenOmitLine
    static let log      = OmitFlags(rawValue: 1 << 1) // RDLogOmitLine
    static let activity = OmitFlags(rawValue: 1 << 2) // RDActivityOmitLine
}

/// A session's internal spawn path, the key logs and `_rdSpawns` use today.
struct SpawnPath: Hashable, Sendable { let rawValue: String }
```

## Changes proposed by the event model

The [proposed event model](ProposedEventModel.md#types-shared-with-the-journal)
shares types with the journal, and differs from this draft in three places.
The [session prototype](../Prototypes/SessionSpike/SessionPrototypePlan.md)
tries its version. This draft is unchanged until that has results.

- **Deliveries replace `routing` and `omit`.** A list of deliveries, each
  with its spawn and its own show, log and activity options, covers copies,
  moves and gags. A delivery can also carry its own text, which the current
  event engine needs to edit a line for one spawn.
  A world log doesn't depend on the deliveries, and writes every finished
  line once.
- **Unfinished text stays outside the journal.** The session holds it, and
  an entry is created once the line is finished. Entries then never change,
  which removes the live entry, `revision`, and entries split when a status
  message arrives in the middle of a line. The cost is order: a status
  message that arrives while a line is unfinished comes before that line,
  even though the line started first.
- **`ending` replaces the finalization causes.** It says whether the line
  ended with a newline, as a prompt, because input was sent, or because the
  world disconnected.

## Invariants

- Only the last inbound entry may be `.live`, and only while it is the
  last entry of any kind. Every other entry is `.final` and never
  changes.
- An entry of another kind appended while an inbound entry is live
  finalizes it first: `inputSent` for an outbound send, `localEntry` for
  other local entries. The rest of the server's line becomes a new
  inbound entry that refers to the interrupted one, for example through
  a `continues: JournalSequence?` field, so views and logs can join the
  two. This is preferred to holding the local entry until the line
  finishes, which would delay status messages indefinitely while the
  server sends a long line or never terminates a prompt. How views
  display a joined line remains open.
- `isSensitive` text is redacted before the entry is stored.
- A gag sets `omit.screen`. The entry stays in the journal for logs and
  other views.
- Logs, exports, speech history and line events read only `.final`
  entries. Views may show the live entry and redraw when its `revision`
  changes.
- Trimming removes entries from the front only. A stored
  `JournalSequence` older than the oldest entry clamps to it.

## Kept out of the entry

These belong to each view or consumer, so one journal can serve several
views and logs:

- section membership, collapsed state and summaries;
- grouping of entries for display; see
  [Grouping in views](#grouping-in-views);
- retrospective highlights and other decorations;
- scroll anchors, selection and search matches;
- each view's start position and `maxLines` limit;
- each log's read position and filter.

## Reading the journal

Every reader uses one small API: spawn views, logs, scrollback export,
`scrollbackData`, input history and pattern queries. It runs in the app,
on the main thread, so there is no wire protocol.

```swift
/// "After this entry." Readers treat it as opaque.
struct JournalCursor: Comparable, Sendable {
    let after: JournalSequence
}

struct JournalFilter: Sendable {
    var routes: Set<SpawnPath>?         // delivered to any of these spawns, counting
                                        // copies, moves and the main spawn fallback
    var kinds: Set<Kind>?               // nil matches every kind
    var excluding: OmitFlags = []       // skip entries with any of these flags
    var finalOnly = false               // logs, exports, speech history
    var content: NSRegularExpression?   // explicit pattern queries only
}

enum JournalStart {
    case now                            // live entries only
    case after(JournalCursor)           // catch up, then live
    case retained(limit: Int)           // the newest matching entries, then live
}

enum JournalChange {
    case appended([JournalSequence], through: JournalCursor)
    case revised(JournalSequence, revision: UInt32)   // the live entry changed
    case finalized(JournalSequence)
    case trimmed(upTo: JournalCursor)                 // older entries are gone
    case through(JournalCursor)                       // nothing else matched up to here
}

struct JournalPage {
    var entries: [JournalEntry]         // always in sequence order
    var previous: JournalCursor?
    var next: JournalCursor?
    var complete: Bool                  // no more entries in this direction
    var through: JournalCursor
}

protocol JournalReading {
    var head: JournalSequence? { get }      // newest entry
    var oldest: JournalSequence? { get }    // oldest retained entry
    func entry(_ sequence: JournalSequence) -> JournalEntry?
    func history(_ filter: JournalFilter, after: JournalCursor?,
                 before: JournalCursor?, limit: Int) -> JournalPage
    func subscribe(_ filter: JournalFilter, from start: JournalStart,
                   _ handler: @escaping (JournalChange) -> Void) -> JournalSubscription
}
```

Rules:

- **Filters.** Different fields combine with AND, and the values within
  one field combine with OR. An empty filter matches everything.
  Matching on route, kind and flags is the normal case. A content
  pattern is for explicit queries, such as backfilling a new spawn with
  lines that match its current pattern, and scans the entries it
  covers.
- **Order.** Results are in sequence order whichever way a reader pages.
  `arrival` is only for display. Paging before, after or between two
  cursors covers scrollback export and `scrollbackData`, and replaces
  `scrollbackSort`.
- **Catching up.** A subscription that starts from a cursor reads the
  retained history and then switches to live changes, with no gap and
  no duplicate. The journal is the only writer and runs on the main
  thread, so it makes the switch at one position.
- **`through`.** A filtered reader skips sequence numbers by design.
  Each change and each page carries `through`: everything matching the
  filter up to that position has been delivered. A reader saves
  `through`, not the last entry it matched, so a quiet spawn never
  rescans main-spawn traffic it has already passed.
- **Trimming is reported.** When the journal trims entries a reader has
  not read, the reader gets `trimmed` rather than a silent skip. A
  cursor older than the oldest entry clamps to it, as the invariants
  require.
- **Positions are not entries.** Subscriptions, cursors and log
  positions belong to their readers. Reading never appends to the
  journal, and never runs side effects again; see
  [Input handling](#input-handling).
- **Display cadence.** The journal notifies readers of every change
  immediately. Views may coalesce redraws to about one per frame, so a
  burst of lines does not cause a layout pass for each. Triggers and
  scripts run at intake, before the entry is appended, and are not
  affected.

### Projections

A spawn's projection is a subscription plus the state the spawn keeps:

- its filter, usually the spawn's route with `excluding: .screen`, and
  the kinds its echo settings show;
- the ordered list of matching sequences, kept as changes arrive, so the
  spawn never scans the whole journal;
- its `maxLines` limit, which trims this list and not the journal;
- display state: sections, collapsed state, decorations, anchors,
  selection and search matches. See
  [Kept out of the entry](#kept-out-of-the-entry).

The journal trims an entry only when it is older than every reader's
oldest position: each projection's oldest retained entry and each log's
cursor. With the default of unlimited, nothing is trimmed.

| Reader | Filter | Start |
| --- | --- | --- |
| Spawn view | its route, `excluding: .screen`, kinds by echo settings | `retained`, by the spawn's open policy, or `now` |
| World log | all routes, kinds the log writes, `excluding: .log`, `finalOnly` | `now`, or `after` for backfill |
| Spawn log | its route, otherwise as the world log | as the world log |
| Scrollback export, `scrollbackData` | as the spawn view, or all routes | `history` over a range |
| Input history | `kinds: [.input]` | `history`, newest first |
| Pattern query | a content pattern, optionally a route | `history`, or `retained` then live |

Until the virtualized output view exists, an adapter subscribes to a
spawn's projection and appends its changes to the spawn's existing
`NSTextStorage`.

## Grouping in views

`causedBy`, `correlation` and prompt marks let views group entries
without knowing anything about the game. Groups are view state, computed
from the journal and never stored in it.

### Local cascades

Entries that Atlantis caused share a `correlation`. A view can:

- show an alias such as `kill rat` as one collapsible group with a
  summary such as "alias → 3 sends", expanding to each `.outbound`;
- group a slash command with its script output and any error, like a
  Codex cell for a command or tool call (see
  [Prior art: Codex owned transcript](SpawnOutputPane.md#prior-art-codex-owned-transcript));
- show the causation tree in a debugging view.

### Server responses

Nothing links server output to the command that prompted it, so
attributing a reply to a command is a guess. A reasonable default:

> inbound lines after an `.outbound` entry, up to the next prompt mark
> (GA or EOR) or the next `.input` entry.

This is the problem OSC 133 solves in terminals by marking prompt,
input and output regions. Worlds without GA or EOR need a timing or
pattern rule, or no grouping.

### Groups that are not contiguous

Inbound lines arrive while a cascade runs, so a group's members are
mixed with unrelated lines. A view chooses how to show them:

- **Pull members together** at the first member's position. Tidy, but it
  changes time order, which matters in combat and chat.
- **Keep time order** and mark membership: a margin bracket, a shared
  tint, or a marker on each member.
- **Collapse only consecutive runs.** The safe default.

The [display model](SpawnOutputPane.md#display-model) divides a view
into contiguous sections, so a group that is not contiguous appears as
decorations and a summary row rather than as a section.

### Groups without a clear end

A cascade can continue later, for example from a script timer. A view
either keeps the group open, like the live entry, until something ends
it, or ends it by a rule such as "the dispatcher returned and no timers
are pending".

## Choices this shape forces

1. **Routing by path.** `SpawnPath` matches how logs filter today and
   lets a reopened spawn restore entries previously routed to its path
   without depending on a descriptor object or UID. It does not decide
   which layer owns spawn identity when a path is reused.
2. **Highlights applied at arrival.** Highlights change line colors when
   the line arrives, and HTML logs record those colors, so they become
   style runs in `presented`. `text` keeps the line as received.
   Highlighting applied later is a view decoration and changes neither.
3. **Events once per entry.** Line events run once per entry, so
   `presented` and `annotations` are single values. This was decided after
   an inventory of the actions and conditions that use a spawn; see
   [Problems today](ProposedEventModel.md#problems-today). Rules can set
   options for one destination, so `omit` would need to be kept per
   destination instead of per line.
4. **Partial-line routing.** `routing.decided` records which policy
   applied, so tests can distinguish them. MUD worlds today route each
   fragment separately
   ([#62](https://github.com/jimcheng256/Atlantis/issues/62), and
   `PartialLineMatchingTests` on `main`), and none of the options
   reproduces that exactly.
5. **Memory.** `String`, the arrays and the optional annotations are
   copy-on-write. A typical inbound line costs its text, one or two style
   runs and roughly 40 bytes of fixed fields, stored once however many
   spawns receive it.

## Retention

The journal stays in memory and follows
[Retention](SessionOwnershipModel.md#retention): unlimited by default,
trimmed from the front only, and an entry is discarded only when no view
or log position still needs it. A spawn's `maxLines` limits its view,
not the journal.

A busy session might produce a few hundred thousand lines a day, at
roughly 100 to 200 bytes per line: tens of megabytes. That is acceptable
for ordinary sessions. If very long sessions need a cap, a session-wide
line limit is the simple answer; moving old entries to disk is not
planned.

Routing must stay cheap to filter. A view for a quiet spawn should not
scan every main-spawn line to find its own. Each
[projection](#projections) keeps its own list of matching sequences as
entries arrive. A route index in the journal is needed only if backfill
for a newly opened spawn, which reads `history` by route, proves slow.

## If the journal is saved

The journal stays in memory, and saving it isn't planned. If it's ever saved,
plain or styled text would lose the IDs, kinds, causes and deliveries. JSON
Lines, with one JSON object per entry, would keep them:

```json
{"type":"session","format":1,"session":"…","started":"2026-12-14T21:10:00Z"}
{"id":41,"kind":"inbound","arrival":"2026-12-14T21:14:03Z","ending":"newline","text":{"string":"Bob pages: hi"},"presented":{"string":"Bob: hi","styles":[{"start":0,"length":3,"fg":"#ffcc00"}]},"deliveries":[{"spawn":"Pages","show":true}]}
{"id":42,"kind":"input","arrival":"2026-12-14T21:14:07Z","private":true,"text":{"string":"[private]"}}
```

- **One entry per line suits a journal that only grows.** Entries that never
  change can be appended as they finish. After a crash, at most the last
  line is incomplete, and a reader can skip it.
- **Newlines in text are escaped,** so an entry is always one line of the
  file, and common tools can search it.
- **IDs are unique only within a session,** so the first line identifies the
  session and the version of the format.
- **Styles are ranges beside the text,** which keeps the text searchable.
  The format has to say what the positions count, such as UTF-8 bytes or
  UTF-16 units.

This is separate from logs, which are still written as text or HTML for
people to read.

## Prior art

Several projects keep one ordered record and serve several views from
it. None is a MUD client: Mudlet and MUSHclient copy lines into separate
windows, as Atlantis does today. The notes below come from documentation,
design issues and source excerpts found in a web search on 2026-12-03,
not a full reading.

The output pane design already covers the Codex owned transcript, the
closest match for the live entry; see
[Prior art: Codex owned transcript](SpawnOutputPane.md#prior-art-codex-owned-transcript).

### Chat clients

- **WeeChat: lines with tags, and filtered or merged views.** Each line
  carries hidden tags used only for filtering. `/filter` hides matching
  lines without deleting them, so they can be shown again, and a filter
  can target a list of buffers. Merged buffers show several buffers in one
  window, interleaving their lines with each buffer's name. This is close
  to recording routing on the entry and letting views filter on it: a gag
  that sets `omit.screen` keeps the entry, as a WeeChat filter keeps the
  line, and a merged buffer is a combined spawn view.
  [Filters and tags](https://blog.weechat.org/post/2008/03/22/Filters_tags),
  [developer guide](https://weechat.org/doc/weechat/dev/),
  [user guide](https://github.com/weechat/weechat/blob/9105c3ba1f988c2d0103318c827f5bbd7ecbadd5/doc/en/weechat_user.en.adoc).
- **matrix-rust-sdk (Element X): a store below the timeline views.**
  The event cache is a separate layer below the UI timeline, introduced
  after an earlier design put this logic in the Timeline itself. Timeline
  items are either event items, with stable IDs, or virtual items such as
  date dividers and read markers, whose identity is hard to define. Views
  update through `eyeball-im`'s `ObservableVector`, which sends
  `VectorDiff` changes such as insert and reset to each subscriber.
  Virtual items correspond to the output pane's generated rows, and
  `VectorDiff` is a model for telling each spawn view about appends and
  revisions of the live entry.
  [event cache module](https://docs.rs/matrix-sdk/0.16.1/src/matrix_sdk/event_cache/mod.rs.html),
  [timeline item](https://docs.rs/crate/matrix-sdk-ui/0.17.0/source/src/timeline/item.rs),
  [`ObservableVector`](https://docs.rs/crate/eyeball-im/0.2.4/source/src/vector.rs).
- **IRCv3 `CHATHISTORY`: a query API for history views.** History is
  selected with `BEFORE`, `AFTER` and `BETWEEN`, given a timestamp or a
  message ID. The spec discussion notes that message IDs and timestamps
  are only weakly ordered. This is close to the query a view or log runs
  against the journal, and supports ordering by `JournalSequence` while
  keeping `arrival` for display.
  [chathistory](https://ircv3.net/specs/extensions/chathistory),
  [message-ids](https://ircv3.net/specs/extensions/message-ids).

### Logs

- **systemd journal: cursors plus field matches.** An opaque cursor marks
  a position, and a consumer can continue where it stopped. Matches on
  different fields combine with AND, and matches on the same field with
  OR. This is the model for log files reading the journal: a position
  plus a filter. It also suggests treating `JournalSequence` as opaque
  outside the journal.
  [journalctl(1)](https://www.freedesktop.org/software/systemd/man/latest/journalctl).

### Terminals with structured scrollback

- **Warp: a list of blocks.** Instead of one grid of cells, Warp keeps an
  ordered list of typed blocks: a command with its output, or rich
  content. Markers sent by the shell set the block boundaries.
  [the data structure behind terminals](https://www.warp.dev/blog/the-data-structure-behind-terminals),
  [Blocks](https://docs.warp.dev/terminal/blocks).
- **OSC 133 semantic prompts.** iTerm2, Ghostty, WezTerm, Kitty, VS Code
  and Windows Terminal mark prompt, input and output regions inside an
  ordinary terminal stream.
  [Windows Terminal shell integration](https://learn.microsoft.com/en-us/windows/terminal/tutorials/shell-integration),
  [OSC 133 reference](https://terminfo-dev.pages.dev/extensions/osc-133-semantic-prompts).

Both match the output pane's typed sections and boundary markers. They
are also the closest parallel to the GA and EOR prompt mark: a signal
outside the text that a unit of output is finished, which is the
`promptMark` finalization cause.

### The approach Atlantis has today: copying lines into windows

The usual Mudlet chat window is a trigger that selects the current line,
copies it and appends it to a mini-window. Reported problems match what
a journal avoids:

- highlights applied by other triggers may be missing from the copy;
- wrapped lines are captured only up to the first line break;
- text going into mini-windows was cut off, in a bug marked fixed;
- gagging with `deleteLine()` duplicated lines in logs.

[Dune MUD chat capture window](https://dunemud.net/mudlet/chat_capture_window),
[Mudlet forum thread 7502](https://forums.mudlet.org/viewtopic.php?p=7502),
[Mudlet scripting manual](https://wiki.mudlet.org/w/Manual:Scripting),
[`deleteLine()` log duplication bug](https://bugs.qastaging.launchpad.net/bugs/1393556),
[MUSHclient chat redirector](https://mushclient.com/forum/threads/12855.html).

### What this suggests

1. **View updates.** Change messages in the style of
   `ObservableVector`/`VectorDiff` suit notifying each spawn view of
   appends and of the live entry's revisions.
2. **Queries.** IRCv3 `BEFORE`/`AFTER`/`BETWEEN` and journald cursors
   suggest a small query API: a range of sequences, filtered by route,
   with consumers holding opaque positions. See
   [Reading the journal](#reading-the-journal).
3. **Routing as tags.** WeeChat shows that hiding lines with filters,
   without removing them, works well in practice.
