# Application preferences

`RDAtlantisMainController` registers six panes in startup order and calls
`showPreferences` from its existing Preferences action.
`AtlantisPreferenceController.h` exposes the Swift window controller to
Objective-C through the generated interface. The runtime class and the existing
`init`, `addPane:`, `showPreferences`, and `changeFont:` selectors remain available.

The controller owns the native window and toolbar, the `preferencesWindowFixedSize`
autosave key, and pane selection. `PreferencesPaneHost` wraps the active
pane's view in SwiftUI. The form panes return SwiftUI hosting views. World
Defaults, Hotkeys, and Toolbar Events return the existing AppKit editor views
with their controls and resource connections.
The window opens at the World Defaults content size of 900 × 700 points
unless a frame has been saved under the current autosave key. The new key
starts fresh because the old key stored automatically resized frames.
Switching panes preserves the window frame. Font actions go to the active
root view or selected tab content. Closing commits every registered pane.
A toolbar selection commits the previous toolbar-selected pane. The first
toolbar selection after window creation skips the initial pane's commit, as
in the original controller. Reopening reuses the same window and pane.

## Pane migration seams

Each pane implements `preferencePaneName`, `preferencePaneImage`,
`preferencePaneView`, and `preferencePaneCommit` in
`Preferences/Application/AtlantisPreferencePane.h`.

