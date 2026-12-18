# Proposed event model (draft)

Status: draft for discussion, started 2026-12-13. Nothing in the app
adopts this model, and no work on it is scheduled. [Decisions](#decisions)
lists what has been agreed so far. Everything else here is a proposal.
Decisions apply to the replacement as a whole. They aren't a list of changes
or bugs for the current app.

This sketches a future replacement for the event engine described in
[Event system](Developers/EventSystem.md). It covers how events run, the
data they read and change, and an editor for people who don't write
scripts. How lines are stored is covered by the
[proposed journal entry model](ProposedJournalModel.md), and who owns a
session by the [session ownership model](SessionOwnershipModel.md). Type
and field names are placeholders. The
[session prototype plan](../Prototypes/SessionSpike/SessionPrototypePlan.md)
describes a standalone prototype that tries this model together with the
journal.

Findings about current behavior come from reading the source at
`c0d34e3`. Those without a linked issue have not been reproduced by
tests.

## Goals

- **Predictable.** Someone can read a list of rules and say what will
  happen to a line, in what order.
- **Useful without scripting.** The editor keeps the reach of today's
  conditions and actions, and makes multi-step rules possible without
  code.
- **Explainable.** For any line, Atlantis can show which rules matched,
  which didn't and why, and what changed.
- **One model.** Rules, scripts and external tools receive the same
  events and ask for the same effects.

**Moving to this model is a breaking change.** This is future work. It
should do a similar job to today's event system and keep most of its power,
without matching it one for one. Saved events and scripts won't carry over:
there's no plan to convert them, or to support the current script interface
in the new engine. The comparisons with today below explain the design and
record what's different.

## Problems today

### Events look local but aren't

A condition such as **Spawn: Is Specific Spawn** decides whether an
event runs. It doesn't limit what the event's actions reach, and the
editor doesn't show the difference.

| Reach | Actions |
| --- | --- |
| The current spawn's copy of the line | Replace Regexp Register With, Highlight Last Matched, Mark line as a specific class, Gag Line from Screen, Gag Line from Logs, Do Not Trigger Activity Notice, Copy or Move to Spawn |
| The event's spawn by default | Display Status Text, Delete all Scrollback, Open Specific Logfile (scrollback only, [#52](https://github.com/jimcheng256/Atlantis/issues/52)), Display Notification |
| A named spawn | Set Spawn Prefix, Focus on Specific Spawn, and the two above that accept a target |
| The focused spawn | Close Current Spawn |
| The world or all of Atlantis | Send Text, Disconnect, Set variable, and others |

The other spawn, input and window actions are offered only to aliases,
hotkeys or toolbar items. Those always have one spawn, so they don't have
this problem.

### One line, several passes

Events run once for each spawn a line is routed to
([#48](https://github.com/jimcheng256/Atlantis/issues/48)). As a result:

- Sends, sounds and notifications repeat.
- State leaks from one pass to the next. Regexp registers and the last
  matched pattern carry over, a **Timer** condition satisfied in one pass
  can block the next, and `temp.` variables set in one are seen by the
  next.
- Spawn configurations are read from a dictionary, so the order of the
  passes is undefined.
- A line can be copied to a spawn that also receives it directly, and
  appear there twice.
- A world log can record the line once per pass, while the logs of spawns
  that receive a copied or moved line miss it.

### Rules edit the line they match

Actions change the line in place, so whether a rule matches depends on
the rules before it. The original text isn't kept. Replacing several
registers works on positions that the previous replacement may have moved
([#51](https://github.com/jimcheng256/Atlantis/issues/51)).

### Deciding and acting are mixed

Actions run as soon as their event matches. One can close a spawn or
disconnect the world while the line is still being delivered.

### Conditions do four jobs

Each condition is a yes-or-no test, but they play different parts: what
happened, what it must contain, what else must be true, and how often the
event may run. **Timer** is both a trigger and a limit, so combining it
with a line condition is easy to misread.

### Failures are silent

- New events start disabled, and an event with no conditions never runs.
  An invalid regular expression never matches. The editor points out none
  of these.
- Nothing shows which events ran for a line, or why one didn't.
- Conditions can describe themselves in a sentence, but the world event
  editor shows only generic titles such as "Text: Matches Pattern".

### Editing is risky and repetitive

- Changes to an enabled, saved event reach the running world as each field
  is committed. There is no Cancel or Undo.
- Events can't be duplicated, imported or exported in the editor.
- Global events run before the world's, and the world editor doesn't show
  them.
- The same pattern type means different things. In a condition, "is"
  compares the whole line. In a highlight it colors each occurrence, and
  "contains" colors the whole line.

### Server text can become commands

**Send Text** expands variables before it splits on semicolons, so text
from another player can add commands
([#107](https://github.com/jimcheng256/Atlantis/issues/107)). Script
actions have a similar problem
([#24](https://github.com/jimcheng256/Atlantis/issues/24)).

### Parts are hard to separate

- Hotkeys and toolbar items take their world from the focused view, and
  conditions read the app's state directly, so rules are hard to test or
  preview.
- Conditions and actions pass data through loosely typed dictionary keys.
- Each condition and action class holds its behavior, its saved format and
  its editor controls. Saved events depend on the class names.
- Saving a `userconf.` variable refreshes the world's whole configuration.

## The model

### Events belong to the session

Rules run for the session, once per event. A spawn is somewhere a line
can be sent. It has no rules of its own, and received lines don't run
rules again when they reach it.

**Going to `Chat`** becomes a question about the line's destinations
rather than about where the rule is running.

### The event context

Each event gets a context, which passes through the rules in order and is
discarded once its effects have run. For a line:

```swift
struct LineContext {
    let received: Line             // what the server sent; never changes
    var variables: [Name: Value]   // set by rules, read by later ones
    var presented: Line            // what spawns and logs get
    var destinations: [Destination]
}
```

The context represents the line while it's being handled. It isn't the
received line, which it only carries. Timers, state changes and typed
input get a context too, with variables but no line.

Rules match the received line by default. A rule therefore matches the
same way whatever the rules before it do.

The context also holds the conditions rules can ask about: the time, the
focused spawn, whether Atlantis is active, how long the user has been idle
and whether the world is connected. They're passed in with the line, so the
engine never reads them from the app. They are used to decide and then
discarded. The journal records what was decided, not the conditions that
led to it.

### Finished and unfinished lines

Rules run once for each finished line, for the session. Text that has
arrived without an ending isn't a line yet.

| Signal | Result |
| --- | --- |
| Newline | Finished line |
| GA or EOR | Prompt |
| The world's prompt check accepts the text | Prompt |
| The user sends input to the server, directly or through an alias | Partial line, closed as it is |
| Disconnecting or closing the session | Partial line, closed as it is |
| A local command that sends nothing, such as `/logs` | Doesn't close it |
| A script, timer, automatic send or status message | Doesn't close it |

There is no timeout. Text that nothing recognizes as a prompt stays
visible until the user answers, and is then closed as a partial line. A
newline that arrives right after a prompt, or after a partial line closed by
input, belongs to that text and isn't a blank line.

**The prompt check** looks at unfinished text each time a read ends
without a newline. Each world uses one of these:

| Check | For |
| --- | --- |
| None, the default | Worlds that send GA or EOR, or where partial lines are enough |
| A pattern | One prompt shape. A world setting, "Prompts in this world look like `{hp}hp {mp}mv>`", filled in by selecting a real prompt in the output |
| A function, in Swift or JavaScript | Games with several prompts, or prompts that depend on what came before |

```swift
protocol PromptChecking {
    func check(_ candidate: PromptCandidate) -> Pending
}

struct PromptCandidate {
    let text: StyledText          // the unfinished text
    let recent: [ReceivedLine]    // the last few finished lines, oldest first
    let sawPromptMark: Bool       // GA or EOR received on this connection
}

enum Pending { case wait, closeAsPrompt }
```

A pattern is a built-in check that uses only the text. The recent lines let
a function tell apart text that looks the same in different places, such as
a menu, a pager, an editor or combat.

A check can only say whether the text is a prompt. It can't send, edit, set
variables or write anywhere, and it keeps nothing between calls, because it
may see the same text several times as it grows. If a function fails or
takes too long, the answer is to wait. As with other script functions, a
JavaScript check needs a time limit first
([#30](https://github.com/jimcheng256/Atlantis/issues/30)).

A check can be wrong. If it accepts text that was only split by the
network, rules run on half a line and the rest arrives as another line. So
a pattern has to match all of the unfinished text, and isn't used once the
world has sent a GA or EOR. A function decides for itself, since a game may
mark only some of its prompts.

**A line's time is when its first character started to arrive,** not when it
finished. A style change or carriage return before that character doesn't
count, because games often send a style reset or `\r` right after a newline,
and counting those bytes gave a line the time of the one before it. Its place
in the journal is when it finished. If a status message is written while a line is
unfinished, the message comes first with a later time. This is rare enough
to accept, because most lines finish almost at once.

**Showing unfinished text.** It appears in the main spawn only, and is
replaced when the line is finished, so a rule can still gag or move it.
A line that arrives slowly may show there briefly first.

A world setting could choose between the two:

| Unfinished text | Result |
| --- | --- |
| Show at once (default) | Prompts always appear. A line that a rule gags or moves may flash first |
| Wait until it's finished | Nothing flashes. A prompt that nothing recognizes stays hidden until the user replies |

Waiting suits worlds that send GA or EOR, or have a prompt check. The
setting changes only what's on screen. It doesn't affect when a line is
finished, which rules run or what is recorded, and it doesn't depend on the
codebase.

Logs and other spawns get finished lines only, whatever the setting. The
ANSI filter already holds back incomplete escape sequences. Multibyte
characters split between reads need the same care
([#83](https://github.com/jimcheng256/Atlantis/issues/83)).

**Partial lines are their own kind.** When the user presses Return, the text
so far is closed as it is and recorded, and the input is recorded after it as
a separate entry. Atlantis doesn't guess that the text was a prompt, and
doesn't join it to the input or to text that arrives later.

Rules can ask for lines, prompts, partial lines or any combination, and
start with lines only. In a world with no GA or EOR and no check, a prompt
rule never runs, and its prompts are partial lines. This replaces running events on
each fragment, as MUD-type worlds do today
([#62](https://github.com/jimcheng256/Atlantis/issues/62)).

### Types shared with the journal

The engine and the journal share a small set of types, and otherwise don't
know about each other:

```swift
struct ReceivedLine {
    let id: LineID
    let arrival: Date
    let text: StyledText
    let ending: Ending             // newline, prompt, input sent, disconnected
}

struct Delivery {
    var spawn: SpawnPath
    var text: StyledText?          // nil means the line's presented text
    var options: DeliveryOptions   // show, log, activity
}
```

| Part | Responsible for |
| --- | --- |
| **Engine** | Rules, context and variables. Takes a line and returns a plan |
| **Journal** | Storing lines and what was decided, cursors, filters and retention |
| **Session** | Assigns the ID, calls the engine, records the result, then runs the commands |

**The journal stays line-based.** Structure such as a `WHO` list or a
fight is built on top, as a block that lists the IDs of its lines. A block
isn't a range, because unrelated lines can arrive in the middle. Blocks can
be rebuilt and their own IDs can change, so a lasting reference uses the
block's first line and its kind. A wrong guess about where a block ends
never changes the record.

**Nothing is rebuilt by replaying the journal.** It records decisions that
had an effect. It isn't an event store, so it doesn't need the context,
variable changes or versions of the rules.

### Passing results between rules

A rule that needs an earlier rule's result reads it from a variable:

> **Clean up pages**
> **When** a line arrives matching `[{time}] {who} pages: {message}`
> **Then** set `cleaned` to "{who}: {message}", and write `cleaned` to
> Pages
>
> **Urgent pages**
> **When** `cleaned` is set and matches `{who}: URGENT {rest}`
> **Then** notify "{who} needs you"

The dependency is written in the second rule, so the editor can show and
check it.

- **Variables belong to the context by default,** so `cleaned` starts
  unset for each line. Otherwise the second rule above could act on the
  value from an earlier line. Keeping a value longer is an
  [explicit choice](#variable-lifetimes).
- **A condition can read an unset variable.** It doesn't match, and that
  isn't an error, because `cleaned` is unset on every line that isn't a page.
  Rules can also ask whether a variable is set or not set.
- **A step can't.** The rule stops there, and an error line in the main spawn
  names the rule, the step and the variable:

  ```text
  %% Rule "Color dragons", step 1: "a" isn't set. The rule was stopped.
  ```

  Steps that already ran keep their effect. The line appears once per rule
  and variable for each connection, and the trace shows every time.
- **Changes are visible at once** to the steps that follow in the same rule,
  and to the rules after it.
- **Text keeps its colors and styles** when it's stored in a variable.
- **Setting a variable doesn't change what is shown.** Showing the result
  is a separate action, such as "show `cleaned` instead of this line".
- **Captures belong to their rule,** where they can be used without
  creating a variable. To share one, store it in a variable.
- **A capture that took part in no text is empty,** not unset, so a step can
  always read it. Only variables can be unset.

### Variable lifetimes

| Lifetime | Kept until | Today |
| --- | --- | --- |
| **This event** (default) | The event's rules and effects are done | None |
| **Session** | The session closes. Disconnecting doesn't clear it | `worldtemp.` |
| **Saved** | Removed by the user | `userconf.` |
| **Atlantis** | Atlantis quits; shared by every world | `temp.` |

Anything longer than the event is chosen explicitly, and the name shows
it. These variables are created on purpose, in a list that shows each
one's current and starting value and the rules that use it. Setting or
reading a name that isn't in the list is an error in the rule, so a typo
can't create a new variable or quietly read as unset.

Today's namespaces already separate most of these lifetimes. What's
missing is the shortest one, so a value passed between events has to be
stored in a longer-lived variable and can go stale. They are also
inconsistent:

- A `temp.` value is visible to the next action in the same event.
  `worldtemp.` and `userconf.` values aren't until the next event.
- `temp.` sounds like the shortest lifetime but is shared by every world.
  An unknown name of one to four characters also falls back to it.
- The script bridge ignores case in a key's prefix when writing, but
  reading is case-sensitive. `WorldTemp.hp` is stored and can't be read
  as `worldtemp.hp`
  ([#106](https://github.com/jimcheng256/Atlantis/issues/106)).

The new model uses one set of rules for every lifetime, and the same
store for rules, scripts and external tools. The existing names and
`setVariableForKeyInWorld` stay in the current engine only.

Other rule systems suggest the same default. This comparison is from
general knowledge and hasn't been checked against their documentation:

| System | Default | Longer-lived values |
| --- | --- | --- |
| Sieve mail filters | One message | None in the variables extension |
| Node-RED | Data carried by the message | Separate flow and global stores |
| Apple Shortcuts | One run; a step's output can be used without naming it | Stored explicitly |
| Home Assistant | One automation run | Helpers, created separately |
| Keyboard Maestro | Global and saved, unless the name starts with `Local` | The default |
| Scratch | Shared by all sprites, or one sprite | Values stay until reset, a common source of mistakes |

### Rules

```swift
struct Rule {
    var when: Trigger          // a line arrives, connected, every 60 seconds
    var match: Pattern?        // reads the received line or a variable
    var onlyIf: [Guard]        // not looking at Pages, idle for 5 minutes
    var limit: Cooldown?       // at most once a minute
    var actions: [Action]
}
```

Today's conditions divide between these parts:

| Part | Conditions |
| --- | --- |
| `when` | World: Has Just Been Opened, Connected, Disconnected, Closed; Login was Just Sent; Timer, when it's the only condition |
| `match` | Text: Matches Pattern; Variable: Matches Pattern |
| `onlyIf` | Application, idle, world, log, spawn and line class conditions |
| `limit` | Timer, when combined with other conditions |

**A pattern matches the whole line or part of it.** A template such as
`{who} pages: {message}` matches the whole line by default, so a placeholder
can hold any text, including spaces. A template that finds text anywhere in
the line has nothing to say where a placeholder ends, so there a placeholder
stands for text without spaces. A regular expression says for itself.

### Effects

A rule returns what it wants done and doesn't do it itself.

```swift
enum Effect {
    case variable(VariableChange)  // applied at once
    case line(LineEdit)            // write what it shows, classify
    case route(RouteEdit)          // add, remove or set options for a destination
    case outside(Command)          // send, write to a spawn, notify, disconnect
}
```

Text from variables stays data. A value can't add a second command, or
become script source, unless the rule explicitly allows it.

### Changing what a line shows

What a line shows is an output of its own. It's the received line unless a
rule writes something else, and a rule always writes the whole of it:

> **Then** show this line as "{who}: {message}"

> **Then** show this line with `{who}` highlighted

Both are the same kind of step. A highlight reads the received line or a
variable and produces new text, even if only the colors differ. Nothing
links the result to the line it came from, and the received line never
changes.

Rules can't edit part of the output in place. Two such edits can overlap or
move each other's text, which is the problem with today's **Replace Regexp
Register With**
([#51](https://github.com/jimcheng256/Atlantis/issues/51)).

- **The last write wins,** whether it's a template or a highlight, so a
  world's rule can override a global one. If it discards an earlier change,
  the trace shows a warning that names both rules, and Atlantis reports each
  pair of rules once, not on every line.
- **To combine changes,** write the steps in between to a variable, and write
  the output once at the end.
- **Captures keep the colors of the text they were taken from.** A capture
  from the received line doesn't pick up a highlight that a rule wrote
  somewhere else.
- **To change every match,** a rule replaces them while storing the text in
  a variable:

  > **Then** set `masked` to this line with every `{word}` replaced by
  > "***", and show this line as `masked`

Replacing every match reads the line or a variable and only sets a
variable. It doesn't edit the line, run other rules or raise events, so the
order of rules means what it did before:

- It makes one pass from left to right, over matches that don't overlap.
- It never searches its own replacements, so replacing `a` with `aa` ends.
- The replacement can use captures from each match. They exist only for that
  match.
- Text that isn't matched keeps its styles. Fixed text in the replacement
  takes the style at the start of the match.
- With no matches, the variable is set to the unchanged text.

Highlighting every match works the same way, and changes only colors.

Anything that has to decide or act separately for each match is left to
scripts.

**Steps can be chained.** Each one reads the line or a variable and sets a
variable, and the last shows the result:

> **Then**
> 1. set `a` to this line with every `{word}` replaced by "***"
> 2. set `b` to `a` with every `<{name}>` replaced by "{name}"
> 3. show this line as `b` with every `{name}` highlighted

**A script function can be one of the steps:** "set `b` to the result of
`tidy(a)`". It follows the same rules as the other steps. It takes text,
returns text and has no other effect, so it can't call the script bridge. If
it fails, takes too long or returns something that isn't text, the rest of
the rule doesn't run, and it's reported like a step that reads an unset
variable. Scripts have no time limit today
([#30](https://github.com/jimcheng256/Atlantis/issues/30)), so this needs
one first.

The [test panel](#the-editor) can show the text after every step, which is
what makes a long chain practical to build and fix.

### Destinations

A line has an ordered list of destinations, first filled in from the spawn
patterns. Rules can then:

- **add** a destination. Adding one that's already listed does nothing;
- **remove** one, which covers "hide this in `Chat` only";
- **set options for one or all**, such as no activity notice or not
  logged.

Logging options on a destination affect only that spawn's own log. **A world
log always writes each finished line once,** wherever it goes and even if
it's shown nowhere. Gagging changes what's on screen, not the record of what
came in, so no rule can keep a line out of the journal or a world log. What a
log leaves out is decided by its own settings for each kind of entry.

Each log also chooses which text to write: the line as received, which is the
default, or as presented, with rewrites and highlights. The journal keeps
both in one entry, so the ID always says which line a replacement belongs to.

Private input, such as a password, is marked private. Logs write it as
`[private]` with its time; see
[Sensitive entries](ProposedJournalModel.md#sensitive-entries).

Removing every destination gags the line. Text that differs from spawn to
spawn is a separate line: remove the destination, then write the other
version to it.

### Order

1. An event arrives. For a line, the received text is fixed and the spawn
   patterns set its destinations.
2. Each rule runs once, in the order shown in the editor: global rules,
   then the world's.
3. Variable changes apply as they happen. Line and destination effects
   build up the presented line.
4. The line is recorded, shown and logged.
5. Outside effects run. Anything they cause joins a queue as a new event,
   with a limit on the length of a chain.

Because outside effects wait, a rule can't close a spawn or disconnect
the world in the middle of a delivery.

Text that a rule or script writes to a spawn is a new line, linked to the
one that caused it. Rules don't run on it, which prevents loops. Script
output already behaves this way: it doesn't run events and isn't logged.

### Scripts and external tools

Scripts and external tools receive the same events and return the same
effects. They add power without a second set of rules about order, reach
or timing.

The script interface is new. This table shows how the jobs that scripts do
today would fit, not methods that would be kept:

| What it does | Today's methods | In the new model |
| --- | --- | --- |
| Writes to a named spawn | `sendStatus…`, `appendAML…`, `appendHTML…`, `setStatusBarText…`, `setPrefix…` | Applied after the line is delivered |
| Uses the input, selection or focus | `getTextFromInput…`, `sendTextToInput`, `setTextToInput…`, `selectedStringInSpawn`, `focusSpawn` | Reads are immediate. Writes wait like other outside effects |
| Changes the current line | `replaceEventLine…`, `setLineSpawn…` | Apply to the presented line and its destinations |

## The editor

A rule reads as a sentence:

> **When** a line arrives matching `{who} pages: {message}`
> **Only if** I'm not looking at Pages
> **At most** once a minute
> **Then** highlight `{who}`, add to Pages, and notify "{who} paged you"

- **Named captures** replace register numbers. Regular expressions remain
  available.
- **Lifetime is a plain question:** "Keep this value for" this line, this
  session, or always.
- **Reach is shown on each action:** this line, a destination, a named
  spawn, the world or Atlantis.
- **Start from a real line.** Select a line in scrollback, then mark the
  parts that vary and name them.
- **Variable checks.** Each rule states what it reads and sets, so the
  editor can warn when a rule reads a variable that's only set further
  down, or when two rules set the same one.
- **More without code:** "otherwise" branches, and groups of rules that
  can be turned on and off together.
- **Problems are shown in place:** disabled or empty rules, invalid
  patterns, and settings that can't work.
- **Edits apply when saved,** as a whole rule, and can be undone or
  cancelled.
- **Rules can be duplicated and shared.** An imported rule starts disabled
  and shows its reach before it's turned on.
- **Global rules are visible** from each world, in the order they run.
- **A test panel** runs the rules against a line from scrollback. It shows
  what matched, why other rules didn't, each variable's value after every
  step, and the result. Rules only return effects, so testing never sends
  anything.

## Existing events

Saved events won't be converted. These are the main differences for someone
writing a similar rule in the new model:

- **Order-dependent matches.** A rule can't match text changed by an earlier
  one. It reads a variable instead.
- **Per-spawn edits.** An event that combines a spawn condition with an
  action that edits the line applies to one spawn today. Rules run once, so
  a gag meant for `Chat` has to name that destination, or it hides the line
  everywhere.
- **Unfinished text.** See
  [Prompts and the world type](#prompts-and-the-world-type).

In the new model, **Is Active Spawn** would be true if any destination is
focused, and **Is Not Active Spawn** if none is. `%{event.spawn}` would
be the only destination, or the main spawn if there are several, with
`%{event.spawns}` for the full list. Actions that default to the event's
spawn would use every destination, which gives the same spawns as today.
Aliases, hotkeys and toolbar items would keep their current meaning.

### Prompts and the world type

This is an intended change. Today a setting on each world, its codebase,
decides what happens to text that arrives without a newline, GA or EOR:

| Codebase | Today | Proposed, for every world |
| --- | --- | --- |
| MUD | Shown at once. Events and spawn patterns run on each fragment as it arrives ([#62](https://github.com/jimcheng256/Atlantis/issues/62)) | Shown at once. Rules run once, when it's finished |
| TinyMU, IRE | Held back, and not shown, until a newline arrives | The same |

Finishing lines won't depend on the codebase. The prompt check is a setting
of its own.

**What's different.** In a MUD world, an event can match a
prompt as soon as it arrives. It can also run on half a line, and misses
text that is split between reads. After the change:

- With a GA, an EOR or a prompt check, a rule for prompts runs when the
  prompt arrives.
- Without one, a rule has to include partial lines, and runs only when the
  user replies or the world disconnects.

**The codebase setting stays as it is for now.** It will be replaced later as
a whole component, in a change that breaks compatibility on purpose, so it
shouldn't get small fixes before then. Besides unfinished text, it decides
how the saved character logs in and the result of the **World is a MUSH**
condition. The new engine shouldn't read it.

## Migration path

This is a proposal, and no step is scheduled. The new engine would arrive in
a new major version. No build contains both engines. The current engine has no
boundary where a replacement could be dropped in, because its results
aren't returned. Actions change shared objects, and the app looks at what
changed.

### Where the engine connects today

| Part | Connection |
| --- | --- |
| State changes and timers | All go through `fireEventsForState:` in `RDAtlantisWorldInstance` |
| Lines | The same method, called from inside the spawn loop. Routing, events, logs and display are interleaved |
| Aliases | Found and run directly in `processInputString:onSpawn:` |
| Hotkeys and toolbar items | Build their own state from the focused view |
| Scripts | Dispatched separately, from several places |
| Editor | `EventDataProtocol` describes lists of conditions and actions that supply their own AppKit views, which doesn't fit the new rules |
| Saved data | Preference keys such as `atlantis.events`. New rules can use their own key |

Three things cross any boundary drawn around it:

- **Results are text attributes.** `RDScreenOmitLine`, `RDLogOmitLine`,
  `RDActivityOmitLine`, `RDExtraSpawns` and `RDLineClass` carry decisions
  on the line. Delivery, the log writers, AML and the script bridge each
  read or write some of them.
- **Actions act at once** on the world, the view manager or the main
  controller.
- **`AtlantisState` exposes the live world and spawn,** so anything that
  holds it can reach the rest of the app.

### The boundary

The boundary goes around a whole line, above the spawn loop:

```swift
protocol SessionEventEngine {
    associatedtype Trace         // what matched, and why other rules didn't

    func process(_ line: ReceivedLine, destinations: [SpawnPath],
                 context: Conditions,
                 state: inout RuleState) -> (plan: LinePlan, trace: Trace)
    func handle(_ event: SessionEvent, context: Conditions,
                state: inout RuleState) -> (plan: EventPlan, trace: Trace)
}

struct LinePlan {
    var presented: StyledText?   // the line as changed by rules; nil if unchanged
    var deliveries: [Delivery]   // spawn, text, show, log and activity options
    var commands: [Command]      // run after delivery
    var notices: [Notice]        // problems to show in the main spawn
}

struct EventPlan {
    var commands: [Command]
    var notices: [Notice]
}

struct Notice {
    var text: StyledText
    var key: [String]            // such as the rule, the step and the variable
    var scope: Scope             // shown once per connection or per session
}
```

**Notices** are how an engine reports a problem, such as a step that reads
an unset variable. The engine only returns them. The session shows each key
once in its scope, so the same error isn't repeated on every line.

**Each engine chooses its trace type.** The session stores the trace and
passes it to the test panel without reading it, so an engine that runs once
per spawn can report its steps in its own way.

`Conditions` holds the time, focus, idle and connection values. `RuleState`
holds variables that outlive the event and when each rule last ran. Passing
both in lets a test or the test panel run the engine on a copy and discard
the result.

`handleOutput:` picks the destinations from the spawn patterns, asks the
engine for a plan and carries it out. Each delivery has its own text, so
the current engine can still edit a line differently for each spawn. The
new engine normally uses the same text for all of them.

### Steps

1. **Record today's behavior in tests,** including the order of events,
   logs and display when a line goes to several spawns, and what scripts
   and status messages do in between.
2. **Put the current engine behind the boundary** with a shim, for
   comparison or for prototyping the new major version. An adapter runs the
   per-spawn loop, reads the attributes and returns a plan. Its actions
   still take effect at once, so its command list is empty.
3. **Replace it with the new engine** in the new major version, with new
   rules and saved data. Start with lines, then state changes and timers.
4. **Decide what happens to aliases, hotkeys and toolbar items.** They don't
   depend on how lines are handled, but they share the action classes that
   step 3 replaces.

Step 2 carries the most risk. Each spawn's events now run just before that
spawn displays the line. With a plan, every spawn's events run before any
spawn displays it, so a status message or script output can appear in a
different order. The tests from step 1 show whether that matters. If it
does, the adapter has to deliver to each spawn as it goes.

The shim also gives the [session journal](ProposedJournalModel.md) one place
to record a line and where it went. It overlaps step 1 of the journal's
[migration order](SessionOwnershipModel.md#migration-order), so the two
should be planned together.

### Testing both engines

The new engine takes values and returns a plan, so it can be built and
tested as a Swift package without the app. The
[session prototype](../Prototypes/SessionSpike/SessionPrototypePlan.md)
does this.

The current engine can't be separated as easily. Pattern conditions and
the actions that only edit the line depend on little else, but
`AtlantisState` reads the view manager and the app's windows when it's
created, `temp.` variables come from the main controller, and other
actions need a live world or window. It should be tested in the hosted
suite, where those exist, rather than against stand-ins for all of them.
Each engine runs in its own build, and the results are compared afterwards.

Scenarios stored as files can serve both: rules, conditions, incoming text
and the expected result. Each needs the rules written in both formats. Every difference between the engines is
either intended, such as running once instead of once per spawn, or a bug.

The current engine's plan shows only what happened to the line. Its other
effects happen at once, so a comparison has to observe them: sent text
through the loopback fixture, and the rest where the action makes the
call.

## Decisions

Agreed in discussion by 2026-12-13:

- Rules and scripts run at the level of the session. Spawns only receive
  lines.
- The line as received is kept and never changed.
- Rules match the received line. A later rule that needs a changed version
  reads it from a variable.
- Rules run once for each finished line. Unfinished text can be shown, and a
  separate check that can do nothing else decides whether it's a prompt.
- In the new model, finishing lines doesn't depend on the world's codebase.
  The codebase setting stays as it is until it's replaced as a whole, which
  will break compatibility on purpose.
- The journal records local commands, their output and status messages even
  when no log includes them. Rules don't run on them, secrets are marked
  private, and app diagnostics aren't included.
- A line keeps the time its first character started to arrive, even if that
  puts times out of order when something local is written while it's
  unfinished.
- A world log always writes each finished line once, whatever the spawns'
  options are. Gagging only affects the screen. Private input is logged
  as `[private]` with its time.
- Each log chooses the received or the presented text, starting with the
  received text. The journal keeps both under one ID.
- The journal stays line-based. Atlantis takes ordered records with stable
  IDs from event sourcing, and not rebuilding state by replay.
- The engine and the journal are tried together first, in a standalone
  prototype.
- An event's context carries its variables, which last as long as the
  event by default. Longer lifetimes are explicit.
- What a line shows is a separate output, and a rule writes all of it. A
  highlight is a write like any other. The last write wins, with a warning,
  and steps in between go to variables.
- A rule can replace every match in a line or variable, and the result goes
  only to a variable. Running actions for each match is left to scripts.
- Moving to the new model is a breaking change. Saved events and scripts
  aren't converted or supported by the new engine.
- The current engine may be put behind the new boundary with a shim, only
  for comparison or for prototyping a new major version. No build contains
  both engines.
- A condition that reads an unset variable doesn't match. A step that reads
  one stops its rule and shows an error in the main spawn.
- When a step fails, the steps before it keep their effect. A rule may need
  debugging, but the error and the trace show where it stopped, so nothing
  is hidden.
- The visual editor stays a goal alongside scripting.
- A session stays open exactly as long as its main spawn, as it does now.

## Open questions

- **Multi-line output.** Matching a `WHO` list or a room description needs
  variables that last longer than a line but not the whole session. One
  option is a lifetime of "until this block ends", with rules marking its
  start and end. Should this be possible without scripting?
- **Disconnecting.** Should there also be a lifetime that ends when the
  world disconnects? Combat status should probably reset then, but a kill
  counter might not.
- **Waiting.** Should a rule be able to say "then wait for a line
  matching…", and what cancels the wait?
- **Password prompts.** When the server turns off echo, it's asking for
  input. Should that close unfinished text as a prompt? Either way, a line
  typed while echo is off should go to the server even if it starts with `/`.
  Otherwise a password that starts with `/` runs as a local command.
- **Replies to a partial line.** When the user replies to text that nothing
  recognized as a prompt, the text is closed as a partial line and its rules
  run before the reply is sent. A rule that answers a login prompt can
  therefore send before the user's reply. Should those rules run after the
  reply instead?
- **Script order.** Where do scripts that react to lines fit in the order of
  rules?
- **Styles in script functions.** Does a function receive plain text, which
  loses colors, or text with its styles in some form?
- **Global rules.** Can a world turn off or replace one?
- **Aliases, hotkeys and toolbar items.** Do they move to the new commands in
  the same major version, or keep the action classes they share with events
  today?
