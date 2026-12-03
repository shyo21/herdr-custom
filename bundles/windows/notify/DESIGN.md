# System notifications instead of the in-window toast: design

Herdr shows its notices only as a toast inside its own window, so a person
working in another app hears a sound and sees nothing. On macOS this was
fixed with a mod that sends notices to the Notification Center. This
describes that behaviour, the macOS build in `reference/`, and the Windows
build in `windows/`, which ran on a Windows machine and is the one to
install (see "The Windows build").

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
that guard (the Windows build has it), or a check can leave an empty
notification.

On macOS the posting and removal use `terminal-notifier` (`-group` to
replace, `-remove <group>` to delete, `-activate dev.herdr.app` and
`-execute` for the click, no `-sound`).

## The Windows build

`windows/` is the build that ran on a Windows 11 machine (Windows 11
Enterprise build 22631, Herdr 0.1.16) and came back in that person's
feedback; it had been in daily use there since 2026-11-12. Install it as
"Install" says; do not write your own from this design. Only comments were
translated for this folder, and the mod's header comment names the click
handler the build really uses; every other line is what ran there. That
build skipped notices of finished agents by the person's own choice; the
copy here does what "Behaviour decided" says, so that one line has not run
as written.

| File | Role |
|---|---|
| `windows/main.js`, `windows/mod.json` | the mod: `reference/main.js` with the notifier calls replaced |
| `windows/toast.ps1` | posts and removes notifications through WinRT; run by Windows PowerShell 5.1 |
| `windows/herdr-toast.cs` | the click handler, compiled on the machine into `herdr-toast.exe` |
| `windows/install-shortcut.ps1` | makes the Start menu shortcut that carries the notifications' app id |
| `windows/WIRING.md` | the layout edits, the registry values and the build command, as installed on 0.1.16 (note: its tab bar line still names `tabs-custom`; on 0.1.19+, step 9 / `tabbar/TABBAR.md` uses `sheet-tabs-custom`) |

This WinRT build assumes native Windows mode (not Herdr 0.1.19's WSL local
mode under Settings > Machines, where local mod `exec()` runs inside WSL
rather than Windows PowerShell).

How each macOS-only piece was carried over:

| macOS build | Windows build |
|---|---|
| `terminal-notifier` posts, replaces by `-group`, removes by `-remove` | `toast.ps1` calls `ToastNotificationManager` directly, no module: posts silently (`<audio silent="true"/>`), replaces by `Tag` within the group `herdr`, removes by `History.Remove(tag, group, app)`. Agent notices are tagged `herdr-<terminal>`; a tag holds at most 64 characters, so app notices are tagged by a hash of their title. All tags go in one `remove` call, since starting Windows PowerShell is slow |
| notifications show as terminal-notifier's | an app id is needed: `HKCU\Software\Classes\AppUserModelId\Herdr.Notify` plus a Start menu shortcut carrying that id (`install-shortcut.ps1`) |
| `-activate dev.herdr.app` and `-execute` on click | protocol activation: `herdr-toast:focus/<terminal>` or `herdr-toast:show`. A script host (`wscript` with a `.vbs`) was refused as the protocol's handler, so the handler is a small program built with the .NET Framework `csc.exe` that ships with Windows. It runs `herdr-app do agent.focus --terminal <id>` itself, then raises the window. Windows' foreground lock blocked `SetForegroundWindow` alone, so it injects one Alt key press, and sends Esc once when the click came from inside the notification center, which otherwise stays on top |
| `which herdr-app` for the click | the handler and the shortcut use the installer's path, `%LOCALAPPDATA%\Programs\herdr-app\herdr-app.exe`; the mod itself needs no CLI path |
| `exec("terminal-notifier", …)` | `exec("powershell.exe", ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", <toast.ps1>, …args])`: Windows PowerShell 5.1, because the script loads WinRT types by name, and `-File` with separate arguments, so a title is never part of a command string. The script XML-escapes title and body. Its path comes from the mod API's `appHome()` |
| card `macOS 알림 실패 · …` | `Windows 알림 실패 · …` |

The build keeps the click rule of "What a click may run, and quoting": the
handler accepts only `focus/` followed by 1 to 64 letters, digits, `_` and
`-`, or `show`, logs and rejects anything else, and builds the `agent.focus`
call itself. That id set is wider than a terminal id, but it cannot carry a
space, a quote or a second argument.