| Pane | View and Interface Builder connections | Commit |
| --- | --- | --- |
| General | SwiftUI groups in `GeneralPreferences.swift`. The former `_rdConfigView` is now a hosting view. Former checkbox outlets use option bindings, the beep popup uses a picker, and the URL length field saves on submit or focus loss. Shortcut and badge bindings retain their live callbacks. Experimental stores a global JavaScript scripting toggle that the main controller reads at launch. | Synchronizes user defaults. |
| Network | SwiftUI form in `NetworkPreferences.swift`. Picker selection replaces `_rdProxyType`, toggles replace the performance outlets, and focus tracking replaces the proxy-field key-view chain and editing delegate. Loading the pane rewrites the legacy HTTP proxy type 4 to 3 ([#9](https://github.com/jimcheng256/Atlantis/issues/9)). | Synchronizes user defaults. |
| World Defaults | The Swift `WorldDefaults` adapter returns `WorldConfigurationEditor.configView`, an AppKit tab view whose child editors own their own resources and outlets under `Preferences/World`. | Calls `commitAll` on the world editor. |
| Hotkeys | `HotkeyPreferences.initForCollection:` takes the shared collection and returns its event editor's `editorView`. Add Hotkey and editing an existing shortcut use the bundled `PTKeyComboPanel` sheet. The sheet applies the captured shortcut on OK and cancels when its parent window closes. | Archives the collection to `hotkeys.akb`. |
| Toolbar Events | `ToolbarEventPreferences.initForEvents:` takes the shared collection and returns its event editor's `editorView`. The Swift delegate routes event creation and picker callbacks to the shared event editor. | Calls `saveToolbarEvents` on the main controller. |
| Windowing | SwiftUI form in `WindowingPreferences.swift`. Pickers replace the grouping and navigator-style outlets. Toggle bindings preserve the native display, icon refresh, and spawn status callbacks. | Synchronizes user defaults. |

The original form XIBs wired outlets and key-view links. Their owners
configured control targets, actions and delegates in `preferencePaneView`.
See the original classes and XIBs in Git history for individual hookups. A pane can
adopt SwiftUI by returning an `NSHostingView` through the same protocol
and retaining its existing commit callback until its callers are migrated.

`EventEditor` owns the top-level objects from its nib and holds a typed,
zeroing weak delegate. The World Events and Aliases tabs own their editors
and serve as their delegates. The Hotkeys and Toolbar Events panes own
their editors and their Swift delegates directly. Both Lemuria chain views
retain a forwarding target that weakly references the editor.

When world preferences replace an Events or Aliases collection, the tab
passes that collection to its embedded editor after adopting it for
saving. The editor reloads the table and refreshes its action and
condition details from the resulting selection.

Spawn reloads, inline Highlight edits, and World Event and Alias menu
selections call the same selection refresh methods as their AppKit
selection delegates. The Event Editor's Add Action and Add Condition
menus apply the choice to the currently selected event.

## Tests

Run the `Atlantis` scheme's hosted `AtlantisTests` target in Xcode.
`AtlantisPreferenceControllerTests` uses spy panes to exercise toolbar
actions and window lifetime without writing real pane preferences. It covers
the Objective-C selectors, lazy pane loading, window dimensions and autosave
name, commit timing, reopening, and font action routing.

The hosting smoke test loads all six pane views, switches through them
using the native toolbar, and checks attachment and size. It substitutes spy
commit callbacks to avoid writing the application's hotkey and toolbar event
archives. A separate hosted text-field test verifies that resizing preserves
the original field editor and text selection.

The pane test classes cover defaults mappings and live callback dispatch,
world editor tab order and commit forwarding, and event collection edits.
The archive tests write to temporary files. Hotkeys verifies decoding with
the app's legacy loader. Toolbar Events verifies the pane's save callback
with the same collection format used by the unchanged application save path.

The application smoke test opens Preferences, creates a hotkey from the
Hotkeys pane, edits it through the key column's double-click action, and
reads back each saved shortcut from the disposable profile. Run it with
the [staged smoke runner](WarningResolutionWorkplan.md#automated-application-smoke-tests).

See the [six-pane workplan](PreferencePaneWorkplan.md) for pass order and regression targets.

## Address Book formatting defaults

Font changes in the Address Book are forwarded to the selected
configuration page when its view implements the font action. The
connection status column has a fixed width.

In **Formatting → Color Mapping**, **Use defaults** removes the selected
world or character's local color and intense-color bolding overrides. The
editor immediately displays the inherited values. The color wells and
bolding checkbox keep their normal appearance while inherited values are
active. Clicking a locked control shows a hint to uncheck **Use defaults**
to configure a custom color mapping. The hint closes after about five seconds
or when you turn off **Use defaults**. Turning off defaults makes the displayed
values editable again.

## Address Book removal confirmation

The Address Book asks for confirmation before removing a world or character.
On confirmation, it removes the affected configuration tabs and releases their
cached editors while the preferences still exist for final commits. Each page
then unregisters from preference notifications and releases its preference
reference so deferred AppKit releases cannot commit again. Removing a world
does this for all of its characters before deleting the archive. The last
world leaves an empty configuration area. Hosted tests cover cancellation,
navigation after removal, and release of the removed configuration.

The Events, Aliases, Highlights, and User Variables tabs use the shared Swift
`RemovalConfirmation` sheet. Callers supply the item type and display name.
The Highlights tab uses the pattern as the name and commits the deletion
after the user chooses Remove.
The User Variables tab uses the variable name and saves deletions through
the editor's normal commit path.

An action can keep its configuration view when the editor switches
events. A discarded action row clears both of its content references.
The Play Sound action owns its top-level nib view, clears the Browse
target on teardown, and cancels its open panel when the editor window
closes. This lets the action's completion release the action and its view.

The Active Spawn and Specific Spawn conditions own their configuration
nibs' top-level objects. Active Spawn's pop-up edits the Boolean saved
as `activity.wantsActive`. Specific Spawn clears its text field delegate
on teardown and compares the configured path to the event's spawn path.

The Computer Idle, Timer, and World Idle conditions each own their
interval editor's nib objects and clear the field delegate on teardown.
Reopening each editor restores its configured interval.

The Set Variable action owns its editor's nib objects and clears the
name and value field delegates and the scope pop-up's target on teardown.

`EventEditor` asks for confirmation before **Remove Event**,
**Remove Condition**, and **Remove Action** when `confirmsEventRemoval`,
`confirmsConditionRemoval`, and `confirmsActionRemoval` are set. The Address
Book Events and Aliases tabs and the global Toolbar Events and Hotkeys panes
set all three. Hotkey events have no Conditions tab. Event sheets name the
event; condition and action sheets ask about "this condition" or
"this action".

## Highlight matching

The Address Book’s Highlights tab uses **is** to color each occurrence of
the pattern in an incoming line. For example, **is** with the pattern
`cat` colors the `cat` inside `bobcat` and the standalone `cat` in
`bobcat cat`. **contains** with the same pattern colors the entire line.
The **Text: Highlight** event action uses the same range rules when a
match supplies a pattern.

A **String Match** event condition uses **is** to test whether the entire
input equals the pattern. With the same example, the condition matches
`cat` and rejects `bobcat cat`. This distinction is intentional.

## Negotiated world encoding

For a server-initiated Telnet CHARSET request, Atlantis prefers UTF-8,
then US-ASCII. If neither is offered, it keeps the current encoding when
offered, or selects the first encoding it recognizes. A successful
negotiation sets the encoding for both directions on the active connection.

When the result differs from the world's default encoding, Atlantis offers
to save it for future connections. An automatic setting counts as having
no saved encoding. The offer is recorded once in the world archive,
regardless of the choice. Saving updates the world default and leaves
character-specific overrides in place.
