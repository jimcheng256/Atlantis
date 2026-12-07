# Event system

Atlantis's events pair **conditions** with **actions**. When something
happens, such as a server line, a state change, a timer tick, a command,
a key press, or a toolbar click, Atlantis builds an event state, checks
each event's conditions against it, and runs the actions of the events
that match. The same machinery drives triggers, aliases, hotkeys,
toolbar buttons, and some built-in menu items.

This page covers the model, how events fire, and the variables actions
can use. The individual pieces are described in
[Event conditions](EventConditions.md) and [Event actions](EventActions.md).

The code lives in `Event System/` (base classes, state, registries,
conditions, and actions) and `Event Configuration Kit/` (protocols and
the shared `EventEditor`). The user guide's Events chapter was never
written, so the only earlier documentation is `Variables.txt` and the
changelog.

## Kinds of events

| Kind | Class | Edited in | Conditions | Actions offered | Fired by |
| --- | --- | --- | --- | --- | --- |
| World event | `WorldEvent` | A world's **Events** tab | Event-type | Event-type | That world's lines, state changes, and timer |
| Global event | `WorldEvent` | **World Defaults → Events** | Event-type | Event-type | Every world, before that world's own events |
| Alias | `AliasEvent` | **Aliases** tab, per world or in World Defaults | None | Alias-type | Typing `/name` |
| Hotkey | `HotkeyEvent` | **Preferences → Hotkeys** | None | UI-type | Its key combination |
| Toolbar item | `ToolbarUserEvent` | **Preferences → Toolbar** | UI-type, used to enable the item | UI-type | Clicking the item |
| Menu item | `RDMenuEvent` | Built in | Used to enable the item | Fixed | Choosing the menu item |
| Delayed send | `DelayedEvent` | `/wait N command` | None | **Send Text** only | The timer, after N seconds |

Scripts can also register events. Those are dispatched separately, as
described in the [JavaScript scripting guide](../JavaScriptScripting.md).

### Event types

Each condition and action class answers `+validForType:` for three types.
Editors offer only the classes that are valid for their type:

- **Event** (`AtlantisTypeEvent`): world and global events.
- **Alias** (`AtlantisTypeAlias`): alias actions. Aliases don't support
  conditions, although some conditions report themselves valid for this
  type.
- **UI** (`AtlantisTypeUI`): hotkey and toolbar actions, and toolbar
  conditions.

`BaseCondition` defaults to valid for every type, and `BaseAction`
defaults to none. Classes that don't override the method follow those
defaults. The availability columns in the condition and action pages are
taken from the running app.

## Evaluation

`BaseEvent -shouldExecute:` decides whether an event runs:

- A disabled event never runs. New world events and aliases start
  disabled, and new hotkeys start enabled. New world events and toolbar
  items use AND ("all"); `BaseEvent` itself defaults to OR.
- An event with no conditions never runs. Toolbar and menu items are the
  exception: with no conditions they're always enabled.
- AND and OR evaluate **every** condition, without short-circuiting. That
  matters for conditions with side effects. With OR, regex captures come
  from the last pattern condition that matched, not the first.
- **Complex Condition** groups do short-circuit, so their side effects
  depend on order.

`-executeForState:` then runs the actions in order. An action that
returns `YES` stops the remaining actions. Only **Open Upload Panel**
does, once its sheet is showing.

Events don't stop each other. Every matching event runs.

Actions can change the line in place. Gag, highlight, class, substitution,
and spawn routing actions edit the shared line, so later events see those
changes.

## When events fire

### Lines

Every complete line from the server becomes a `line` event. Atlantis
first runs scripted line events once. It then routes the line to spawns,
and fires the world's events **once for each spawn** the line is routed
to, or for the main view if no spawn configuration matches. A line that
matches two spawn configurations runs every matching event twice.

For each spawn:

1. Global highlights, then the world's highlights, color the line and set
   `event.highlighted`.
2. Global events run, then the world's events.
3. Atlantis writes the line to logs, unless it's gagged from logs, and
   displays it in the spawn and any extra spawns, unless it's gagged from
   the screen.

The line still ends with its newline when events see it. **Text: Matches
Pattern** with the **is** type therefore never matches a complete server
line. In MUD-type worlds, partial lines such as prompts are also passed
through without a newline.

### State changes

| `event.statechange` | When |
| --- | --- |
| `opened` | The world window opens |
| `connected` | The connection is established |
| `charlogin` | 0.5 seconds after the character login is sent |
| `disconnected` | The connection closes. `event.detail` holds the reason. |
| `closed` | The world closes |

