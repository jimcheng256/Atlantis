# Event conditions

Conditions decide whether an event runs, or whether a toolbar or menu
item is enabled. Each is a `BaseCondition` subclass in
`Event System/Conditions`, registered in `RDAtlantisMainController`. See
[Event system](EventSystem.md) for how conditions are combined and when
events fire.

Unless noted, a condition that needs a world or spawn is false without
one. String comparisons are case-sensitive.

## Availability

**Events** covers world and global events. **Toolbar** covers toolbar
items. Aliases and hotkeys don't use conditions. The pickers list
conditions by name.

| Name | Class | Events | Toolbar | Archived keys |
| --- | --- | --- | --- | --- |
| Atlantis: Application is visible. | `Condition_AtlantisVisible` | ✓ | ✓ | — |
| Atlantis: Not Active Application | `Condition_AtlantisFocus` | ✓ | ✓ | — |
| Computer: System has been idle for at least ... | `Condition_ComputerIdle` | ✓ | ✓ | `idle.interval` |
| Logic: Complex Condition | `Condition_CollectedConditions` | ✓ | ✓ | `collection.anded`, `collection.conditions` |
| Logic: Negated Condition | `Condition_Negate` | ✓ | ✓ | `negatedCondition` |
| Spawn: Does Not Have Activity Indicator | `Condition_SpawnActivity` | ✓ | ✓ | — |
| Spawn: Is Specific Spawn | `Condition_ViewName` | ✓ | ✓ | `activity.viewName` |
| Spawn: Is/Is Not Active Spawn | `Condition_ViewActive` | ✓ | ✓ | `activity.wantsActive` |
| State: Has an Active Non-Temp World | `Condition_HasRealWorld` | ✓ | ✓ | — |
| State: Has an Active World | `Condition_HasWorld` | ✓ | ✓ | — |
| Text: Line is Class | `Condition_LineClass` | ✓ | | `line.class` |
| Text: Matches Pattern | `Condition_StringMatch` | ✓ | | `text.pattern` |
| Timer: Event Runs Every ... | `Condition_Timer` | ✓ | | `timer.interval` |
| Variable: Matches Pattern | `Condition_VariableMatch` | ✓ | ✓ | `variable.name`, `variable.pattern` |
| World: Has Just Been Closed | `Condition_WorldClosed` | ✓ | | — |
| World: Has Just Been Opened | `Condition_WorldOpened` | ✓ | | — |
| World: Has Just Connected | `Condition_WorldConnected` | ✓ | | — |
| World: Has Just Disconnected | `Condition_WorldDisconnected` | ✓ | | — |
| World: Has Open Logs | `Condition_WorldHasLogs` | ✓ | ✓ | — |
| World: Login was Just Sent | `Condition_CharConnected` | ✓ | | — |
| World: User Idle for at least ... | `Condition_WorldIdle` | ✓ | ✓ | `idle.interval` |
| World: World is a MUSH | `Condition_WorldIsMUSH` | ✓ | ✓ | — |
| World: World is Connected | `Condition_WorldIsConnected` | | ✓ | — |
| World: World is not Connected | `Condition_WorldIsDisconnected` | | ✓ | — |

## Patterns

**Text: Matches Pattern** and **Variable: Matches Pattern** share
`RDStringPattern`, with four types:

| Menu label | Type | True when |
| --- | --- | --- |
| begins with | `RDPatternBeginsWith` | The text starts with the pattern |
| is | `RDPatternIs` | The text equals the pattern exactly |
| contains | `RDPatternContains` | The pattern appears anywhere |
| matches regexp | `RDPatternRegexp` | An Onigmo (OgreKit) regex finds a non-empty match |

