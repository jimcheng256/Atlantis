# Proposed journal entry model (draft)

Status: draft for discussion. Nothing in the app adopts this model.

This sketches a journal entry for the session-owned journal described in
[SessionOwnershipModel.md](SessionOwnershipModel.md#candidate-extension-a-session-journal-with-spawn-views).
It reuses the text and style storage from the
[output pane journal](SpawnOutputPane.md#journal) and adds what a session
journal needs: identity, kind, routing and completion. Field names are
placeholders. Where the design notes leave a question open, this document
names the question rather than settling it.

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
    var text: JournalText
    var annotations: LineAnnotations? // nil for most lines

    // Routing recorded when the line arrives
    var routing: Routing
}

enum Kind: UInt8, Sendable {
    case inbound, localEcho, status, console, scriptOutput
}

enum Completion: Sendable {
    case live
    case final(FinalizationCause, at: Date)
}

enum FinalizationCause: UInt8, Sendable {
    case newline, promptMark /* GA or EOR */, dataAfterPrompt,
         inputSent, disconnected, sessionClosed, timeout
}
```

`arrival` is the time of the first fragment. Today `RDAnsiFilter` sets
`RDTimeStamp` once per delivered fragment; see
[Current line intake](SessionOwnershipModel.md#current-line-intake).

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

## Invariants

- Only the last entry may be `.live`. Every earlier entry is `.final` and
  never changes.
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
- retrospective highlights and other decorations;
- scroll anchors, selection and search matches;
- each view's start position and `maxLines` limit;
- each log's read position and filter.

## Choices this shape forces

1. **Routing by path.** `SpawnPath` matches how logs filter today and
   lets a reopened spawn restore entries previously routed to its path
   without depending on a descriptor object or UID. It does not decide
   which layer owns spawn identity when a path is reused.
2. **Highlights applied at arrival.** Highlights change line colors when
   the line arrives, and HTML logs record those colors, so they become
   style runs. Highlighting applied later is a view decoration, which
   keeps logs faithful to what arrived.
3. **Events per entry or per delivery.** This shape assumes line events
   run once per entry, so `annotations` is a single value. Keeping
   per-delivery events would need per-route results, such as
   `[SpawnPath: LineAnnotations]`. Decide after inventorying conditions
   and actions that read the spawn path or active state.
4. **Partial-line routing.** `routing.decided` records which policy
   applied, so replays and tests can distinguish them. MUD worlds today
   route each fragment separately
   ([#62](https://github.com/jimcheng256/Atlantis/issues/62), and
   `PartialLineMatchingTests` on `main`), and none of the options reproduces that
   exactly. Optional fragment boundaries could be kept for replay and
   diagnosis but should not carry behavior.
5. **Memory.** `String`, the arrays and the optional annotations are
   copy-on-write. A typical inbound line costs its text, one or two style
   runs and roughly 40 bytes of fixed fields, stored once however many
   spawns receive it.
