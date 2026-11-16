# System notifications instead of the in-window toast: design

Herdr shows its notices only as a toast inside its own window, so a person
working in another app hears a sound and sees nothing. On macOS this was
fixed with a mod that sends notices to the Notification Center; this
describes that build so you can rebuild it for Windows notifications. The
code in `reference/` is the macOS build. Its decision logic uses only the
Herdr mod API and should carry over; the part that posts and removes the
system notification is macOS-only and has to be replaced.

## Why a mod

Native system notifications are requested upstream (herdr-app issue #120) but
not built. Since Herdr 0.1.15 a layout can name the mod that shows
notifications (herdr-app PR #364): Herdr opens that mod as an overlay for
every notice, with props `{title, body, level, icon, action, timeout,
overlay}`, and the maintainer named "send them to the system" as an intended
use. Shipped layouts are restored on every start, so the layout has to be a
personal clone.

## Behaviour decided

| Case | Result |
|---|---|
| An agent notice while Herdr is the foreground app | No system notification and no toast; Herdr's own sound plays |
| An agent notice while another app is in the foreground | A silent system notification. Herdr on a second display behind another app counts as "another app" |
| Herdr becomes the foreground app again | Every agent notification posted meanwhile is removed at once, a click on one included |
| An app notice that is not about an agent (a settings error, a machine login) | Always a system notification, even with Herdr in front, and never removed, so a failure cannot vanish unseen |
| Clicking a notification | Brings Herdr forward on that agent's tab |
| A newer notice for the same agent | Replaces its older notification |
| The text of an agent notice | Herdr's title, and its body `<space> / <tab>` rewritten as `<space> · <tab>` (only the last ` / `); app notice bodies are left as they are |
| The notification cannot be posted | The notice is drawn in the window's bottom-right with the reason |

An agent notice is one whose `action` is `agent.focus` (its `args.terminal`
names the agent's terminal). "Foreground" is the mod API's `window().active`.

## Structure (macOS build, `reference/main.js`)

The same mod runs in two roles:

1. **Toast overlay**, opened by Herdr per notice.
   - An agent notice while `window().active` is true: `closeOverlay` in
     `init`, before anything is drawn. This also removes the grey box that
     otherwise flashes in the toast's corner while the overlay waits for the
     notifier.
   - Otherwise it posts the notification, then closes. Agent notifications
     get the group id `herdr-<terminal>` (so a newer one replaces the older)
     and that id is appended to the shared state key `toast-custom.posted`.
     App notices get `herdr-notice-<title>` and are not tracked.
   - The click action is `herdr-app do <action.name> '<args json>'`, run
     through the CLI's full path: the click is handled after the mod is gone,
     with a minimal PATH.
   - On failure it renders a fixed-size card (a replacement toast is sized by
     its content; `size_full` alone draws nothing).
2. **Watcher**, a zero-size block in the layout with props `{"watch": true}`.
   `window()` is live, so `render` runs when it changes. On a false-to-true
   change it removes every id in `toast-custom.posted` and clears the list.
   It starts as false so notifications left from before a restart go on the
   first activation. A failed removal is reported with `notify()` as an app
   notice.

`herdr-app check` loads the mod once with no notice and no props. `init`
returns at once when `checking()` is true, before anything that posts; keep
that guard in the Windows build, or a check can leave an empty notification.

On macOS the posting and removal use `terminal-notifier` (`-group` to
replace, `-remove <group>` to delete, `-activate dev.herdr.app` and
`-execute` for the click, no `-sound`).

## Windows changes

| macOS build | On Windows |
|---|---|
| `terminal-notifier` posts, replaces by `-group`, removes by `-remove` | A Windows toast tool that can do the same: post silently, replace by an id, remove by that id, and run a command or open Herdr on click. The BurntToast PowerShell module is one candidate; check how it handles each of these before relying on it. |
| `-activate dev.herdr.app` brings Herdr forward on click | Whatever brings the Herdr window forward on Windows, together with the `herdr-app do agent.focus` call |
| `exec("/usr/bin/which", ["herdr-app"])` finds the CLI | `where.exe herdr-app`, or the CLI's known install path |
| `exec("terminal-notifier", [...])` | `exec` starts a program with its arguments and no shell; a PowerShell tool runs as `exec("pwsh", ["-NoProfile", "-Command", …])`, or `powershell` where PowerShell 7 is absent. Mind quoting |
| Failure card text `macOS 알림 실패 · …` | Change the wording for Windows |

Everything else (the roles, `window().active`, shared state, `closeOverlay`
in `init`, the watcher block) uses the Herdr mod API and should work as is.
Verify that on Windows rather than assume it.

**What a click may run, and quoting.** If a click needs a registered URL
protocol or any other registry change, ask the person first. Whatever a click
runs may only call `herdr-app do agent.focus` with a terminal id taken from
the notice (`t` followed by letters and digits); never pass an action name or
arguments through from a URL, or any page that can open a link could run
Herdr commands, `tab.new` with a program included. A notice's title and body
come from agents' session titles, that is from conversation text: hand them
to the notifier as data (separate arguments, or a file the script reads),
never spliced into a `-Command` string.

## Install

1. Put the mod in `<app home>/mods/toast-custom/` (`main.js`, `mod.json`;
   `herdr-app --skill` gives the app home) and run
   `herdr-app check <that folder>`.
2. Clone the shipped layout on this machine (it switches to the clone):
   `herdr-app do layout.clone '{"name":"main","as":"Herdr-Custom"}'`. Clone
   rather than copying the macOS file: the shipped layout differs per
   platform and version. No spaces in the name: a layout file whose name has
   one is not read. This layout is the home for every local change; the
   optional tab bar step uses it too.
3. Edit `<app home>/layouts/Herdr-Custom.json`:
   - on the root object (`"id": "root"`), add `"toast": "toast-custom"`;
   - in the children of the column with `"id": "work"` (or the column that
     holds the tab content, if Windows' layout differs), append
     `{"id": "notify-watch", "type": "block", "size": {"px": 0}, "content": {"mod": "toast-custom", "props": {"watch": true}}}`.

   The app reloads it on save. `herdr-app status` must show the layout and no
   errors.

## Verify

Start a fake agent in a background tab of the current space so the view does
not change (`herdr-app status` gives the space id):

```powershell
hc run --bg --no-parent --no-notify --name notify-test --label herdr.space=<space id> pwsh -NoProfile -File C:\full\path\fake-agent.ps1 6
```

- With Herdr in front: Herdr's sound plays and nothing appears; the person
  watches. The `toast-custom.posted` value in the app home's `shared.json`
  stays empty.
- With another app in front (ask the person to bring one forward; do not
  switch windows yourself): a notification appears and its id joins that
  list.
- Back to Herdr: the list empties and the notification is gone.
- Clicking a notification lands on that agent's tab: the person checks this.
- An app notice still posts with Herdr in front. On macOS this was tested
  with a throwaway mod whose `init` calls `notify({title, body, level})`,
  opened with `herdr-app do mod.open '{"name": …}'`, then deleted.
- Clean up with `hc kill notify-test` and `hc rm notify-test`.

## Undo

Once Herdr ships native system notifications: remove the `toast` field and
the `notify-watch` block from `Herdr-Custom.json`, then delete the mod folder.
If the layout holds nothing else of yours (no tab bar step),
`herdr-app do layout.switch '{"name":"main"}'` and delete it instead.