- Patterns are expanded with [variables](EventSystem.md#variables) before
  matching, without escaping. A variable's value can therefore add regex
  syntax.
- Matching is case-sensitive. Use `(?i)` in a regex to ignore case.
- An invalid regex never matches.
- A regex whose match is empty, such as `x*` or `^`, counts as no match.
- Server lines end in a newline, so **is** never matches them. `$` in a
  regex still matches before the newline.
- An empty pattern never matches.

## State and application

**Atlantis: Application is visible.** True when any Atlantis window is
visible and not minimized.

**Atlantis: Not Active Application.** True when another application is
frontmost.

**Computer: System has been idle for at least ...** True when the
system's input idle time is at least the interval, in seconds. Its
`-init` default is 600 seconds, but conditions created in the editor
start at 0 ([#12](https://github.com/jimcheng256/Atlantis/issues/12)).

**State: Has an Active World.** True when the event has a world.

**State: Has an Active Non-Temp World.** True when the event's world
isn't temporary. Quick-connect (`/qc`) worlds are temporary.

## Logic

**Logic: Complex Condition.** Groups sub-conditions with **all** (AND)
or **any** (OR). Unlike an event's own list, a group short-circuits: AND
stops at the first false and OR stops at the first true. An empty group
is true with **all** and false with **any**.

A group created in the editor has no list, so sub-conditions added to it
are discarded until the event is saved and reloaded. The hosted probe
confirmed this ([#12](https://github.com/jimcheng256/Atlantis/issues/12)).

**Logic: Negated Condition.** True when its child condition is false.
`-init` picks the first condition type as the child. Created in the
editor, it has no child, and it's always true until a type is chosen
from its menu.

## Spawns

**Spawn: Does Not Have Activity Indicator.** True when the event's spawn
isn't marked with unseen activity.

**Spawn: Is Specific Spawn.** True when the event's spawn path equals
the configured path exactly, like `Jeanne@Firan:Wizards`.

**Spawn: Is/Is Not Active Spawn.** True when the event's spawn is, or
isn't, the focused spawn. The default is **is not**.

## Text

These look at the line, so they're false for events without one, such as
timer and state-change events.

**Text: Line is Class.** True when the line's class equals the
configured class exactly. Lines have a single class, read from their
first character. **Text: Mark line as a specific class.** and AML's
`<class>` set it.

**Text: Matches Pattern.** Tests the line against a [pattern](#patterns).
When it matches, it records the pattern for **Text: Highlight Last
Matched**. For regexes, it also records `regexp.0`, `regexp.1`, and so
on for later conditions and actions, and the match ranges for **Text:
Replace Regexp Register With**. Groups that didn't participate are empty.
Matching later regex conditions replace these values.

## Timer

**Timer: Event Runs Every ...** True when at least the interval, in
seconds, has passed since this event last ran for the same world. It
starts out true. The condition relies on the last-run time that
`WorldEvent` records, so it works only in world and global events.

- The timer ticks once a second, and only for connected worlds.
- The condition is true for any kind of event once the interval has
  passed, including lines. Combine it with other conditions carefully.
- `-init` defaults to 60 seconds, but editor-created timers start at 0,
  which makes the event run on every event it sees
  ([#12](https://github.com/jimcheng256/Atlantis/issues/12)).

## Variables

**Variable: Matches Pattern.** Tests a named [variable](EventSystem.md#variables)
against a [pattern](#patterns). The name doesn't use `%{}`, for example
`world.character` or `temp.mode`.

- `command.*` and `temp.*` names are looked up even when they aren't in
  the event's data.
- An unset variable makes the condition false.
- An unset variable whose name is shorter than eight characters throws
  `NSInvalidArgumentException`. That includes short names like `temp.hp`
  and a name typed empty, because the code checks for `command.` before
  `temp.` without checking the length. Events evaluate every condition,
  so it throws for every event the world sees, starting with **opened**
  ([#44](https://github.com/jimcheng256/Atlantis/issues/44)).

## Worlds

**World: Has Just Been Opened**, **Has Just Connected**, **Login was
Just Sent**, **Has Just Disconnected**, and **Has Just Been Closed.** True
for the matching [state change](EventSystem.md#state-changes): `opened`,
`connected`, `charlogin`, `disconnected`, and `closed`.

**World: Has Open Logs.** True when the event's world has at least one
open log.

**World: User Idle for at least ...** True when the world is connected
and nothing has been sent or received for at least the interval, in
seconds. Despite its name, incoming text and connecting both reset it.
It can fire as the world connects, before the connection is recorded
and the idle time reset ([#96](https://github.com/jimcheng256/Atlantis/issues/96)).
Its `-init` default is 600 seconds, and editor-created conditions start
at 0 ([#12](https://github.com/jimcheng256/Atlantis/issues/12)).

**World: World is a MUSH.** True when the world's codebase is
TinyMU\* or unset.

**World: World is Connected** and **World is not Connected.** Toolbar
only. True when the event's world is, or isn't, connected.
