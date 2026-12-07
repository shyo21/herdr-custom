# System notifications instead of the in-window toast: design

Herdr shows its notices only as a toast inside its own window, so a person
working in another app hears a sound and sees nothing. This describes the
behaviour and the Windows WinRT build in `toast-custom/`, which ran on a
Windows 11 machine and is the one to install (see "The Windows build" and
"Install").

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

## Structure (`toast-custom/main.js`)

The same mod runs in two roles:

1. **Toast overlay**, opened by Herdr per notice.
   - An agent notice while `window().active` is true: `closeOverlay` in
     `init`, before anything is drawn. This also removes the grey box that
     otherwise flashes in the toast's corner while the overlay waits for the
     notifier.
   - Otherwise it posts the notification, then closes. Agent notifications
     are tagged `herdr-<terminal>` (so a newer one replaces the older) and
     that tag is appended to the shared state key `toast-custom.posted`. App
     notices are tagged by a hash of their title and are not tracked.
   - On failure it renders a fixed-size card (a replacement toast is sized by
     its content; `size_full` alone draws nothing).
2. **Watcher**, a zero-size block in the layout with props `{"watch": true}`.
   `window()` is live, so `render` runs when it changes. On a false-to-true
   change it removes every tag in `toast-custom.posted` and clears the list.
   It starts as false so notifications left from before a restart go on the
   first activation. A failed removal is reported with `notify()` as an app
   notice.

`herdr-app check` loads the mod once with no notice and no props. `init`
returns at once when `checking()` is true, before anything that posts; keep
that guard, or a check can leave an empty notification.

## The Windows build

`toast-custom/` holds the build that ran on a Windows 11 machine (Windows 11
Enterprise build 22631, Herdr 0.1.16) and came back in feedback; it had been
in daily use there since 2026-11-12. Install it as "Install" says; do not
write your own from this design. Only comments were translated for this
folder, and the mod's header comment names the click handler the build really
uses; every other line is what ran there. That build skipped notices of
finished agents by the person's own choice; the copy here does what
"Behaviour decided" says, so that one line has not run as written.

| File | Role |
|---|---|
| `toast-custom/main.js`, `toast-custom/mod.json` | the Herdr mod calling `herdr-toast.exe` |
| `toast-custom/herdr-toast.cs` | posts and removes notifications through WinRT and handles their clicks; compiled on the machine into `herdr-toast.exe` |
| `toast-custom/install-shortcut.ps1` | makes the Start menu shortcut (`Herdr Notifier.lnk`) that carries the notifications' app id |

This WinRT build assumes native Windows mode (not Herdr 0.1.19's WSL local
mode under Settings > Machines, where local mod `exec()` runs inside WSL
rather than on Windows).

Key Windows implementation details:

- **WinRT posting & removal:** `herdr-toast.exe post` and `remove` call
  `ToastNotificationManager` directly, post silently
  (`<audio silent="true"/>`), replace by `Tag` within group `herdr`, and
  remove by `History.Remove(tag, group, app)`. All tags go in one `remove`
  call. The program is compiled against the WinRT metadata Windows itself
  keeps in `%WINDIR%\System32\WinMetadata`, so nothing is installed, and no
  PowerShell starts per notice. It writes its source's Korean error text
  as `\u` escapes, because `csc.exe` reads a file without a BOM in the
  system code page.
- **App ID & Start menu shortcut:** Windows requires an app ID
  (`HKCU\Software\Classes\AppUserModelId\Herdr.Notify`) plus a Start menu
  shortcut carrying `System.AppUserModel.ID = Herdr.Notify`
  (`install-shortcut.ps1`). The Start menu shows the shortcut's file name,
  Herdr Notifier. The banner header and Settings > Notifications both show
  the app id's `DisplayName`, Herdr: one value serves both, so a blank one
  (U+200B) that hides the banner name also leaves the Settings row without
  a name, and an empty or missing one makes both show the shortcut's name.
- **Click handler (`herdr-toast.exe`):** protocol activation
  (`herdr-toast:focus/<terminal>` or `herdr-toast:show`) handled by a small
  C# executable compiled with .NET Framework `csc.exe` (a script host was
  refused). It runs `herdr-app do agent.focus --terminal <id>` using
  `%LOCALAPPDATA%\Programs\herdr-app\herdr-app.exe`, injects one Alt key
  press to bypass Windows' foreground lock, and sends Esc once when clicked
  from inside the notification center.
