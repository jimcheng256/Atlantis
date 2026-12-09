# AML: Atlantis Markup Language

AML is a small tag language for formatted text. Scripts use it to write
styled output to spawns, set a spawn's status bar, and read or replace the
line that triggered an event. AML looks like HTML but is not parsed as
HTML. Read the rules below before assuming any HTML behavior carries over.

Atlantis 0.9.7 added AML in February 2007. The `<class>`, `<tooltip>`, and
`<gag>` tags and status bar support came later in 2007. Until this page
was written, the only documentation was the changelog and comments in the
Perl and Lua modules.

The implementation is a category on `NSAttributedString` in
[`Extensions/NSAttributedStringAdditions.m`](../../Extensions/NSAttributedStringAdditions.m):

- `initWithAML:forWorld:` and
  `initWithAML:forWorld:withFont:withDefaultFG:withDefaultBG:` parse AML
  into an attributed string.
- `stringAsAML` converts an attributed string back to AML.

`AMLValidator` checks AML for problems before it is parsed. See
[Validation](#validation).

A [design proposal](StyledTextProposal.md) describes a structured
replacement for script use.

## Where AML is used

| Purpose | JavaScript | Perl | Lua |
| --- | --- | --- | --- |
| Append to a spawn | `ScriptBridge.appendAMLToSpawnInWorld(aml, spawn, world)` | `Atlantis::DisplayOnSpawn($spawn, $aml)`, `$spawn->output($aml)` | `Atlantis:displayText(spawn, aml)` |
| Replace the event line | `ScriptBridge.replaceEventLineInSession(aml, session)` | `Atlantis::ReplaceEventLine($aml)` | `Atlantis:replaceLine(aml)` |
| Set status bar text | `ScriptBridge.setStatusBarTextForSpawnInWorld(text, spawn, world)` | `Atlantis::SetStatusbarText($spawn, $aml)`, `$spawn->setStatusbarText($aml)` | `Atlantis:setStatusText(spawn, text)` (broken, see [Known issues](#known-issues)) |
| Read the event line | `AtlantisState["event.script.lineAML"]` | `$Atlantis::StateData{'event.script.lineAML'}` | `AtlantisState["event.script.lineAML"]` |

All three write paths parse AML. The JavaScript guide describes the status
bar call as taking text, but its argument is AML too
([#21](https://github.com/jimcheng256/Atlantis/issues/21)).

The paths differ in their defaults:

- **Spawn output and line replacement** start from the world's font
  (`atlantis.formatting.font`), default text color
  (`atlantis.colors.default`), background (`atlantis.colors.background`),
  and paragraph style. Until a default text color is saved, text starts
  in the same 80% gray that Atlantis uses for server text
  ([#91](https://github.com/jimcheng256/Atlantis/issues/91)).
- **Status bar text** starts from the small system font, black text, and no
  background.
- **Spawn output** adds a trailing newline if the result doesn't end with
  one, and timestamps the line.
- **Line replacement** timestamps the line but adds no newline. Server
  lines reach events with their trailing `\n`, and `event.script.lineAML`
  includes it. Keep the newline when you build a replacement; without it,
  the replaced line runs into the next one.
- A replacement that parses to no text is ignored, and the original line
  stays.

`event.script.lineAML` is set when an event starts and updated whenever the
line is replaced. It's available only to scripts.

## Syntax

AML is plain text with tags in angle brackets. Text outside tags is copied
through with these five entities decoded:

| Entity | Character |
| --- | --- |
| `&lt;` | `<` |
| `&gt;` | `>` |
| `&amp;` | `&` |
| `&quot;` | `"` |
| `&apos;` | `'` |

No other entity is recognized. `&nbsp;`, `&#65;`, and the like stay as
literal text. A bare `>` in text is fine. A bare `<` starts a tag, so
escape it as `&lt;`. A `<` with no `>` after it is shown as text, from
the `<` to the end, with entities decoded and the current formatting
([#20](https://github.com/jimcheng256/Atlantis/issues/20)); scripts get a
validation error for it instead. Newlines in text are kept as-is.

A tag runs from `<` to the next `>`. There are no quoted attributes, so a
tag's argument can't contain `>`. The tag name is case-insensitive.

The argument starts after **exactly one space**. Two spaces give an empty
argument, and a tab makes the tag unrecognized. Unknown tags, including
`<br>`, `<br/>`, and `<p>`, are dropped silently. The text around them
still appears.

Tags don't nest. Each one changes the current formatting state, which
applies to all following text until another tag changes it. Nothing needs
to be closed at the end of the string.

## Tag reference

### Text color

| Tag | Effect |
| --- | --- |
| `<ansi N>` | Text color from the world's 16-color ANSI palette, where N is 0–15 (8–15 are the bright colors). `-1` restores the default text color. Out-of-range values are ignored. Non-numeric values read as 0. |
| `<ansi_bg N>` | Background from the ANSI palette, with the same rules. `-1` restores the default background. In status bar text there's no default background, so `-1` leaves the current one. |
| `<color #RRGGBB>` | Text color from a six-digit hex code. The `#` is optional. |
| `<color -1>` | Restores the last `<ansi>` palette color. If no `<ansi>` from 0 to 15 came first, or the last one was outside the palette, it restores the default text color. |
| `<bg #RRGGBB>` | Background from a hex code. |
| `<bg -1>` | Restores the last `<ansi_bg>` palette color, or the default background if none was set or the last one was outside the palette. |

These four tags need an argument. Without one, as in `<ansi>` or the
closing form `</ansi>`, the tag is ignored
([#40](https://github.com/jimcheng256/Atlantis/issues/40)).

Hex codes must have six digits. A tag with a shorter code, such as `#fff`
or `red`, is ignored. A longer code uses its first six characters. A
six-letter name like `orange` parses as garbage hex, because characters
that aren't hex digits count as 0. Scripts get a validation error for
anything other than six hex digits.

### Style

| Tag | Effect |
| --- | --- |
| `<b>`, `</b>` | Bold on or off |
| `<i>`, `</i>` | Italic on or off |
| `<u>`, `</u>` | Single underline on or off |

These are switches, not counted nesting. `<b><b>x</b>y` leaves `y`
unbold. A closing tag when the style is already off does nothing. Bold
and italic use the base font's bold and italic variants, so they only
show if the font has them.

### Links

`<link URL>` makes the following text a link, and `</link>` ends it. The
URL is everything after the first space, including any later spaces. It
isn't entity-decoded, so write `&` directly. `<link>` with no URL ends any
open link. The link is stored as a string, and the spawn's normal link
handling opens it.

### Whole-line tags

These tags set properties of the entire result, wherever they appear in
the string. They take effect only if the result contains at least one
character. AML that is only line tags produces nothing.

| Tag | Effect |
| --- | --- |
| `<class NAME>` | Sets the line class (`RDLineClass`). The **Line class** event condition matches on it. HTML logs add it as a CSS class on the line's `<div>`. If several appear, the last one wins. The value isn't entity-decoded. |
| `<tooltip TEXT>` | Adds a hover tooltip line. Repeat the tag for more lines. Tooltips appear under the line's timestamp. TEXT is entity-decoded, so write `&gt;` for `>`. |
| `<gag log>`, `<gag screen>`, `<gag log screen>` | Omit the line from logs, from the screen, or from both. Words can appear in any order and in any case. Unknown words are ignored. |

Atlantis uses the line classes `console` for its own status messages and
`localEcho` for echoed input. Log replay skips `console` lines, and HTML
logs already put every line in the `mushText` class. Avoid those three
names for your own classes.

## Validation

[`Extensions/AMLValidator.swift`](../../Extensions/AMLValidator.swift)
checks AML before it is parsed. It splits tags the way the parser does:
a tag runs from `<` to the next `>`, a leading `/` marks a closing form,
the rest is split on single spaces, and the first part is the tag name,
in any case. Text outside tags isn't checked.

Each problem has a rule and a severity. An **error** means the AML can't
be used as written. A **warning** means the parser accepts it but
probably not as intended. Each tag reports at most one problem, the
first that applies.

| Rule | Severity | Found when |
| --- | --- | --- |
| `unterminated-tag` | Error | A `<` has no `>` after it ([#20](https://github.com/jimcheng256/Atlantis/issues/20)). |
| `missing-argument` | Error | `<ansi>`, `<ansi_bg>`, `<color>` or `<bg>` has no argument, including closing forms such as `</ansi>` ([#40](https://github.com/jimcheng256/Atlantis/issues/40)). |
| `invalid-palette-index` | Error | The argument of `<ansi>` or `<ansi_bg>` isn't a whole number: an optional `-` and digits only. |
| `invalid-color-code` | Error | The argument of `<color>` or `<bg>` is neither `-1` nor six hex digits with an optional `#`. This includes an empty argument from two spaces after the tag name. |
| `unknown-tag` | Warning | The tag name isn't one the parser handles. The parser drops the tag. |
| `palette-index-out-of-range` | Warning | `<ansi>` or `<ansi_bg>` has a whole number outside -1 to 15. The parser ignores the tag. |
| `extra-arguments` | Warning | `<ansi>`, `<ansi_bg>`, `<color>` or `<bg>` has more than one argument. The parser uses the first. |
| `empty-argument` | Warning | `<ansi>` or `<ansi_bg>` is followed by two spaces, giving an empty argument that reads as color 0. |
| `no-palette-color-to-restore` | Warning | `<color -1>` comes before any `<ansi>` from 0 to 15, or after an `<ansi>` outside that range. Or `<bg -1>` comes after an `<ansi_bg>` outside 0 to 15. |

The range checks assume the 16-color world palette. `<link>`,
`<tooltip>`, `<class>` and `<gag>` aren't checked beyond their names.

`<BR/>`, written exactly that way in any case, is accepted without a
warning even though the parser drops it. Atlantis itself writes it in
`event.script.lineAML` for each carriage return
([#42](https://github.com/jimcheng256/Atlantis/issues/42)), so a script
that passes that value back unchanged shouldn't be warned. The validator
checks for it explicitly, so the exemption can be removed when #42 is
fixed.

Offsets in messages count UTF-16 units from the start of the string,
which match JavaScript string indexes. A message reads like:

```text
AML error at offset 6: <color red> needs -1 or a six-digit hex color such as #FF8000.
```

### What scripts see

The three script bridge calls that take AML check it before parsing:
`appendAMLToSpawnInWorld`, `replaceEventLineInSession` and
`setStatusBarTextForSpawnInWorld` (`ScriptBridge -validateAML:forCall:spawnPath:inWorld:`).

- **Warnings** are written to the system log, prefixed with the call's
  name, and the AML is used.
- **An error** stops the call before it changes anything. The bridge
  throws a JavaScript `Error` in the calling script, which stops the
  script unless it catches the error, and writes the message as a console
  line (`%% `, line class `console`). The line goes to the call's target
  spawn if it exists, otherwise the event's spawn (`event.spawn`),
  otherwise the world's main spawn. The call never creates a spawn to
  show an error. When the bridge is called outside JavaScript and no
  spawn can be found, the message goes to the system log.

The error message names the call:

```text
appendAMLToSpawnInWorld: AML error at offset 5: <color red> needs -1 or a six-digit hex color such as #FF8000.
```

`ScriptBridgeAMLTests` covers each call and each fallback.
`ScriptAMLFunctionalTests` covers the whole chain: it sets up a world event
through the World Events editor's controls, sends the triggering line from
the loopback fixture, and checks the script's `Error`, the console line,
and the unchanged spawn, status bar or event line. It connects a real
world, so it runs only under the [smoke runner](../Testing.md#smoke-runner).
Scripts can't build text without a font, so the `stringAsAML` fix for
[#41](https://github.com/jimcheng256/Atlantis/issues/41) is covered only by
`AMLParserTests`.

To change a rule's severity, edit `AMLRule.severity` and the table above.
`AMLValidatorTests` covers every rule and checks the severities against
this table.

## Example

```js
const aml =
  "<class loot><tooltip Picked up at 14:02>" +
  "<ansi 11><b>Loot:</b><ansi -1> 3 gold &amp; a " +
  "<link https://wiki.example/rope><u>rope</u></link>\n";

ScriptBridge.appendAMLToSpawnInWorld(aml, "loot", AtlantisState["world.name"]);
```

This prints a bright yellow, bold `Loot:` followed by default-colored text
with an underlined link. The line gets the `loot` class and a tooltip.

## Converting text to AML

`stringAsAML` produces the AML that `event.script.lineAML` holds. It
writes:

- `<class>`, `<gag>`, and `<tooltip>` tags first, taken from the first
  character's attributes only.
- `<ansi N>` and `<ansi_bg N>` wherever the stored palette index changes,
  with `-1` for no index.
- `<b>`, `<i>`, and `<u>` switches. Text with no font attribute counts
  as neither bold nor italic
  ([#41](https://github.com/jimcheng256/Atlantis/issues/41)).
- `<link URL>…</link>` around each linked run.
- Text with the five entities escaped. Each `\r` becomes `<BR/>`.

The round trip isn't lossless. Expect these differences when you modify
`lineAML` and pass it back:

- **Colors:** only the 16 ANSI palette colors survive. Server text in
  256-color or truecolor, and text colored with `<color>` or `<bg>`,
  comes back in the default color. Highlights that change color without
  setting a palette index are dropped too.
- **Carriage returns:** `\r` is written as `<BR/>`, which the parser drops.
- **Tooltips:** tooltip text is written unescaped. A tooltip containing
  `>` or `<` is cut short when it's parsed again, and its remainder
  appears in the line as text.
- **Links:** a URL containing `>` breaks the tag.
- **Line properties:** whole-line properties set only on later characters
  are lost.
- **Other attributes:** fonts other than the world font, underline styles
  other than single, strikethrough, and other attributes don't survive.

## Known issues

The parser no longer throws on malformed AML. `AMLParserTests` covers its
fixes, and the [validation](#validation) tests cover what scripts see. One
known issue remains:

| Input or call | Result |
| --- | --- |
| Lua `Atlantis:setStatusText` | Calls `setStatusBarText_forSpawn`, which `ScriptBridge` doesn't implement. The bridge selector is `setStatusBarText:forSpawn:inWorld:`. Found by code inspection. |