### Timer

A one-second application timer calls `fireTimerEvents` on each
**connected** world. It fires the world's events with cause `timer`, then
runs every `/wait` send that is due, in the order they were queued. A
`/wait` queued while those run waits for the next tick. Disconnected
worlds get no timer events.

Pending `/wait` sends belong to the connection that queued them. When the
world disconnects, they're cancelled, and the world's main spawn shows
how many: "Cancelled 2 pending /wait commands because the world
disconnected." `/wait` is refused while the world isn't connected. A
script that needs to carry work across a reconnect has to track the game
state itself and decide what to resend after logging in again.

### Commands and aliases

Input that starts with `/` is a command. With **No Slashies** enabled in
General preferences, any input is checked as one:

1. Built-in commands run first, but only with a leading `/`.
2. Otherwise Atlantis looks for an alias with that name,
   case-insensitively. The world's aliases are checked first, then global
   aliases. Spaces in alias names are stored as underscores.
3. Otherwise scripted aliases are tried. If nothing handles the command,
   Atlantis prints `Unknown command`. With **No Slashies**, it sends the
   text to the world instead.
4. Without **No Slashies**, `//text` sends `/text` to the world.

The text after the command name is parsed into options for `command.*`.
Options come first, as `-name value`, `-name "quoted value"`, or
`-name=value`, and everything after them is `command.data`. Options after
the main text are treated as part of the text.