- **Safe invocation:** `main.js` calls
  `exec(<app home>\mods\toast-custom\herdr-toast.exe, ["post", tag, title, body, uri])`
  with separate arguments; the program XML-escapes title and body. It is a
  window-less program (`/target:winexe`) like the click handler, so a notice
  flashes no console.

The build keeps the click rule of "What a click may run, and quoting": the
handler accepts only `focus/` followed by 1 to 64 letters, digits, `_` and
`-`, or `show`, logs and rejects anything else, and builds the `agent.focus`
call itself. That id set is wider than a terminal id, but it cannot carry a
space, a quote or a second argument.

Three things hold the mod folder's path: the registry's protocol command,
its `IconUri`, and `TOAST` in `main.js`. Moving or renaming the folder means
changing all three. The Start menu shortcut points at the app, not the
folder.

Checked on a Windows 11 Pro 26H2 machine, driven remotely: `fake-agent.ps1`
and the "Verify" cases with another app in front, back to Herdr and Herdr in
front; the mod running `herdr-toast.exe post` and `remove` itself; an app
notice posting while Herdr is in front; and, on a copy of the mod with the
`checking()` guard removed, `herdr-app check` warning about the program the
mod started on every run (no warning with the guard back). A click was
reproduced by starting the handler with the notification's address: it
switched to the agent's tab and brought Herdr forward.

Not verified on Windows yet, so check these with the person and report what
you saw:

- Clicking a real notification lands on that agent's tab. A real click on a
  test notification posted with `herdr-toast:show` did reach the handler
  through the Start menu shortcut (a new `click.log` line), so what is left
  is the jump to the agent's tab.
- Herdr's sound with Herdr in front.
- Minimizing Herdr by hand, then an agent finishing: a notification should
  appear. Minimized from a program started by a scheduled task, Herdr stayed
  Windows' foreground window, counted as in front, and posted nothing.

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
   `herdr-toast.cs` and `install-shortcut.ps1`, and note it in feedback.
2. Copy `notify/toast-custom/` to `<app home>\mods\toast-custom\` (`main.js`,
   `mod.json`, `herdr-toast.cs`, `install-shortcut.ps1`). Build the program
   there with the .NET Framework compiler that ships with Windows, against
   Windows' own WinRT metadata:

   ```powershell
   $fw = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"; $md = "$env:WINDIR\System32\WinMetadata"
   & "$fw\csc.exe" /nologo /target:winexe /out:herdr-toast.exe "/r:$md\Windows.Data.winmd" "/r:$md\Windows.UI.winmd" `
     "/r:$md\Windows.Foundation.winmd" "/r:$fw\System.Runtime.WindowsRuntime.dll" "/r:$fw\System.Runtime.dll" herdr-toast.cs
   ```

   The build pointed `IconUri` at a `herdr.png` of the Herdr icon in this
   folder. No icon PNG ships in this bundle, and what a missing image does is
   not verified: use a PNG of the Herdr icon if you can get one, otherwise
   leave `IconUri` out, and report what the notification looked like.
3. Write these HKCU registry values (replacing `<app home>` with the real
   path), then run `pwsh -NoProfile -File install-shortcut.ps1` (which
   creates Start menu shortcut `Herdr Notifier.lnk` targeting `herdr-app.exe`
   with `System.AppUserModel.ID = Herdr.Notify`):

   | Key (under `HKCU\`) | Value |
   |---|---|
   | `Software\Classes\AppUserModelId\Herdr.Notify` | `DisplayName` = `Herdr`, `IconUri` = `<app home>\mods\toast-custom\herdr.png` |
   | `Software\Classes\herdr-toast` | default = `URL:Herdr notification`, `URL Protocol` = empty |
   | `Software\Classes\herdr-toast\shell\open\command` | default = `"<app home>\mods\toast-custom\herdr-toast.exe" "%1"` |

4. Run `herdr-app check <app home>\mods\toast-custom`. Then, in that
   folder, run the program the way the mod does. It has no console, so ask
   PowerShell to wait for it:
   `(Start-Process .\herdr-toast.exe -ArgumentList 'post','herdr-test','Herdr','test' -Wait -PassThru).ExitCode`,
   and the same with `'remove','herdr-test'`. Both must print 0, and the
   person sees the notification come and go.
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
  list. A window opened from a remote session or a scheduled task does not
  take the foreground, so Herdr still counts as in front even when that
  window covers it.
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
remove the shortcut (`install-shortcut.ps1 -Remove`) and the HKCU registry
keys listed in "Install" step 3, with the person's agreement.