Three things hold the mod folder's path: the registry's protocol command,
its `IconUri`, and `TOAST` in `main.js`. Moving or renaming the folder means
changing all three. The Start menu shortcut points at the app, not the
folder.

Not verified on Windows yet, so check these with the person ("Verify") and
say what you saw in the feedback:

- The four cases of "Verify" since the build moved to the name
  `toast-custom`, and `fake-agent.ps1`, which has not been run there.
- An app notice posting while Herdr is in front.
- That `herdr-app check` left no empty notification before the `checking()`
  guard; on Windows the guard was added without seeing the failure. On
  macOS, with the guard removed, `herdr-app check` printed a warning for the
  program the mod started every time, while the empty notification itself
  showed in about one run in ten. On a copy of the mod, look for the same
  warning with the guard removed and for none with it back.
- `toast.ps1` keeps Korean error text and is saved as UTF-8 without a BOM.
  Windows PowerShell 5.1 reads such a file in the system code page, so that
  text may show garbled in the failure card; no failure has been seen there
  to tell.

Not in the Windows code yet: none. A later macOS change the Windows code
needs too is listed here rather than made in `windows/`, which holds only
code that ran on Windows; after installing, make each listed change, test
it, and report it in the feedback.

## What a click may run, and quoting

If a click needs a registered URL protocol or any other registry change, ask
the person first. Whatever a click runs may only call
`herdr-app do agent.focus` with a terminal id taken from the notice (letters
and digits, no spaces or quotes); never pass an action name or
arguments through from a URL, or any page that can open a link could run
Herdr commands, `tab.new` with a program included. A notice's title and body
come from agents' session titles, that is from conversation text: hand them
to the notifier as data (separate arguments, or a file the script reads),
never spliced into a `-Command` string.

## Install

Ask the person before step 3: it writes the registry, all under HKCU, with
no elevation. `<app home>` is the folder `herdr-app --skill` gives
(`~\.config\herdr-app` on the machine the build came from).

1. Check that the app is at `%LOCALAPPDATA%\Programs\herdr-app\herdr-app.exe`,
   as it was on the machine the build came from. If it is elsewhere, change that path in
   `herdr-toast.cs` and `install-shortcut.ps1`, and say so in the feedback.
2. Put `main.js`, `mod.json` and `toast.ps1` from `windows/` in
   `<app home>\mods\toast-custom\`, with `herdr-toast.cs` and
   `install-shortcut.ps1` beside them. Build the handler there with the
   .NET Framework compiler:
   `& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /out:herdr-toast.exe herdr-toast.cs`.
   The build pointed `IconUri` at a `herdr.png` of the Herdr icon in this
   folder. The feedback did not ship the image or say where it came from,
   and what a missing image does is not verified: use a PNG of the Herdr
   icon if you can get one, otherwise leave `IconUri` out, and report what
   the notification looked like.
3. Write the registry values `windows/WIRING.md` lists, with the real
   `<app home>`, then run `pwsh -NoProfile -File install-shortcut.ps1`.
4. Run `herdr-app check <app home>\mods\toast-custom`. Then, in that
   folder, run the helper the way the mod does:
   `powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File toast.ps1 post herdr-test Herdr test`,
   and the same with `remove herdr-test`. Both must exit 0, and the person
   sees the notification come and go.
5. Clone the shipped layout on this machine (it switches to the clone):
   `herdr-app do layout.clone '{"name":"main","as":"Herdr-Custom"}'`. Clone
   rather than copying another machine's file: the shipped layout differs per
   platform and version. No spaces in the name: a layout file whose name has
   one is not read. This layout is the home for every local change; the
   tab bar step uses it too.
6. Edit `<app home>\layouts\Herdr-Custom.json`:
   - on the root object (`"id": "root"`), add `"toast": "toast-custom"`;
   - in the children of the column with `"id": "work"`, append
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
`herdr-app do layout.switch '{"name":"main"}'` and delete it instead. Then
remove the shortcut (`install-shortcut.ps1 -Remove`) and the registry keys
`windows/WIRING.md` lists, with the person's agreement.
