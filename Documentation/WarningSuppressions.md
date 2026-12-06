# Warning suppressions

**Register.** Each compiler warning silenced on purpose rather than
fixed is listed here, so it is not counted as resolved. The
[warning workplan's suppression rule](WarningResolutionWorkplan.md#review-and-verification-rules)
applies: owner approval, a `#pragma clang diagnostic` push and pop
around the smallest span, and an inline comment giving the reason and
the removal condition. Remove a row when its suppression is removed.

| Site | Warning | Reason and removal condition |
| --- | --- | --- |
| `Misc/RDMUSHTextView.m`, `styledPasteboardString` | `NSUnarchiver` deprecated | Reads legacy `RDTextType` styled text, which Lemuria's `RDTextView` copy and Atlantis builds before `6a0b39f` write, so pasting spawn output into the MUSH editor keeps its formatting. Added in `6a0b39f` with owner approval. |

The inline comment for the `NSUnarchiver` reader says to remove it once
Lemuria writes the keyed type. Lemuria will be replaced rather than
changed, so in practice the trigger is the
[Lemuria migration plan's](LemuriaMigrationPlan.md#2-spawn-output-editor)
output view redesign. Once Atlantis's own output view copies the keyed
type, the reader is needed only for clipboard data from older builds.
Then decide whether to drop it, and update the comment.
