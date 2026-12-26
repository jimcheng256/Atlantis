# Fixed Atlantis bugs

Open bugs are tracked in
[GitHub issues](https://github.com/jimcheng256/Atlantis/issues). When
one is fixed, add a heading and a one- or two-line summary here that
links the issue and names the fixing commit by its hash. Older entries
without an issue name only the commit.

## Toolbar checks and menu commands leak their event state

The state made for each one was never released
([#131](https://github.com/jimcheng256/Atlantis/issues/131)). It now is.
Fixed in `7209653`.

## Quitting leaves HTML logs unfinished when no world is connected

Logs closed at quit only if a world was still connected
([#130](https://github.com/jimcheng256/Atlantis/issues/130)). Quitting
now closes them all. Fixed in `0100a4a`.

## Choosing a world can connect another one with the same name

Sessions were looked up by path, which both worlds share
([#129](https://github.com/jimcheng256/Atlantis/issues/129)). The World
menu, Address Book and shortcuts now look for the world itself. Fixed in
`f915249`.

## Closing a world that reconnects on disconnect leaves it connected

An event could open a new connection while the session was being removed
([#128](https://github.com/jimcheng256/Atlantis/issues/128)). A closing
session now ignores requests to connect. Fixed in `7a92186`.

## Uploads lose lines while the world is disconnected

Uploads kept reading the file with nowhere to send it
([#127](https://github.com/jimcheng256/Atlantis/issues/127)). A
disconnect now stops them and says so. Fixed in `43e1d5a`.

## Unfinished text is joined to the first line after a reconnect

Text without a newline was kept for the next connection
([#126](https://github.com/jimcheng256/Atlantis/issues/126)). It is now
dropped when the connection ends. Fixed in `ad8983f`.

## A world shortcut opens a second session for an open world

The second session replaced the first in the registry
([#125](https://github.com/jimcheng256/Atlantis/issues/125)). The
shortcut now focuses the open session. Fixed in `7e7566e`.

## Event editor shows a removed event's actions

The selected row number didn't change, so the lists weren't rebuilt
([#124](https://github.com/jimcheng256/Atlantis/issues/124)). They now
follow every removal. Fixed in `2096ac3`.

## Closing a session with many spawns throws partway through

Spawns and sessions were removed or added while being enumerated
([#123](https://github.com/jimcheng256/Atlantis/issues/123)). Atlantis
now works from a copy. Fixed in `857adb9`.

## Renaming a spawn to a name in use drops one of the spawns

Spawns are saved by path, so only one of the two was kept
([#122](https://github.com/jimcheng256/Atlantis/issues/122)). A rename
that would lose a spawn is now refused. Fixed in `223a18a`.

## Quitting loses an unfinished Address Book edit

With no world connected, the text in the focused field wasn't saved
([#121](https://github.com/jimcheng256/Atlantis/issues/121)). Quitting
now commits the open Address Book and Preferences windows first. Fixed
in `87b596a`.

## Removing a world with an open session brings it back

Closing the session saved the world again
([#120](https://github.com/jimcheng256/Atlantis/issues/120)). Saving now
skips removed worlds. Fixed in `727e3ad`.

## Renaming a character to a name in use destroys the other

The renamed character's settings replaced the other's
([#119](https://github.com/jimcheng256/Atlantis/issues/119)). The world
and both editors now refuse the name. Fixed in `dcb3717`.

## Characters split between network reads are garbled

Only worlds that send UTF-8 held back an unfinished character
([#83](https://github.com/jimcheng256/Atlantis/issues/83)). UTF-8,
UTF-16 and the common Asian encodings now do, going by the encoding the
world receives. Fixed in `3851032`.

## Uploaded UTF-8 files arrive garbled

Uploads read every file in an old default encoding, usually Mac Roman
([#60](https://github.com/jimcheng256/Atlantis/issues/60)). They now read
valid UTF-8 as UTF-8, and other files as before. Fixed in `924fd89`.

## The log save panel refuses symbolic links

Choosing a link to a log showed an invalid file name error
([#70](https://github.com/jimcheng256/Atlantis/issues/70), still open for
log permissions). Atlantis now logs to the link's target. Fixed in
`511c09d`.

## A large /sc count hangs Atlantis

Stacked commands sent each part as it was read, with no limit
([#18](https://github.com/jimcheng256/Atlantis/issues/18)). One that adds
up to more than 100 lines now sends nothing and says so. Fixed in
`50a2cb2`.

## Grabbed text loses a character or crashes

Grab and FugueEdit always dropped the last character, even when the text
had no newline yet, and a prefix with nothing after it crashed
([#22](https://github.com/jimcheng256/Atlantis/issues/22)). Fixed in
`3250e87`.

## "Is" event conditions never match a server line

Server lines keep their newline, so an "is" condition couldn't equal one
([#47](https://github.com/jimcheng256/Atlantis/issues/47)). Spawn
patterns still need the exact text. Fixed in `b3384da`.

## Characters stop following their world's keepalive

Saving a character's settings copied the world's keepalive into the
character ([#76](https://github.com/jimcheng256/Atlantis/issues/76)).
Characters now always use their world's. Fixed in `bf96dd8`.

## Closed worlds ignore their saved sort priority

The code that read a closed world's saved priority could never run, so
its placeholder always sorted as 0
([#15](https://github.com/jimcheng256/Atlantis/issues/15)). Fixed in
`4577eb2`.

## World Idle events fire as a world connects

Idle time was measured from before the connection until Atlantis recorded
it ([#96](https://github.com/jimcheng256/Atlantis/issues/96)). Fixed in
`2a170b6`.

## MCP Local Editors outlive their world

An editor stayed open, and in memory, after its world closed
([#78](https://github.com/jimcheng256/Atlantis/issues/78)). It now closes
too, unless it holds unsent text. Fixed in `4269701`.

## MCP Local Editor loses an edit sent while disconnected

Send did nothing, without a message, when the world wasn't connected
([#79](https://github.com/jimcheng256/Atlantis/issues/79)). The editor
now says so and keeps the text. Fixed in `1b7a2a9`.

## Scripts lose tooltips and carriage returns in a line

A script that wrote `event.script.lineAML` back cut short tooltips
containing `<` or `>` and dropped carriage returns, part of
[#42](https://github.com/jimcheng256/Atlantis/issues/42). Fixed in
`7bb0166`.

## Address Book edits a world other than the selected one

At first launch, and after an import, the list could highlight one world
while the editor showed another
([#90](https://github.com/jimcheng256/Atlantis/issues/90)). Fixed in
`e9de8cf`.

## A spawn's log starts with another spawn's scrollback

Open Specific Logfile wrote the scrollback of the spawn the event fired
in, not the one chosen in **For spawn**
([#52](https://github.com/jimcheng256/Atlantis/issues/52)). Fixed in
`d873400`.

## Choosing a broken sound file silences an action

A Play Sound action lost its working sound when the new file couldn't be
played ([#58](https://github.com/jimcheng256/Atlantis/issues/58)). It now
keeps the old sound and shows a message. Fixed in `4380be9`.

## MUSH editor exports lose or spread colors

A second run of the same color exported plain with `ansi()`, and colors
spread into the plain text after them with `%c` and `%x` codes
([#17](https://github.com/jimcheng256/Atlantis/issues/17)). Fixed in
`c26f075`.

## HTML logs show control characters as curly quotes

HTML logs turned four control characters into curly quotes, and never
converted real ones
([#31](https://github.com/jimcheng256/Atlantis/issues/31)). Fixed in
`716b1e5`.

## Negating a condition without settings fails

Choosing a condition without settings inside a Negated Condition threw an
exception and left the event editor half updated
([#110](https://github.com/jimcheng256/Atlantis/issues/110)). Fixed in
`45cbc63`.

## The RhostMUSH setting turns itself off

World Formatting never loaded the saved RhostMUSH checkbox, so the next
save turned it off ([#74](https://github.com/jimcheng256/Atlantis/issues/74)).
It now loads the saved value and keeps it. Fixed in `b0fc592`.

## Editing a new highlight can crash Atlantis

Saving any other setting for a world while a new highlight's pattern was
being typed reloaded the list without it, and finishing the edit crashed
([#71](https://github.com/jimcheng256/Atlantis/issues/71)). The list now
reloads only when the saved highlights change. Fixed in `37f31b1`.

## Preferences without a version are deleted at launch

A preferences file with no saved version was taken for a very old install
and deleted ([#14](https://github.com/jimcheng256/Atlantis/issues/14)). Its
settings are now kept, and only missing startup defaults are filled in.
Fixed in `55b4cd6`.

## MCP messages can be spoofed

The MCP session key was the connection time in seconds, and MCP 1.0
`#$# edit` requests needed no key, so another player could send MCP
messages or open a local editor
([#28](https://github.com/jimcheng256/Atlantis/issues/28)). The key is now
random for each connection, and legacy edits need a world setting. Fixed in
`e460360` and `b083e43`.

## Send Text splits server text into extra commands

With splitting on, a semicolon in an expanded value, such as a regexp
capture of another player's text, split it into extra commands
([#107](https://github.com/jimcheng256/Atlantis/issues/107)). Only the
typed text is split now. Fixed in `7d98f81`.

## Quoted alias options break later options

After a quoted value, the next unquoted one ran to the end of the line
and `command.data` was lost
([#45](https://github.com/jimcheng256/Atlantis/issues/45)). A quoted value
now ends at its closing quote. Fixed in `6670da6`.

## Unchecking For spawn in Open Specific Logfile keeps the spawn

The checkbox only disabled the field, so the log was still limited to
the spawn typed there
([#94](https://github.com/jimcheng256/Atlantis/issues/94)). Unchecking it now
logs the whole world. Fixed in `3dc9d18`.

## Send Text's split checkbox does nothing

The checkbox wasn't connected, so it always showed checked and clicking
it changed nothing
([#93](https://github.com/jimcheng256/Atlantis/issues/93)). It now shows and
changes the action's setting. Fixed in `4a1811e`.

## Disabled world aliases still run

Only global aliases checked whether they were enabled, so a disabled
world alias ran and hid an enabled global one
([#46](https://github.com/jimcheng256/Atlantis/issues/46)). Disabled aliases
are now skipped, and the unknown command message mentions them. Fixed in
`698f57f`.

## Blank event action fields behave differently once edited

Tabbing through a blank field changed what Send Text and Copy or Move to
Spawn did, and other actions printed `(null)`
([#97](https://github.com/jimcheng256/Atlantis/issues/97)). Blank fields
now have defined behavior, explained in the editor. Fixed in `f94d91d`
and `b24193e`.

## New event conditions and actions lose their defaults

The event editor created items without running `-init`, so timers and
idle conditions started at 0 seconds and some new actions did nothing
([#12](https://github.com/jimcheng256/Atlantis/issues/12)). New items now
get their defaults, and saved ones keep their values. Fixed in
`eb54a05`.

## Replace Regexp Register With throws without a replacement

A replacement that was never set threw
([#82](https://github.com/jimcheng256/Atlantis/issues/82)). New actions
delete the matched text, and saved ones without a replacement leave the
line alone and warn. Fixed in `b881c74`.

## Set Variable throws on a missing name or value

Storing a name or value that was never set threw and skipped the rest of
the event ([#81](https://github.com/jimcheng256/Atlantis/issues/81)). A
blank value is now an empty string, and a blank name stores nothing.
Fixed in `f7431ea`.

## Variable: Matches Pattern throws for short unset names

Unset variables with names shorter than `command.` threw while the event
was evaluated
([#44](https://github.com/jimcheng256/Atlantis/issues/44)). The condition is
now false. Fixed in `962a406`.

## Hosted tests write to the regular Atlantis profile

Tests started from Xcode saved blank worlds and window settings in the
regular profile
([#101](https://github.com/jimcheng256/Atlantis/issues/101)). Atlantis
now refuses to host tests without isolated data, and the smoke runner
removes the files its runs create. Fixed in `34faaf9`.

## Script AML throws when no default text color is saved

A profile has no default text color until the user saves one, and the
AML parser passed the missing color into an attribute dictionary
([#91](https://github.com/jimcheng256/Atlantis/issues/91)). It now falls
back to the world's 80% gray. Fixed in `088778a`.

## stringAsAML emits stray style tags for text without a font

Runs without a font read uninitialized bold and italic flags
([#41](https://github.com/jimcheng256/Atlantis/issues/41)). They now
serialize as plain. Fixed in `347ac6d`.

## AML color tags throw on missing or invalid arguments

Color tags with no argument, `<color -1>` or `<bg -1>` with nothing to
restore, and short hex codes threw
([#40](https://github.com/jimcheng256/Atlantis/issues/40)). The parser
now ignores or falls back, and the script bridge reports them as
validation errors (`6967325`). Fixed in `ab38303`.

## Unterminated AML tag throws NSInvalidArgumentException

A `<` with no closing `>` built an out-of-range substring
([#20](https://github.com/jimcheng256/Atlantis/issues/20)). It is now
shown as text, and scripts get a validation error (`6967325`). Fixed in
`ee5fe92`.

## Address Book asserts on load over its first responder

The nib set the window's `initialFirstResponder` to the controller,
which AppKit rejects on every load. It now focuses the world list
([#89](https://github.com/jimcheng256/Atlantis/issues/89)). Fixed in
`45e4150`.

## Closing a reopened world window asserts in NSToolbar

Removing toolbar items on close also hit an earlier, leaked toolbar
with the same window UID, which asserted and left the window half
closed ([#84](https://github.com/jimcheng256/Atlantis/issues/84)).
Fixed in `db098bf`.

## MUSH Text Editor loses startup objects and reads ivars after deallocation

`init` discarded the objects `awakeFromNib` created, and `dealloc` read
ivars after `[super dealloc]`. Fixed in `2976313`.

## MUSH editor cursor rebuild leaks its copied image

`recolorCursor` never released its copy of the I-beam image. Fixed
in `2976313`.

## Relative log paths create directories at the filesystem root

A relative log filename created parent folders under `/` but opened the
file relative to the working directory. Relative paths now resolve
under the profile's log directory (`4eba617`).

## Events and Aliases can keep editing a replaced collection

When preferences replaced a tab's collection, its embedded editor kept
editing the old one, so edits were lost on save (`e012d06`).

## World Variables can restore removed preferences

The tab wrote back variables removed by a script while it was open.
Fixed in `39a347e`.

## Opening Spawn preferences can reset status bar visibility

Opening and closing Spawn preferences reset hidden status bars to
visible. Fixed in `f15397e`.

## World Defaults commits reset global status bar and codepage

The global World Defaults commit reset the global status bar and
high-bit encoding. Fixed in `5f89c5c` and `f15397e`.

## Spawns can undo runtime status bar toggles

An open Spawns tab wrote back a status bar visibility toggled at
runtime. Fixed in `f15397e`.

## Info tab switch can save the old description

Switching tabs could save the previous description when the website
also changed. Fixed in `9e916f8`.

## Events and Aliases can restore removed collections

The tabs wrote back event and alias collections removed while they were
open. Fixed in `39a347e`.

## Spawns loses main view settings without a spawn dictionary

Without a spawn dictionary, Spawns saved default main view weight,
activity and line limit over the saved values. Fixed in `f15397e`.

## Rebuilding the Address Book can crash on a world without a UUID

Assigning a missing UUID during a rebuild reloaded the outline with
released records. Fixed in `996b1fe`.

## Action Picker can update an event removed while its sheet is open

The legacy picker sheet added an action to an event removed while it
was open. `2c94e7c` removed the legacy sheets.

## Event Editor delegate retain cycle

`EventEditor` retained its delegate, keeping world tabs and editors
alive. Fixed in `4b7f5fd`.

## World configuration retains its tabs after teardown

The configuration editor held extra references to its pages. Fixed
in `4d0ef08`.

## Removing an Address Book world leaves its editor visible

Removing a world left its editors in the configuration. Fixed in
`4d0ef08`.

## Toolbar Search uses an incompatible AppKit command callback

`RDTextField` overrode a `BOOL` text view delegate method with a `void`
return. Fixed in `cdb22f5`.

## Toolbar Search can act on a different window

Search items were keyed by the active window, so one window's search
could act on another (`f156a77`).

## Closed windows leave toolbar views cached

Search and World Status kept their views after a window closed
(`90084f4`, then `bb8b8f8`).

## Registering a scripted global hotkey calls a missing initializer

The scripting bridge called a nonexistent `PTHotKey` initializer. Fixed
in `dc5450a`.

## Outgoing URLs lose their last character at the end of a command

[#64](https://github.com/jimcheng256/Atlantis/issues/64): autoshrink
left the last character of a URL at the end of a command behind the
short link. Fixed in `49ef96d`.

## Restore saved codepages with high-bit IDs

[#16](https://github.com/jimcheng256/Atlantis/issues/16): encodings with
IDs above `INT_MAX` were read as signed and saved back as autodetect.
Fixed in `22db6f8` and `5f89c5c`. Decoding across reads remains in
[#83](https://github.com/jimcheng256/Atlantis/issues/83).

## Validate world archive roots before startup sorting

[#19](https://github.com/jimcheng256/Atlantis/issues/19): a non-world
`.awd` archive crashed startup. Fixed in `fd54d90`.

## Limit clickable schemes in incoming links

[#32](https://github.com/jimcheng256/Atlantis/issues/32): world output
linked any registered URL scheme. Only `http`, `https` and `mailto`
are linked since `a2024d2`. The wider policy is
[#63](https://github.com/jimcheng256/Atlantis/issues/63).

## Account for App Transport Security in URL shortening

[#34](https://github.com/jimcheng256/Atlantis/issues/34): shortening
used plain HTTP. One HTTPS helper replaced it in `9daa32a`.

## Align Variable Match menu labels with their match types

The **contains** and **is** menu labels were swapped. Fixed in
`eb861fd`; review conditions saved under the old labels.

## Restore the Active Spawn condition selector

The Active Spawn condition loaded the Specific Spawn view. `2e9d04b`
restored its pop-up.

## Handle missing Copy or Move to Spawn destinations

An unset destination raised `NSInvalidArgumentException`. `cf598f8`
skips routing and alerts once per launch.

## Scrollback progress requires a key window

Opening a scrollback log without a key window raised an exception. Fixed
in `7e60470`.

## Preserve the destination when canceling scrollback log export

Canceling a scrollback export left a partial or replaced log. Fixed in
`9b60a43`; output is now staged until export succeeds.

## Preserve the toolbar icon when a selected file is invalid

[#57](https://github.com/jimcheng256/Atlantis/issues/57): a non-image
file replaced the toolbar icon. Fixed in `efd9468`.

## Keep spawn removal bound to the confirmed record

Collapsing a folder while the removal sheet was open could delete the
wrong spawn. Fixed in `e3d4574`.

## Release the Play Sound configuration view after editor teardown

The Sound action's view outlived the action and editor. Fixed in
`d134332`.

## Open an upload file before starting its timer

Uploading a missing file crashed on the first timer tick (`4be7a36`).

## Outgoing 0xFF bytes aren't escaped as IAC IAC

[#23](https://github.com/jimcheng256/Atlantis/issues/23): an outgoing
0xFF byte went out unescaped, and `findCharInBlock` read past its
buffer. Fixed in `cb340b6`.

## Telnet parser loses state when a sequence is split across reads

[#26](https://github.com/jimcheng256/Atlantis/issues/26): negotiation
split over reads leaked bytes and went unanswered. The parser now keeps
its state across reads. Fixed in `e5ef547`.

## MCCP decompressor state leaks on disconnect and dealloc

[#27](https://github.com/jimcheng256/Atlantis/issues/27): the inflate
stream is now ended on every teardown. Fixed in `4784a12`.

## HTTP CONNECT request is malformed

[#29](https://github.com/jimcheng256/Atlantis/issues/29): the request
now uses CRLF, a `Host` header and IPv6 brackets. Fixed in `4a71c58`.

## HTTP proxy responses aren't buffered, and proxy type 4 is unresolved

[#9](https://github.com/jimcheng256/Atlantis/issues/9): the proxy
response is buffered until its headers end, a rejection shows its status
line, and a stored type 4 loads as HTTP. Fixed in `4a71c58`.

## SSL worlds connect in plaintext through an HTTP proxy

[#25](https://github.com/jimcheng256/Atlantis/issues/25): the login went
to the proxy unencrypted. Such worlds are now refused before connecting.
Fixed in `bee2b49`.

## Delayed login sends can reach a later connection

[#37](https://github.com/jimcheng256/Atlantis/issues/37): delayed login
lines and the `charlogin` event are dropped if their connection is gone.
Fixed in `9eb7607`.

## /wait skips sends that come due in the same tick

[#53](https://github.com/jimcheng256/Atlantis/issues/53): every due
`/wait` item now runs in the same tick, and a disconnect cancels pending
items with a message. Fixed in `a06ec69`.