An option always takes the next word as its value, so `/cmd -quiet hi`
sets `quiet` to `hi`. An option is empty only when another option follows
it, as in `-quiet -v 2 go`. An empty value expands as `0`, so
`%{command.quiet}` reads the same whether or not `-quiet` was given. A
trailing option with no value is dropped. After a quoted value, the next
unquoted value runs to the end of the input; see
[Known issues](#known-issues).

### Hotkeys, toolbar items, and menus

These run their actions with a state built from the focused spawn and its
world, with cause `hotkey`, `toolbar`, or `menu`. Toolbar and menu items
evaluate their conditions to decide whether the item is enabled, not
whether it runs. A toolbar item with conditions also needs to be enabled.

## Event state

Each firing creates an `AtlantisState`. Conditions and actions read:

- `stringData`: the line, as a mutable attributed string. Actions that
  change it change what's displayed and logged.
- `world`, `spawn`, `spawnPath`, and `spawnIsActive`.
- `extraDataForKey:`: the variables below, plus internal keys such as the
  last regex match.

`scriptSafeData` is a string-only copy that scripts receive as
`AtlantisState`.

## Variables

Actions expand `%{name}` in their text fields with
`-[NSString expandWithDataIn:]`. Pattern conditions expand their patterns
the same way before matching.

| Variable | Value |
| --- | --- |
| `application.version` | Atlantis's short version string |
| `application.spawn` | Path of the focused spawn |
| `application.windowUID` | The focused window's identifier |
| `world.name` | The world's display path, like `Jeanne@Firan` |
| `world.character`, `world.game` | Character and game names |
| `world.connected` | Seconds connected, or `-1` when offline |
| `event.cause` | `line`, `statechange`, `timer`, `command`, `hotkey`, `toolbar`, or `menu` |
| `event.line` | The line's text, including its newline |
| `event.statechange`, `event.detail` | See [State changes](#state-changes) |
| `event.command` | The command or alias name |
| `event.spawn` | Full path of the spawn the event fired in |
| `event.highlighted` | `yes` or `no`. Line events only. |
| `regexp.0`, `regexp.1`, ... | The last regex match and its groups. Groups that didn't participate are empty. |
| `command.data`, `command.fulltext`, `command.NAME` | The command's main text, all of its arguments, and the value of `-NAME`, or `0` |
| `datetime.*` | `date`, `time`, `year`, `month`, `day`, `hour`, `minute`, `second`, `weekday`, `weekdayshort`, `monthname`, `monthnameshort` |
| `temp.NAME` | Global scratch variables, kept until Atlantis quits |
| `worldtemp.NAME` | Per-world scratch variables |
| `userconf.NAME` | User variables. Character values override world values, which override World Defaults. **Set variable** can also save them. |

Scripts also see `event.script.lineAML` and `event.script.command`.

`datetime.time` uses periods, like `22.13.00`, although `Variables.txt`
shows colons.

### Expansion rules

- `%{name:N}` keeps up to N characters of the value and appends `...` when
  it omits text. A combining sequence or joined emoji counts as one
  character. Zero keeps the whole value. A negative limit does too, and
  logs a warning.
- A bare name of one to four characters that isn't in the event's data,
  such as `%{hp}`, uses the temporary variable of the same name, `temp.hp`,
  and logs a warning.
- An unknown variable expands to `<Unknown Variable: 'name'>`.
- There's no escape for a literal `%{`. A `%{` without a closing `}` is
  left as-is.
- Names are taken literally, so `%{ world.name}` is unknown.
- Values are inserted without escaping. In **Script** actions, that lets
  server text run as code
  ([#24](https://github.com/jimcheng256/Atlantis/issues/24)).

### Visibility within an event

The state copies the world's variables when the event starts. Within the
same event:

- `temp.*` values set by an earlier action are visible to later actions,
  because `temp.*` is looked up when it's expanded.
- `worldtemp.*` and `userconf.*` values set by an earlier action aren't
  visible until the next event.

## Persistence

Events are archived with `NSKeyedArchiver` in world preferences
(`atlantis.events`, `atlantis.aliases`) and in the hotkey, toolbar, and
global settings files. `BaseEvent` stores `event.name`, `event.desc`,
`event.enabled`, `event.conditions.anded`, `event.conditions`, and
`event.actions`. Each condition and action stores its own keys, listed on
its reference page. `Action_Notification` also decodes archives written
under its old class name, `Action_Growl`.

## Creating conditions and actions

The Event Editor, the condition and action pickers, the class
registries, **Complex Condition**, and **Negated Condition** all create
new objects with `class_createInstance`, which skips `-init`
([#12](https://github.com/jimcheng256/Atlantis/issues/12)). A probe that
loaded each class's configuration view, as the editor does, found that
only some defaults are restored:

| Class | `-init` default | From the editor |
| --- | --- | --- |
| Timer | Every 60 seconds | 0, so the event runs on every event it sees, including every timer tick |
| World idle, Computer idle | 600 seconds | 0 |
| Negated Condition | First condition type | No child, so it's always true |
| Complex Condition | Empty list | No list. Added sub-conditions are discarded until the event is saved and reloaded. |
| Copy or Move to Spawn | Copy | Move |
| Open Specific Logfile | Text log | No type |
| Script action | First available language (JavaScript) | Perl |
| Display Status Text, Delete all Scrollback | No target | `%{event.spawn}` |

Archived objects are decoded normally, so this affects only newly
created items.

## Adding a condition or action

1. Subclass `BaseCondition` or `BaseAction` in
   `Event System/Conditions` or `Event System/Actions`, and add it to the
   app target and the Xcode group.
2. Implement `+conditionName` and `+conditionDescription`, or
   `+actionName` and `+actionDescription`. The pickers sort by name, so
   keep the `Category: Description` prefix.
3. Implement `+validForType:` for the editors that should offer it.
4. Implement `-isTrueForState:` or `-executeForState:`. Return `NO` from
   an action unless it must stop the actions after it.
5. For configurable items, implement `-initWithCoder:` and
   `-encodeWithCoder:` with stable keys, and return a view from
   `-conditionConfigurationView` or `-actionConfigurationView`, usually
   loaded from a `CondConf_` or `ActionConf_` nib. Load it with
   `loadNibNamed:owner:topLevelObjects:`, keep the top-level objects until
   `-dealloc`, and clear control delegates and targets there. Set the
   XIB's deployment target to macOS 13.0, and add it to the `MIGRATED`
   table in `Tests/WarningResolution/test_xib_deployment_targets.py`.
   Don't rely on `-init` for defaults until #12 is fixed. Set them lazily,
   or when the configuration view loads.
6. Register the class in `RDAtlantisMainController` with
   `addConditionClass:` or `addActionClass:`.
7. Expand user text with `expandWithDataIn:[state data]`.

## Known issues

These were confirmed with focused probes against the production code.
`Tests/AtlantisTests/EventSystemTests.m` pins the current behavior of
most of them, so a fix needs a matching test update.

- **Quoted options break later ones.** `optionsFromString` never clears
  its in-quote flag. In `-name "Bob Smith" -v 3 hi`, `-v` becomes `3 hi`
  and `command.data` is empty.

- **Variable Matches throws** when the variable isn't set and its name is
  shorter than eight characters, such as `temp.hp`.
- **Disabled world aliases still run.** Only global aliases check
  `isEnabled`.
- **Is never matches server lines**, because they keep their newline.
- **Picker defaults are lost**, as listed above.
- **Line events run once per routed spawn.**

Action-specific issues are listed in [Event actions](EventActions.md).
