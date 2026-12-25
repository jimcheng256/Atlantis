# Event actions

Actions are what an event does when it runs. Each is a `BaseAction`
subclass in `Event System/Actions`, registered in
`RDAtlantisMainController`. See [Event system](EventSystem.md) for how
actions are chained and which variables they can use.

Actions run in order, and every action here returns `NO` except **Open
Upload Panel**, which stops the rest of the chain. Fields marked
*expanded* accept `%{…}` [variables](EventSystem.md#variables). Actions
that need a world, spawn, or selection usually do nothing, or beep,
without one.

Many actions use the *event's* world and spawn. For line events, that's
the world and spawn the line arrived in. For hotkeys, toolbar items, and
menus, it's the focused spawn.

## Availability

| Name | Class | Events | Aliases | Hotkeys, toolbar | Archived keys |
| --- | --- | --- | --- | --- | --- |
| AddressBook: Open Address Book | `Action_AddressBook` | | ✓ | ✓ | — |
| AddressBook: Open Address Book on Current World | `Action_AddressBookWorld` | | ✓ | ✓ | — |
| Atlantis: Beep | `Action_Beep` | ✓ | ✓ | ✓ | — |
| Atlantis: Display Notification | `Action_Notification` | ✓ | | | `action.growlText`, `action.growlTitle` |
| Connection: Disconnect | `Action_WorldDisconnect` | ✓ | ✓ | ✓ | — |
| Connection: Disconnect All Worlds | `Action_GlobalDisconnect` | ✓ | ✓ | ✓ | — |
| Connection: Reconnect | `Action_WorldReconnect` | ✓ | ✓ | ✓ | — |
| Connection: Reconnect All Worlds | `Action_GlobalReconnect` | ✓ | ✓ | ✓ | — |
| Connection: Send Text | `Action_WorldSend` | ✓ | ✓ | ✓ | `action.text`, `action.splitline` |
| Dock: Request User Attention | `Action_DockBounce` | ✓ | | | — |
| Input: Clear Input Window | `Action_InputClear` | | | ✓ | — |
| Input: Command History, Next | `Action_HistoryNext` | | | ✓ | — |
| Input: Command History, Previous | `Action_HistoryPrev` | | | ✓ | — |
| Input: Convert Input from MUSH Format | `Action_InputConvertFromMUSH` | | | ✓ | — |
| Input: Convert Input to MUSH Format | `Action_InputConvertToMUSH` | | | ✓ | — |
| Input: Copy Contents to Clipboard | `Action_InputCopy` | | | ✓ | — |
| Input: Copy Contents to Command History | `Action_InputToHistory` | | | ✓ | — |
| Input: Repeat Last Command | `Action_LastCommand` | | | ✓ | — |
| Input: Shrink selected URL | `Action_ShrinkURL` | | | ✓ | — |
| Input: Strip Linefeeds | `Action_EatLinefeeds` | | | ✓ | — |
| Log: Close All Logs in World | `Action_CloseLogs` | ✓ | ✓ | ✓ | — |
| Log: Close Logfile | `Action_LogpanelClose` | | | ✓ | — |
| Log: Open Logfile Panel | `Action_LogpanelOpen` | | | ✓ | — |
| Log: Open Specific Logfile | `Action_OpenLog` | ✓ | ✓ | ✓ | `logopen.filename`, `logopen.logtype`, `logopen.spawnpath`, `logopen.scrollback`, `logopen.timestamps` |
| Script: Execute script function. | `Action_PerlEval` | ✓ | ✓ | ✓ | `action.perlCode`, `action.language` |
| Script: Set variable. | `Action_SetTempVar` | ✓ | ✓ | ✓ | `action.variableName`, `action.variableValue`, `action.variableType` |
| Sound: Play Sound | `Action_SoundPlay` | ✓ | | ✓ | `action.sound` |
| Spawn: Clear Screen | `Action_ClearScreen` | | | ✓ | — |
| Spawn: Close Current Spawn | `Action_SpawnClose` | ✓ | ✓ | ✓ | — |
| Spawn: Copy Selected Text to Clipboard | `Action_OutputCopy` | | | ✓ | — |
| Spawn: Copy Selected Text to Input Window | `Action_OutputCopyInput` | | | ✓ | — |
| Spawn: Delete all Scrollback | `Action_ClearSpawn` | ✓ | ✓ | ✓ | `action.clearTarget` |
| Spawn: Display Status Text | `Action_StatusSend` | ✓ | ✓ | | `action.statusText`, `action.statusTarget` |
| Spawn: Focus on Specific Spawn | `Action_SpawnFocus` | ✓ | ✓ | ✓ | `action.spawnPath` |
| Spawn: Next Active Spawn | `Action_NextSpawn` | | | ✓ | — |
| Spawn: Next Spawn in Window | `Action_NextWorld` | | | ✓ | — |
| Spawn: Prev Spawn in Window | `Action_PrevWorld` | | | ✓ | — |
| Spawn: Set Spawn Prefix | `Action_SpawnPrefix` | ✓ | ✓ | | `action.spawnPath`, `action.spawnPrefix` |
| Spawn: Toggle Status Bar Visibility | `Action_StatusBarDisplay` | | | ✓ | — |
| Speech: Speak a given string | `Action_TextSpeak` | ✓ | | | `action.speechString` |
| Text: Copy or Move to Spawn | `Action_TextSpawn` | ✓ | | | `action.spawnPath`, `action.copy` |
| Text: Do Not Trigger Activity Notice | `Action_TextOmitActivity` | ✓ | | | — |
| Text: Gag Line from Logs | `Action_TextOmitLog` | ✓ | | | — |
| Text: Gag Line from Screen | `Action_TextOmitScreen` | ✓ | | | — |
| Text: Highlight Last Matched | `Action_TextHighlight` | ✓ | | | `highlight.foreground`, `highlight.background` |
| Text: Mark line as a specific class. | `Action_LineClass` | ✓ | | | `action.lineClass` |
| Text: Replace Regexp Register With | `Action_Substitute` | ✓ | | | `action.register`, `action.substitution` |
| Window: Close Current Focused Element | `Action_CloseFocused` | | ✓ | ✓ | — |
| Window: Close Current Window | `Action_WindowClose` | | ✓ | ✓ | — |
| Window: Show/Hide Spawn List | `Action_ToggleSpawnList` | | ✓ | ✓ | — |
| Window: Toggle Drag and Drop of Spawns | `Action_ToggleDrag` | | | ✓ | — |
| World: Open MUSH Text Editor | `Action_OpenTextEditor` | | ✓ | ✓ | — |
| World: Open Upload Panel | `Action_UploadpanelOpen` | | | ✓ | — |
| World: Show Notepad | `Action_WorldNotesShow` | ✓ | ✓ | ✓ | — |

Hotkeys and toolbar items both use the UI type, so they offer the same
actions.

## Line actions

These change the line the event fired for, so they only apply to line
events. Changes are visible to later actions and events, and to the
display and logs.

**Text: Gag Line from Screen.** Marks the line so no spawn displays it.
Events still run, and logs still record it unless it's also gagged from
logs. This is the action equivalent of AML's `<gag screen>`.

**Text: Gag Line from Logs.** Marks the line so logs skip it.

**Text: Do Not Trigger Activity Notice.** The line is displayed but
doesn't mark its spawn as having unseen activity.

**Text: Mark line as a specific class.** Sets the line's class
(*expanded*). A line has one class, so the last one set wins. **Text:
Line is Class** and HTML logs use it.

**Text: Highlight Last Matched.** Colors text with the chosen foreground
and background. What it colors depends on the last **Text: Matches
Pattern** match:

| Pattern type | Colored |
| --- | --- |
| begins with, contains | The whole line |
| is | Every occurrence of the pattern |
| matches regexp | Every match of the regex |
| No pattern match in this event | The whole line |

**Text: Replace Regexp Register With.** Replaces regex group N (0 for the
whole match) from the last **Text: Matches Pattern** regex with the
*expanded* text. The ranges come from the match, so a second replacement
in the same event uses offsets that the first may have shifted. One that
no longer fits in the line does nothing. To change several groups, replace
group 0 once with a template that includes the groups to keep. For
`^(\w+) says, "(.*)"`, use `Someone Else says, "%{regexp.2}"`. The
replacement takes the style of the first character it replaces, so colors
inside the match are lost. A blank
replacement deletes the group's text. An action saved by an older version
with no replacement leaves the line alone and
[warns](#configuration-warnings), until its replacement is edited.

**Text: Copy or Move to Spawn.** Also sends the line to the spawn at the
*expanded* path. **Copy** keeps it in its original spawn too, and
**Move** doesn't. Several of these actions add several spawns, but one
copy-or-move flag covers them all, so the last action's choice applies.
The default is **Copy**.
An empty destination is the world's main spawn. A copy to the spawn the
line is already going to is skipped, so the line appears there once. The
world checks this as it writes the line, because spawn patterns run after
events. Copies made by scripts aren't skipped. Until a destination has
been set, the action routes nothing and
[warns](#configuration-warnings). The editor says which applies while the
field is blank, and tabbing through the field doesn't change it.

## Sending and connections

**Connection: Send Text.** Sends the *expanded* text to the event's world
if it's connected. With **Split into multiple lines on semicolon**, each
`;`-separated part of the typed text is sent as its own line. Splitting
happens before variables are expanded, so a `;` in a variable's value,
such as server text in `%{regexp.1}`, stays in its line
([#107](https://github.com/jimcheng256/Atlantis/issues/107)). Older
versions split such values, so the first time an action sends one, the
world shows a status message naming the variables whose values held a
semicolon. New actions
don't split, and actions saved before the setting existed do. There's no
way to escape a literal `;` in the typed text. The text goes straight to the world, so it isn't processed
as a command or alias. `/wait` uses this action for its delayed sends.
Blank text sends a blank line, which is what a new action does until its
text is set. An action saved by an older version with no text sends
nothing until its text is edited. The editor says which applies.

**Input: Repeat Last Command.** Sends the most recent command-history
entry to the world, or beeps if there isn't one.

**Connection: Disconnect** and **Reconnect.** Act on the event's world.
**Disconnect** also cancels a connection in progress.

**Connection: Disconnect All Worlds** and **Reconnect All Worlds.** Act
on every open world.

## Spawns and windows

**Spawn: Display Status Text.** Prints *expanded* text as a status line
in a spawn. The target is *expanded*, and new actions default to
`%{event.spawn}`. A target without the world prefix is resolved within
the event's world. Blank text prints an empty status line.

**Spawn: Delete all Scrollback.** Clears a spawn's scrollback. The target
is *expanded*, and new actions default to `%{event.spawn}`. Unlike
**Display Status Text**, it only finds targets given as full paths: it
builds the world-prefixed path but then looks up the original.

**Spawn: Clear Screen.** Scrolls the event's spawn clear by appending a
screenful of blank lines, like `/clear`.

**Spawn: Focus on Specific Spawn.** Focuses the spawn at the *expanded*
path, trying it as a full path and then within the event's world. Beeps
if not found.

**Spawn: Set Spawn Prefix.** Sets the input prefix for the spawn at the
*expanded* path to the *expanded* prefix. An empty path does nothing. An
empty prefix clears the spawn's prefix. If the spawn isn't open yet, the
prefix applies when it opens.

**Spawn: Close Current Spawn** and **Window: Close Current Focused
Element.** Close the focused spawn. The second closes the key window when
no spawn is focused.

**Spawn: Next Active Spawn.** Focuses the next spawn with unseen
activity. **Next Spawn in Window** and **Prev Spawn in Window** move
through the spawns in the key window. Each beeps if there's nothing to
move to.

**Spawn: Toggle Status Bar Visibility**, **Window: Show/Hide Spawn List**,
**Window: Close Current Window.** Act on the event's spawn or the key
window.

**Window: Toggle Drag and Drop of Spawns.** Flips the global
`lemuria.dragging.disabled` default and prints the new state.

**Spawn: Copy Selected Text to Clipboard** and **to Input Window.** Copy
the spawn's selected output.

## Input window

These act on the event spawn's input field.

- **Input: Clear Input Window.** Empties it.
- **Input: Command History, Previous** and **Next.** Step through the
  world's history, beeping at either end. Stepping back into history
  saves the unsent input, and stepping forward out of it restores that
  input.
- **Input: Copy Contents to Clipboard.**
- **Input: Copy Contents to Command History.** Adds the input to history
  without sending it.
- **Input: Strip Linefeeds.** Replaces line breaks with spaces.
- **Input: Convert Input to MUSH Format.** Turns line breaks into `%r`,
  tabs into `%t`, and each extra space in a run into `%b`.
- **Input: Convert Input from MUSH Format.** Does the reverse.
- **Input: Shrink selected URL.** Replaces a selected `http://` or
  `https://` URL with a TinyURL link, requested over HTTPS with a short
  timeout. If the request fails, it beeps and leaves the input unchanged
  ([#11](https://github.com/jimcheng256/Atlantis/issues/11)).

## Logs

**Log: Open Specific Logfile.** Opens a log of the chosen type at the
*expanded* filename and appends to it. **For spawn** limits it to one
spawn; that path isn't expanded, and unchecking it logs the whole world.
**Log scrollback** first writes existing
scrollback: from every spawn in the world, merged by time, or, with a
spawn set, from the *event's* spawn rather than the configured one.
Without a filename, the action does nothing and
[warns](#configuration-warnings).

**Log: Close All Logs in World.** Closes the event world's logs without
asking.

**Log: Open Logfile Panel** and **Close Logfile.** Show the log panels.
**Close Logfile** closes the only open log directly.

## Scripts and variables

**Script: Execute script function.** Runs the *expanded* source in the
chosen language, with the event state available as `AtlantisState`.
Expansion inserts values into the source without escaping, so server text
in a variable can run as code
([#24](https://github.com/jimcheng256/Atlantis/issues/24)). Pass values
through `AtlantisState` instead. Expansion is kept for compatibility, but
the first time an action whose source contains `%{` runs, the world shows
a status message explaining the risk. Script-registered events do the
same, once for each registration. New actions default to
JavaScript, unless it is turned off in Preferences.

**Script: Set variable.** Sets a variable to an *expanded* value in one
of three scopes:

| Scope | Lifetime | Visible to later actions in the same event |
| --- | --- | --- |
| `temp.` | Until Atlantis quits, shared by all worlds | Yes |
| `worldtemp.` | While the world is open | No |
| `userconf.` | Saved to the character's preferences, or the world's if there's no character | No |

A blank value stores an empty string. With a blank name the action does
nothing, and it [warns](#configuration-warnings) if it has a value.

## Configuration warnings

An action that can't run because of its settings calls
`-[BaseAction warnAboutConfiguration:forState:]`. It shows a status line in
the event's spawn, or the world's main spawn if there is none, and writes
the same message to the system log. Each action warns once until it's
reloaded, so one that runs on every line doesn't repeat it.

## Notifications and sound

**Atlantis: Display Notification.** Posts a Notification Center
notification with an *expanded* title and body. Clicking it focuses the
event's spawn. It was Growl-based before, and old archives using the
`Action_Growl` class name still load. See
[Atlantis notifications](../AtlantisNotifications.md).

**Dock: Request User Attention.** Bounces the Dock icon once if Atlantis
isn't active.

**Atlantis: Beep.** Plays the system alert sound.

**Speech: Speak a given string.** Speaks *expanded* text, interrupting
this action's previous speech. It asks for the voice and rate set in
**System Settings → Accessibility → Spoken Content**.

**Sound: Play Sound.** Plays the chosen audio file, unless this action's
sound is still playing. The file is loaded on first play. It can be a WAV,
AIFF, SND, MP3, AAC, M4A, FLAC or CAF file.

## Application and world

**AddressBook: Open Address Book** and **Open Address Book on Current
World.** Open the Address Book, optionally on the event's world and
character.

**World: Open MUSH Text Editor**, **Open Upload Panel**, **Show Notepad.**
Open those windows for the event's world. **Open Upload Panel** returns
`YES` when its sheet opens, so actions after it don't run.

## Known issues

- **Delete all Scrollback ignores relative spawn names** ([#49](https://github.com/jimcheng256/Atlantis/issues/49)), as
  described above.
- **Copy or Move to Spawn has one copy-or-move flag** for every target
  ([#50](https://github.com/jimcheng256/Atlantis/issues/50)).
- **Replace Regexp Register With uses stale offsets** after an earlier
  replacement ([#51](https://github.com/jimcheng256/Atlantis/issues/51)).
  Replacing group 0 with a template avoids this.
- **`%{event.line}` isn't updated by Replace Regexp Register With**, so
  later actions, and scripts they run, still get the line from before the
  replacement.
- **Open Specific Logfile reads scrollback from the event's spawn**, not
  the configured spawn ([#52](https://github.com/jimcheng256/Atlantis/issues/52)).
- **Perl and Lua are offered for script actions**, but their engines are
  stubs, so those scripts do nothing ([#95](https://github.com/jimcheng256/Atlantis/issues/95)).

`WorldEventActionTests` and `WorldEventEmptyFieldTests` record these.
