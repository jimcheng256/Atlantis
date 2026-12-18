# Session prototype plan

This plan describes a standalone prototype of how a session could handle
incoming text: finishing lines, running rules on them, recording the
result, and showing it in spawns and logs. It's a thin slice through two
proposals that share types, the
[event model](../../Documentation/ProposedEventModel.md) and the
[journal entry model](../../Documentation/ProposedJournalModel.md). A coding
agent should follow the stages in order.

The prototype is a proof of concept. It answers one question: can the rule
engine and the journal be built as separate parts that share only a few
types, and does that still handle the awkward cases without exceptions to
the design? The awkward cases are:

1. A line hidden in one spawn and shown in another.
2. A line rewritten by one rule and read by a later one.
3. A rule that writes a new line to another spawn.
4. A prompt with no ending, and a line split between reads.
5. Several lines that belong together, with unrelated lines in between.
6. A local command and its output, recorded but left out of the log.

It explores future work. The result should do a similar job to Atlantis's
current event system, without matching it one for one. Don't add a special
case only to reproduce current behavior; record the difference instead.

It is not production code and has no user interface beyond a command-line
runner. It does not change the Atlantis app.

## Resuming work

Read this section first when picking up the prototype in a new session.

1. **Next step.** Every stage is done. The user reviews the
   [findings](#findings) and the [proposed edits](#proposed-edits-to-the-drafts)
   to the two drafts, which haven't been made.
2. **Toolchain.** Swift Testing does not load under the Command Line
   Tools. Export the full Xcode directory first:

   ```sh
   export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
   cd Prototypes/SessionSpike
   ```

3. **Verification for each stage.**
   - Check warnings with a clean build in a fresh scratch directory:
     `swift build --build-tests --scratch-path /path/to/scratch/clean-build
     --explicit-target-dependency-import-check error`.
   - Run `swift test` and confirm the summary line,
     `Test run with N tests in M suites passed`. A run that stops partway
     can exit 0.
   - Check that the tests can fail. Introduce deliberate bugs one at a
     time, confirm each run executed every test, then restore the code.
4. **Working with the user.**
   - Commit locally only. Do not push or open a pull request unless asked.
   - Record at the end of each stage: what was built, the findings, the
     departures from this plan, and the open items. Stop for the user only
     if a major question is open.
   - Leave AI attribution out of commits, as
     [AGENTS.md](../../AGENTS.md) requires.

## Status as of 2026-12-14

| Stage | Status | Verification |
| --- | --- | --- |
| 0. Scaffold and shared types | Done | 9 tests; clean build without warnings; 6 deliberate bugs caught |
| 1. One line through every part | Done | 24 tests; clean build without warnings; 12 deliberate bugs caught |
| 2. Unfinished lines and prompts | Done | 55 tests; clean build without warnings; 21 deliberate bugs caught |
| 3. Rules, variables and destinations | Done | 91 tests; clean build without warnings; 27 deliberate bugs caught |
| 4. Commands, local entries and readers | Done | 115 tests; clean build without warnings; 23 deliberate bugs caught |
| 5. Scenario runner | Done | 123 tests and 5 scenario files; clean build without warnings; 12 deliberate bugs caught |
| 6. Second engine and blocks | Done | 133 tests; clean build without warnings; 9 deliberate bugs caught |
| 7. Findings | Done; proposed edits await review | 134 tests; clean build without warnings |

The agent updates this table at the end of each stage.

## Findings

**Yes, the rule engine and the journal can be built as separate parts.** All six
awkward cases pass, from bytes to spawn text, without exceptions to the design.
Neither part imports the other, and the build fails if one tries to. 134 tests
and 5 scenario files cover the behavior rules.

### Can they be built separately from here?

Yes. They share only what's in `SessionTypes`:

| Shared | Used by |
| --- | --- |
| Styled text, IDs, spawn paths, endings, received lines, deliveries | Both |
| `Pattern` and its template parser | The engine, spawn patterns and the prompt check. Not the journal |
| `Conditions`, plans, commands, notices and the engine protocol | The engine and the session. Not the journal |

The journal needs only the first row. An engine that works differently, running
once for each spawn, fitted the same types with no changes.

### Which shared types changed after stage 1?

- **Plans gained notices.** An engine can't know what was already reported on
  this connection, so it returns each problem with a key, and the session
  decides whether to show it.
- **The engine protocol gained a trace type,** which each engine chooses and the
  session never reads.
- **A template says whether it matches the whole line or part of it.** Both are
  needed, and guessing was ambiguous.

`StyledText`, the line types and `Delivery` didn't change. `Pattern` was added
to the plan's list in stage 1.

### How did the trial rule work out?

S6, showing unfinished text last in the main spawn, worked, and so did the
setting to hide it. With the setting on or off, the journal, rules and logs were
identical. The drafts can adopt it. Whether a line that flashes and disappears
is annoying in practice can only be judged on screen.

### Does keeping unfinished text out of the journal hold up?

Yes. The live entry isn't needed, nor are `revision`, `Completion` and joining
an interrupted line. The cost is the known one: a status message that arrives in
the middle of a line is recorded first, with a later time.

### What was wrong or missing in the plan

- **A line's time (L8) was changed.** Counting a style or carriage return that
  arrives after a newline gave the next line the time of the one before. The
  time now starts with the first character. The user confirmed this change.
- **Echo has to be recorded with each send,** not applied by each view, or a
  reopened spawn differs from the one that was closed.
- **The journal doesn't show a disconnection between two lines.** Each entry
  needs its connection number.
- **A rule can answer a prompt before the user does.** When the user replies,
  the partial line closes first and its rules send before the reply.
- **A password that starts with `/` would run as a local command.**
- **Output from a private command is hidden completely,** which is safe but
  hides useful messages.

### The first increment in Atlantis

Nothing is scheduled. If this goes ahead, the first step stays the one in the
event model: tests that record today's order of events, logs and display. The
first code after that should be the **journal, recording what the current engine
decides**. It depends on the smallest set of types, works with an engine that
edits text per spawn, and changes nothing the user sees. The new engine comes
later, with the new major version.

### What remains unproven

- **Order in the app.** The prototype is synchronous, with one entry point for
  each kind of input. Atlantis's scripts and actions can act in the middle of a
  line.
- **Real text.** All text was made up. Telnet, MCP and other encodings were out
  of scope.
- **Scripts.** Swift functions stood in for JavaScript, without a time limit.
- **Speed at scale.** 50,000 lines with two rules and one pattern took 2.4 s in a
  release build, about 0.05 ms a line, and time grew in line with input. It was
  measured once, on one machine. An early version took 117 s because it copied
  every spawn's history for each line (ec7eced). Keeping the journal in
  value types makes that mistake easy, and tests didn't reveal it.
- **Memory.** Traces are kept for every event. An app should keep them only
  while a test panel is open.
- **Activity options** are recorded with each delivery, but nothing reads them.
- **The editor,** and whether the rules are easy to write.

### Proposed edits to the drafts

For the user to review. None has been made.

**[Event model](../../Documentation/ProposedEventModel.md)**

1. Add `notices` to `LinePlan` and `EventPlan`, and make the trace a type that
   the engine chooses.
2. Say that a pattern matches either the whole line or part of it, and that a
   placeholder in the second kind stands for text without spaces.
3. Define a line's time as when its first character started to arrive. A style or
   carriage return before it doesn't count.
4. Say that a capture that took part in no text is empty, and only variables can
   be unset.
5. Say that reading a session variable that isn't in the list is an error in the
   rule, as setting one is.
6. Add an open question: should rules on a partial line run before or after the
   reply that closed it is sent?
7. Under password prompts, add that a line typed while echo is off should go to
   the server even if it starts with `/`.

**[Journal entry model](../../Documentation/ProposedJournalModel.md)**

1. Adopt the three changes it lists as proposed by the event model. Journal
   entries are immutable: once written, an entry never changes. Remove the
   live entry, `revision`, `Completion` and the invariants about them. The
   unfinished line doesn't go away, though. The session holds the current
   unfinished line, if there is one, with its text, styles and arrival time.
   It lets other code read that line and be notified when it starts, changes,
   or ends. It always ends by becoming a journal entry, closed by a newline, a
   prompt, sent input or a disconnection. Views, prompt checks and scripts use
   this instead of the journal. The exact API is left open.
2. Keep `connection`, and say that readers which group lines need it.
3. Measure style runs in UTF-8 bytes instead of grapheme clusters. Joining a
   letter and a combining mark changes the number of clusters.
4. Split `input` into typed lines and local commands, and `outbound` into typed
   and automatic sends, since each has its own log setting.
5. Record local echo as a delivery to the main spawn with `show` on or off,
   instead of calling it a view rule. Deliver input there even when it isn't
   shown, so that the spawn's own log can include it.
6. Say that everything a private command prints is marked private too, until
   a command can mark output as safe. Marking an entry private doesn't remove
   its text. Views, rules and other code still see it, and logs can
   optionally leave it out or redact it. This differs from the prototype,
   which replaces the text with `[private]` in the journal entry itself.
   Typed passwords are probably handled the same way, but they shouldn't be
   kept in plain text any longer than necessary. How to do that is left to
   the implementation.

## Scope

In scope:

- Decoding incoming bytes as UTF-8, and basic SGR styles, enough to prove
  that split characters and escape sequences never reach a line or the
  screen.
- Finishing lines, and the prompt check.
- A rule engine with a small set of triggers, guards, edits and commands.
- An in-memory journal with filtered readers, covering server lines, typed
  input, sends, local commands, status messages and written text.
- Spawns and logs as readers that produce plain text for tests.
- A command-line runner for scenarios stored as files.

Out of scope:

- The Atlantis app, its tests, Lemuria, and any AppKit or SwiftUI code.
- The rule editor, the test panel, and converting saved events.
- Running the current event engine. Comparing against it needs the hosted
  suite; see
  [Testing both engines](../../Documentation/ProposedEventModel.md#testing-both-engines).
- Running JavaScript. Functions written in Swift stand in for script
  functions (V10) and script prompt checks (P3), without a time limit.
- Other uses of scripts, external tools, aliases, hotkeys and toolbar items.
- Networking, telnet negotiation, MCP, and encodings other than UTF-8. GA
  and EOR reach the prototype as a mark in its input.
- Saving the journal to disk, and limits on scrollback. The journal draft
  describes a
  [possible format](../../Documentation/ProposedJournalModel.md#if-the-journal-is-saved).
- Deciding what is sensitive, such as detecting a password prompt. Tests
  and scenarios mark input as sensitive, and the prototype checks that its
  text is never recorded.
- A chain of rules that trigger each other, and its limit. No command in
  the prototype raises an event.

## Project layout

Build the prototype as a Swift package in `Prototypes/SessionSpike/`. It is
not referenced by `Atlantis.xcodeproj` and does not link Atlantis or
Lemuria.

```text
Prototypes/SessionSpike/
  Package.swift
  Sources/
    SessionTypes/     Shared types only
    LineIntake/       Bytes to finished lines, and the prompt check
    RuleEngine/       Rules, conditions, variables and plans
    SessionJournal/   Entries, filters, cursors and readers
    SessionCore/      The session, which connects the other parts
    PerSpawnEngine/   Experiment: a second engine (stage 6)
    JournalBlocks/    Experiment: lines grouped into blocks (stage 6)
    SessionScenarios/ The scenario format and its runner (stage 5)
    SessionSpike/     Executable: prints a scenario's result (stage 5)
  Tests/
    SessionTypesTests/
    LineIntakeTests/
    RuleEngineTests/
    SessionJournalTests/
    SessionCoreTests/
    SessionScenariosTests/
    ExperimentTests/
  Scenarios/          Scenario files (stage 5)
  README.md           How to build, run and test the prototype (stage 0)
  SessionPrototypePlan.md
```

Package settings:

- `swift-tools-version` 6.0 or later, `platforms: [.macOS(.v13)]`, and the
  Swift 6 language mode.
- Foundation only. No target imports AppKit or SwiftUI.
- `LineIntake`, `RuleEngine` and `SessionJournal` each depend on
  `SessionTypes` and on nothing else in the package. Only `SessionCore`
  depends on all of them. The compiler then enforces the separation that
  the prototype is testing, given
  `--explicit-target-dependency-import-check error`.

## Behavior specification

Tests cite these IDs in their names or comments. A rule marked *trial*
settles a question that the drafts leave open, so the findings must say
how well it worked.

### Finishing lines

- **L1.** A newline finishes a line. Carriage returns are removed.
- **L2.** Text without an ending is unfinished. It isn't in the journal and
  rules don't see it.
- **L3.** An incomplete UTF-8 character or escape sequence at the end of a
  read is held back until it's complete. It's never shown, checked as a
  prompt or recorded as text.
- **L4.** Styles that are still on at the end of a line or a read carry
  over to the next text.
- **L5.** However the same bytes are divided into reads, the finished lines
  are the same. The prompt check is off for this rule.
- **L6.** Disconnecting finishes unfinished text as `disconnected`. Bytes
  held back under L3 are dropped, and the drop is reported as a status
  entry.
- **L7.** There is no world type. Only the input and the prompt check decide
  how text is finished.
- **L8.** A line's time is when the first byte of its first character
  arrived, however the line ends and even if that byte was held back under
  L3. A carriage return, a style, or a newline dropped under P6 doesn't count.
  A blank line has the time of its newline. IDs follow the order in which lines finish, so a line's
  time can be earlier than that of the entry before it.

### Prompts

- **P1.** A GA or EOR mark finishes unfinished text as a prompt. A mark
  with no unfinished text does nothing.
- **P2.** Input from the user that is sent to the server finishes
  unfinished text as it is, with the ending `inputSent`. It gets its own
  entry, before the entry for the input, and the two are never joined. A local
  command that sends nothing doesn't, and neither does an automatic send.
- **P3.** The prompt check runs once at the end of each read that leaves
  unfinished text. It takes the text, up to 20 recent finished lines, and
  whether a GA or EOR has been seen. It returns whether to wait or close,
  and keeps nothing between calls.
- **P4.** A prompt pattern has to match all of the unfinished text, apart
  from trailing spaces. A world has no check, a pattern or a function.
- **P5.** After the first GA or EOR on a connection, a pattern isn't used.
  A function still is, and is told. A new connection starts again.
- **P6.** If the first character received after a prompt or an `inputSent`
  line is a newline, it's dropped. Only one is dropped.
- **P7.** There is no timeout.
- **P8.** A function that fails counts as waiting. The failure is reported
  once per connection as a status message.

### Rules

- **R1.** Each enabled rule is considered once per event, in list order.
- **R2.** A rule matches the received line unless it names a variable. What
  earlier rules did to the presented line doesn't change a match.
- **R3.** Captures are visible only within their rule.
- **R4.** The engine reads nothing but its arguments. Equal arguments give
  an equal plan and equal state.
- **R5.** A rule's cooldown starts when it runs, not when it matches and is
  stopped by a guard.
- **R6.** Every rule appears in the trace with its outcome: ran, or the
  first reason it didn't. For a rule that ran, the trace lists each step
  with the text it read and the text it produced.
- **R7.** Rules choose any of three kinds of text: lines (`newline`),
  prompts (`prompt`) and partial lines (`inputSent` or `disconnected`). A
  new rule starts with lines only. A partial line is never treated as a
  prompt or a complete line.

### Variables

- **V1.** A variable lasts for the event unless the rule chooses the
  session. It starts unset for each event.
- **V2.** A condition that reads an unset variable doesn't match, and the
  trace gives the reason. A step that reads one stops the rule there. Steps
  that already ran keep their effect, and later rules still run. A condition
  can also ask whether a variable is set or not set.
- **V11.** When a step stops its rule, under V2 or V10, the session shows an
  error line in the main spawn. It names the rule, the step and the variable
  or function, and appears once per connection for each rule and variable or
  function. The trace shows every time. The error line is a status entry, so
  rules don't run on it (K6).
- **V3.** A change is visible to later steps in the same rule and to the
  rules after it.
- **V4.** Text keeps its styles when stored, matched and written.
- **V5.** Setting a session variable that wasn't declared is an error in
  the rule list, found before any line is processed.
- **V6.** A value is always text. A semicolon or newline in one doesn't
  create a second command or a second line.

- **V7.** A rule can set a variable to the line, or to another variable,
  with every match of a pattern replaced. It makes one pass from left to
  right over matches that don't overlap, and never searches its own
  replacements. Empty matches are skipped. With no matches, the result is
  the unchanged text.
- **V8.** In V7, captures belong to the match being replaced. Unmatched text
  keeps its styles, and fixed text in the replacement takes the style at the
  start of the match.
- **V9.** A variable holds a copy. It keeps the colors its text had when it
  was set, and nothing done later to the source or the output changes it.
- **V10.** A function can be a step. It takes text and returns text or an
  error. An error stops the rest of that rule, and the trace gives the
  reason. Steps that already ran keep their effect. The trace shows
  which steps ran and which didn't.

### Edits and destinations

- **D1.** Destinations start as the spawns whose patterns match the
  received line, in configuration order, or the main spawn if none match.
- **D2.** Adding a destination that's already listed changes nothing.
- **D3.** Show, log and activity options can be set for one destination or
  all of them.
- **D4.** Gagging a line turns off show and leaves log alone, as it does
  today. Removing a destination turns off everything for that spawn.
- **D5.** What a line shows is an output separate from the received line. A
  rule writes all of it, from captures, variables and fixed text. Rules
  can't edit part of it in place.
- **D6.** The last write to the output wins. If it discards an earlier write
  that differed from the received line, the trace warns, naming both rules,
  and the session reports each pair of rules once as a status message.
- **D7.** A highlight is a step that reads the received line or a variable
  and produces the same text with different colors. The result goes to a
  variable or to the output, where D6 applies. It never changes its source.
  With no matches, the result is the unchanged text.

### The journal

- **J1.** Entries never change once added.
- **J2.** IDs increase by one and are never reused within a session.
- **J3.** An entry holds its received text, its presented text if that
  differs, its deliveries, its ending, its arrival time, and the entry that
  caused it, if any.
- **J4.** A line hidden everywhere is still recorded.
- **J5.** A reader that starts from a position gets everything after it
  that matches its filter, once and in order, and then new entries.
- **J6.** A reader that skipped entries can tell how far it has read, so it
  never rescans them.
- **J7.** Reading never runs rules or commands.

### Kinds and logs

These follow
[What is recorded, shown and logged](../../Documentation/ProposedJournalModel.md#what-is-recorded-shown-and-logged).

- **K1.** Server lines, typed input, sends, local commands, status messages
  and text written by rules are all recorded, each with its kind, whether or
  not a log includes them.
- **K2.** A local command is recorded even if it prints nothing. Each entry
  it produces names it as the cause.
- **K3.** A typed line that is sent is recorded as input and as a send that
  names it as the cause. With local echo on, a spawn or log shows it once.
- **K4.** Each log has its own setting for each kind of entry. The starting
  values approximate what Atlantis does today:

  | Setting | Starts as |
  | --- | --- |
  | Server lines | On |
  | Typed lines that are sent | Follows local echo. Can also be on or off |
  | Automatic sends, such as a rule's | Off |
  | Local commands | Off |
  | Command output and status messages | Off |
  | Text written by rules | Off |

- **K5.** Each setting works independently of the others. Changing one
  applies to entries recorded from then on. It doesn't change what the log
  has already written, the journal, spawns or other logs. A new log can
  instead start from an earlier position and apply its settings to the
  entries from there.
- **K6.** Rules don't run on local entries of any kind.
- **K7.** The text of sensitive input is replaced with `[private]` before
  it's recorded, and the entry keeps its time. This applies to local
  commands as well as sends. The original never appears in the journal, a
  spawn, a log or the trace. The server still receives what is sent.
- **K9.** Each log writes either the received or the presented text. It
  starts with the received text. The entry holds both under one ID, and the
  choice doesn't change it.
- **K8.** Input is recorded when it's submitted, not while it's typed.
  Prototype errors go to standard error, not the journal.

### The session

- **S1.** For each finished line, the order is: choose destinations, run
  the rules, record the entry, update spawns and logs, then run commands.
- **S2.** Commands run in the order the rules returned them, and all of
  them finish before the next line is processed.
- **S3.** Text a rule writes to a spawn is a new entry caused by the line.
  Rules don't run on it.
- **S4.** A send is recorded as an entry caused by the line.
- **S5.** A status message doesn't finish unfinished text. It's recorded
  at once, so it comes before the line being received, which can have an
  earlier time (L8).
- **S6.** Unfinished text shows in the main spawn after everything else,
  and is replaced or removed when the line is finished. A setting can hide
  it until then. The setting starts as shown, and changes nothing but the
  main spawn. *Trial.*
- **S7.** A world log always writes a finished line once, whatever its
  destinations are and even if it has none. A spawn's log writes it if that
  destination has logging on. No rule can keep a line out of a world log,
  though a log can leave out a kind of entry (K4).

## Architecture

These are starting points. Change them when a stage shows a better shape,
and record why.

```swift
// SessionTypes
struct LineID: Hashable, Comparable, Sendable { let rawValue: UInt64 }
struct SpawnPath: Hashable, Sendable { let rawValue: String }
enum Ending: Sendable { case newline, prompt, inputSent, disconnected }

struct ReceivedLine: Sendable {
    let id: LineID
    let arrival: Date              // when its first text arrived
    let text: StyledText
    let ending: Ending
}

struct Delivery: Equatable, Sendable {
    var spawn: SpawnPath
    var text: StyledText?          // nil means the line's presented text
    var options: DeliveryOptions   // show, log, activity
}

// LineIntake
struct FinishedText { let text: StyledText; let arrival: Date; let ending: Ending }

struct LineAssembler {
    mutating func receive(_ input: IntakeInput, at: Date) -> [FinishedText]
    var unfinished: StyledText { get }
}
enum IntakeInput { case bytes(Data), promptMark, inputSent, disconnected }

protocol PromptChecking: Sendable {
    func check(_ candidate: PromptCandidate) throws -> Pending
}
struct PromptCandidate: Sendable {
    let text: StyledText
    let recent: [ReceivedLine]
    let sawPromptMark: Bool
}
enum Pending { case wait, closeAsPrompt }

// SessionTypes, used by RuleEngine and SessionCore
protocol SessionEventEngine {
    associatedtype State: Sendable
    func process(_ line: ReceivedLine, destinations: [SpawnPath],
                 context: Conditions, state: inout State) -> LinePlan
    func handle(_ event: SessionEvent, context: Conditions,
                state: inout State) -> EventPlan
}
```

- **`Conditions`** holds the time, focused spawn, whether the app is
  active, idle time and connection state. The scenario or test supplies
  them. Nothing in the package calls `Date()` outside the runner.
- **`RuleState`**, the new engine's `State`, holds session variables and
  when each rule last ran.
- **`Command`** covers a send, writing to a spawn, and a notification. The
  session records sends and writes. A recorder that tests can inspect
  stands in for notifications.
- **Local commands** are stand-ins: one that prints two status lines, one
  that prints nothing, and one that fails with a message. The prototype
  doesn't parse Atlantis's real commands.
- **The session is synchronous** and has one entry point for each kind of
  input. Tests then need no waiting.
- **The ID is assigned by the session** just before it calls the engine,
  from the journal's next position.

## Stages

Each stage ends with:

- A clean build without warnings and a passing `swift test`.
- A review of the stage's changes, with the problems it finds fixed.
- Two local commits: the code, tests, plan changes and status table, then
  the stage's entry in [Stage notes](#stage-notes), which cites the first
  commit's hash. Keep both within `Prototypes/SessionSpike/`.

### 0. Scaffold and shared types

Create the package, its targets, `.gitignore` and the README. Write
`SessionTypes`, including `StyledText` with slicing and joining that
keep styles correct.

Exit: every target builds with the dependencies described above, and
`StyledText` tests cover empty text, emoji and combining characters, and
slices at style boundaries.

### 1. One line through every part

Connect the parts with as little as possible in each: complete lines only,
spawn patterns, one highlight rule, the journal, and two spawns and a world
log that read from it. Cover L1, D1, R1, R2, J1 to J4, and the order in S1.

Exit: a test sends bytes to the session and checks the text of both spawns,
the log and the journal entry. The shared types are reviewed with the user
before more is built on them.

### 2. Unfinished lines and prompts

Add held-back characters and escape sequences, unfinished text, the prompt
check, and every ending. Cover L2 to L8, P1 to P8, S5 and S6, including:

- The same bytes divided at every possible position (L5).
- A prompt answered by the user, with the reply starting with and without
  a newline.
- Text that arrives after a partial line was closed by input. It starts a new
  line and isn't joined to the partial one.
- An automatic send, a status message and a local command while text is
  unfinished.
- The time of a line split between reads, one whose first character was
  split, a prompt, and a partial line closed by a reply much later.
- A status message during unfinished text, checking both the order of IDs
  and the times.
- A prompt check that accepts a line split by the network. Record what the
  user sees and what rules run on.
- A function for a made-up game with several prompts: a status prompt whose
  fields change in combat, a pager, and a menu whose `> ` counts as a
  prompt only after a menu was shown. The same `> ` elsewhere waits.
- The same session with no check and with a pattern, to compare what closes
  as a prompt and what closes as a partial line.
- A function that fails, and one used after a GA.
- A gag on a line whose first half was already showing, and the same line
  with unfinished text hidden, where none of it ever shows.
- The same session with unfinished text shown and hidden. The journal, rules
  and logs are identical. Include a prompt that nothing recognizes, which
  stays hidden until the reply.

Exit: the intake and prompt tests pass, and the stage notes say whether
keeping unfinished text out of the journal caused any problem.

### 3. Rules, variables and destinations

Add patterns with named captures, guards, cooldowns, event and session
variables, edits, destination changes, and the trace. Add one event without
a line, a timer tick. Cover R3 to R7, V1 to V11 and D2 to D7, including:

- A line gagged in one of two spawns.
- The "Clean up pages" and "Urgent pages" example from the event model, and
  the same rules on the next line, where the first doesn't match.
- The same text finished with each ending, against rules for lines, prompts
  and partial lines. Each rule runs only for its own kind.
- Two rules that write the output for the same line, as two templates, two
  highlights and one of each in both orders. The last wins, every time is in
  the trace, and the status message appears once.
- A first write that leaves the line unchanged, which causes no warning.
- Two highlights combined through a variable, where either one or neither
  matches.
- A capture from the received line used after another rule's highlight, which
  doesn't carry the highlight.
- Every match replaced: none, one and several; next to each other; a
  replacement that contains the pattern; a pattern that can match nothing;
  styles that change inside a match; and emoji and combining characters.
- A chain in one rule: two replacements and a function, each reading the
  variable before it, then showing the result. Check the text after every
  step in the trace.
- The same chain with a function that fails in the middle.
- An unset variable read by a condition, which causes no error, and by a
  first and a middle step, which stop the rule. Check which effects remain,
  that the next rule still runs, and that the error appears once over several
  lines and again after reconnecting.
- Conditions for a variable being set and not set.
- Two rules that each change a different word, done by passing a variable
  from the first to the second.
- The same inputs run twice on copies of the state (R4).

Exit: awkward cases 1 and 2 pass from bytes to spawn text.

### 4. Commands, local entries and readers

Add sends, writes to a spawn, notifications, status entries, input entries,
local commands, log settings, and readers that start from a position. Cover
S2 to S4, S7, J5 to J7 and K1 to K9, including:

- A rule that writes to a spawn whose rules would match the new text.
- A spawn opened late that fills in from the journal.
- A value containing `;` and a newline in a send (V6).
- The order of entries when a rule sends, writes and notifies.
- One session with every kind of entry, read by a log with the starting
  settings, with local echo on and off.
- The same session with each log setting switched on and off by itself, so
  that only that kind of line appears or disappears.
- A setting changed partway through a session, and two logs with different
  settings open at once.
- A rewritten line and a highlighted line, read by one log set to received
  text and one set to presented text.
- A line gagged everywhere, one with logging off for one spawn, and one with
  logging off for every spawn. The world log writes each of them once, and a
  spawn's log follows its own option.
- A local command that prints, one that prints nothing and one that fails.
- A rule whose pattern matches a status message, a typed line and a rule's
  own text, which must not run on any of them.
- A sensitive local command and a sensitive typed line, searching the
  journal, spawns, logs and trace for the original text. Where that kind of
  entry is shown or logged, it appears as its time and `[private]`.
- A spawn closed and reopened, which shows its status messages again in the
  same order.

Exit: awkward cases 3, 4 and 6 pass, and a test rebuilds a spawn's text from
the journal and gets what the live spawn shows.

### 5. Scenario runner

Define a JSON scenario: spawn patterns, rules, conditions, log settings, a list
of inputs with times, and the expected text of each spawn, the logs and the
commands. Inputs include typed lines and local commands. A scenario can
give a prompt pattern or name one of the built-in prompt functions.
Text is given as strings with escapes, divided into reads. Add the
executable, which runs a scenario and prints the result:

```sh
swift run SessionSpike Scenarios/pages.json
swift run SessionSpike Scenarios/pages.json --trace
```

`--trace` prints each rule's steps in order, which serves as a text version
of the step-by-step tester.

The format should let a hosted Atlantis test read the same file later, with
its events in the current format beside the new rules. Don't build that
part.

Exit: each awkward case except the fifth has a scenario file that the tests
also run, and changing an expected value makes its test fail.

### 6. Second engine and blocks

Two small experiments test whether the shared types are general enough:

- **A second engine** that conforms to `SessionEventEngine` and runs once
  per destination, giving each spawn different text, as the current engine
  does. The journal, spawns and logs should need no changes.
- **A block reader** that reads finished entries and groups a `WHO` list by
  its first and last lines, skipping a chat line in the middle. It holds
  entry IDs and never changes the journal. Rebuilding it gives the same
  blocks.

Exit: awkward case 5 passes. If either experiment needed a change to
`SessionTypes` or `SessionJournal`, the stage notes say what and why.

### 7. Findings

Add a Findings section near the top of this plan that answers:

- Can the engine and the journal be built separately from here? If not,
  what is still shared?
- Which shared types changed after stage 1, and why?
- How did each *trial* rule work out, and which should the drafts adopt?
- Does keeping unfinished text out of the journal hold up, or is the
  journal draft's live entry needed?
- What would the first increment in Atlantis be, and what remains
  unproven?

Then propose matching edits to the two drafts for the user to review.

## Instructions for the coding agent

- Start the next stage only when the last one is committed and no major
  question is open.
- Work on a `session-spike` branch. Do not modify the Atlantis app target,
  its tests, or the Lemuria checkout.
- Write each stage's tests before its implementation.
- Keep the dependency rule in [Project layout](#project-layout). If a part
  needs something from another, change `SessionTypes` or the session, and
  record it. That is the main evidence this prototype collects.
- Write idiomatic Swift: value types, enums with associated values, and
  typed errors. Do not force unwrap outside tests.
- Don't reproduce defects in the current event engine. If a rule here looks
  wrong, record it and ask before changing it.
- Use made-up game text in tests and scenarios, not text from the user's
  logs or worlds.
- In the stage notes, record what a later session would otherwise have to
  rediscover: surprises and how they were checked, problems found in
  review, departures from this plan, and open items. Keep entries brief,
  and say whether each finding was verified.

## Stage notes

### Stage 0 (b2fc10b)

- **Style runs are measured in UTF-8 bytes, not characters.** The journal
  draft counts grapheme clusters. Joining `e` and a combining accent from two
  reads or two styles turns two clusters into one, so cluster counts would
  have to be recalculated on every join. Verified by a test.
- **`StyledText` compares bytes.** Swift's `String` says a precomposed and a
  decomposed `é` are equal, though their lengths differ. Verified.
- **The build option is needed to enforce the dependency rule.** A plain
  `swift build` accepted an undeclared import once the other module had been
  built. Verified by adding one.
- **Departures.** Added a `SessionTypesTests` target, which the layout had
  left out. An engine's trace isn't in the shared types yet, because the
  session has no use for it.

### Stage 1 (c9a9276)

- **Patterns are a shared type.** Spawn patterns, prompt checks and rule
  conditions all match text the same way, so `Pattern` and its template
  parser are in `SessionTypes`. The plan hadn't listed them.
- **A template matches the whole text and a regular expression searches it.**
  A regular expression's dot and dollar sign treat U+2028, U+0085 and a final
  newline specially, so templates compile to `\A`, `\z` and a dot that
  matches everything. Verified by tests.
- **A match can't split a character.** A regular expression can otherwise
  match the `e` in a decomposed `é`, or one person in a joined emoji. Such
  matches are ignored. Verified.
- **A precomposed and a decomposed letter still don't match each other.** A
  pattern typed in Atlantis could miss text that a server sends in the other
  form. Not handled here.
- **The shared types haven't been reviewed with the user.** On 2026-12-14
  they asked for the work to continue without stopping at each stage. The
  types to look at are in `Sources/SessionTypes`.

### Stage 2 (d35a6ba)

- **Keeping unfinished text out of the journal caused no problem.** The
  session holds it, and an entry never changes. The only cost seen is the
  expected one: a status message that arrives in the middle of a line has a
  lower ID and a later time. Verified.
- **L8 was changed, and the user confirmed it.** It said a line's time is
  when its first *byte* arrived. Games often send a style reset after a
  newline, and some end lines with `\n\r`. Counting those bytes gave the next
  line, even ten minutes later, the time of the line before it. The time is
  now when the first *character* started to arrive, which matches the comment
  on `ReceivedLine.arrival`. Verified by a test.
- **Decoding one byte at a time makes L5 true by construction.** Tests still
  divide one input at every pair of positions, and compare invalid bytes with
  Swift's own decoder.
- **A newline ends a broken escape sequence.** Otherwise an unfinished window
  title would hide every line after it. A title with neither an end nor a
  newline is still held without limit.
- **A prompt check that accepts half a line does lasting damage.** The user
  sees two lines and a rule for the whole line never runs. Verified. Text that
  ends in half a character is certainly not complete, but the check still runs
  on the text before it, as P3 says. Waiting in that case would be safer.
- **Rules on a partial line can send before the user's reply.** The partial
  line closes first (P2), and its commands finish before the reply is sent
  (S2). A rule that answers a login prompt would get in ahead of what the user
  typed. Verified by a test added in ec7eced.
- **Interpretations.** Recent lines for the prompt check are cleared by a new
  connection, like the prompt mark. A mark and the bytes before it in one read
  are handled before the check runs.
- **Departure.** Entry kinds, status messages, input and local commands were
  added here, because this stage's tests need them. Stage 4 still covers logs
  and display.

### Stage 3 (f92e25a)

- **Awkward cases 1 and 2 pass from bytes to spawn text,** with no exception
  to the design.
- **Plans needed a list of notices.** The engine can't know what was already
  reported on this connection without keeping state that isn't its own, so it
  returns a notice every time, with a key and a scope, and the session shows
  each key once per connection (V11) or per session (D6). The prompt check's
  failure (P8) uses the same path. This is a shared type added after stage 1.
- **The trace is opaque to the session.** The engine protocol has a `Trace`
  type of its own choosing, which the session keeps and passes on unread. The
  details of rules and steps stay out of the shared types.
- **A template needs to say whether it matches the whole line or part of it.**
  `{who} pages: {message}` has to match the whole line, or `{message}` would
  end after one letter. "Every `{word}`" has to match parts. Guessing was
  ambiguous, so it's a setting of the pattern, and a placeholder in a partial
  template stands for text without spaces. The event model uses both forms
  without distinguishing them.
- **A capture that took part in no text is empty.** The plan covers unset
  variables only. Treating an optional part of a regular expression the same
  way would stop the rule on ordinary lines.
- **Reading an undeclared session variable is also an error in the rule list,**
  not only setting one (V5). Both are typos, and the first would otherwise
  silently never match.
- **More mistakes are found before any line runs:** unknown functions, repeated
  rule or capture names, and steps that need a line in a rule for a timer.
- **A template looks a name up as a capture first, then as a variable.** A
  misspelled capture therefore reads as an unset variable, and the rule stops
  with a message that names it. An editor could warn earlier.
- **A clock set back ends a cooldown.** Otherwise the rule could stay off for
  as long as the clock moved.
- **A line that shows in a spawn opens it,** as Atlantis does. A hidden one
  doesn't.

### Stage 4 (4dff9eb)

- **Awkward cases 3, 4 and 6 pass.** A spawn rebuilt from the journal shows
  exactly what the live one shows.
- **Local echo has to be recorded with the send, not applied by each view.**
  The journal draft calls echo a view rule. If it were, turning echo on and
  reopening a spawn would show lines that weren't there before, and the rebuilt
  spawn would differ from the live one. A typed send is now delivered to the
  main spawn with `show` on or off, like any other entry. Verified by changing
  the setting partway through a session.
- **Input is delivered to the main spawn even when it doesn't show.** Without
  that, a spawn's own log could never include typed lines or local commands.
- **Seven kinds of entry are needed, not five.** The settings in K4 treat local
  commands apart from typed lines, and typed sends apart from automatic ones.
  The draft's `input` and `outbound` can't tell these apart.
- **Private input affects more than its own text.** A command can repeat its
  argument in what it prints, as the failing stand-in does, so everything a
  private command prints is recorded as `[private]`. That's safe but hides
  useful messages. A real command would need a way to say which output is safe
  to show.
- **A password that starts with `/` would run as a local command.** The
  prototype decides from the first character, as a client does. When the server
  has turned off echo, a typed line should probably always be sent. Not tested,
  since detecting a password prompt is out of scope.
- **A send while disconnected is refused,** with a status message. The plan
  didn't say. A rule on a line closed by disconnecting reaches this case.
- **A newline in a value becomes a space** where text is sent, written or shown.
  Semicolons are left alone, because nothing splits on them.
- **Saving the reader's position as "read through here" worked as drafted** (J6).
  It stays correct with a limit on each read, and when nothing matched.

### Stage 5 (045b9fd)

- **The trace works as a text version of the step-by-step tester.** It needed
  nothing from the app and no new information from the engine beyond the trace
  made in stage 3, apart from the time, to say how long a cooldown has left.
- **Testing a rule can't send anything,** because the engine only returns
  commands. A test panel could run it on a copy of the session's state.
- **Every expected value is checked.** A test changes and removes each one in
  each file, and confirms that the scenario then fails. Spawns, logs and sends
  that a file doesn't mention are expected to be empty.
- **A character split between reads is written as bytes,** since JSON text
  can't hold half a character.
- **Expected text has no styles,** so a scenario can't check a highlight. The
  rule tests do.
- **Departure.** The format and runner are in a library, `SessionScenarios`, so
  that tests can use them. The executable only prints.
- **Not proven:** that the current engine's events can be written beside the new
  rules in the same file. The format has room, since a new key doesn't change
  the others, but nothing was tried.

### Stage 6 (66cd360)

- **Awkward case 5 passes.** A block holds the IDs of its lines, skips a chat
  line and local entries in the middle, and never changes the journal. Blocks
  built from the start match those built line by line, checked after every line.
- **Neither experiment needed a change** to `SessionTypes`, `SessionJournal` or
  `SessionCore`. Checked with `git diff`.
- **`Delivery.text` is enough for an engine that edits per spawn.** But such an
  engine has no single presented line, so a world log set to presented text can
  only write the received text.
- **Running once per spawn repeats effects.** A rule that sends ran twice for a
  line in two spawns. This is the reason for running once per event.
- **The journal doesn't show every disconnection.** If nothing was unfinished,
  no line ends as `disconnected`, so a block can run on into the next connection.
  A test records this. The journal draft's `connection` number on each entry
  would fix it, so the port should keep that field.
- **A block needs three patterns and a limit:** first, member and last lines,
  and how long to wait for the last. Without a member pattern, an unrelated line
  can't be told apart.
- **Not tried:** real `WHO` formats, or blocks that set variables for rules. The
  event model's question about multi-line output is still open.

### Stage 7 (ec7eced)

- **The findings are near the top of this plan.** The hash is for the last code
  change, made while checking them.
- **A large scenario found what the tests couldn't.** Looping over a
  dictionary's own `keys` while changing its values shares its storage, so the
  first change in each loop copied every line of every spawn. Found by timing
  50,000 lines and profiling. Results were correct throughout.
- **There's no speed test in the suite,** so a similar mistake could return
  unnoticed.
