# Notifications in the macOS Notification Center

Herdr (0.1.15) shows its notices only as a toast inside its own window, so a
person working in another app hears a sound and sees nothing. Native
Notification Center support is requested upstream (herdr-app issue #120) but
not built. Since 0.1.15 a layout can name the mod that shows notifications
(herdr-app PR #364), and the maintainer named "send them to the system" as an
intended use. This folder uses that hook.

## Behaviour

| Case | Result |
|---|---|
| An agent notice while Herdr is the frontmost app | No banner and no toast; Herdr's own sound plays |
| An agent notice while another app is in front | A silent banner in Notification Center. Herdr on a second display behind another app counts as "another app in front" |
| Herdr becomes the frontmost app again | Every agent banner posted meanwhile is removed at once, a banner click included |
| An app notice that is not about an agent (a settings error, a machine login) | Always a banner, even with Herdr in front, and never removed, so a failure cannot vanish unseen |
| Clicking a banner | Brings Herdr forward on that agent's tab |
| A newer notice for the same agent | Replaces its older banner |
| The text of an agent notice | Herdr's title, and its body `<space> / <tab>` rewritten as `<space> · <tab>` (only the last ` / `); app notice bodies are left as they are |
| The banner cannot be posted (notifier missing, permission off) | The notice is drawn in the window's bottom-right with a red "macOS 알림 실패 · <reason>" line |

"Frontmost" is the app's `window().active`; nothing can tell whether a person
is actually looking. The in-window toast is gone in every case.

## Parts

| Part | Where | Role |
|---|---|---|
| `terminal-notifier` | `brew install terminal-notifier` | Posts the banners (they show under its name and icon) |
| `system-toast` mod | `~/.config/herdr-app/mods/system-toast/` (`main.js`, `mod.json` from this folder) | Receives every notice, posts or suppresses it, closes at once; tracks posted agent banners in shared state `system-toast.posted` |
| Layout copy | `~/.config/herdr-app/layouts/Herdr-Notification.json` | A clone of the shipped `main` layout that names the mod and hosts a zero-size watcher block |

The same mod runs twice: as the toast overlay Herdr opens per notice, and as
the watcher block (props `{"watch": true}`) that sees Herdr come to the front.
Shipped layouts are restored on every start, which is why a clone is needed.
The clone does not follow later changes to the shipped `main` layout.

## Install

1. `brew install terminal-notifier`, then post one test banner:
   `terminal-notifier -title test -message test -group herdr-setup-test`.
   macOS asks for permission once. If it says "Notifications are turned off
   for this application", the person turns them on in System Settings >
   Notifications > terminal-notifier (or `tccutil reset UserNotification
   fr.julienxx.oss.terminal-notifier` and post again to get the prompt back).
   Banner style ("배너" / Banners) is the one that goes away by itself. Remove
   the test banner with `terminal-notifier -remove herdr-setup-test`.
2. Copy `system-toast/` to `~/.config/herdr-app/mods/system-toast/` and run
   `herdr-app check ~/.config/herdr-app/mods/system-toast`. The app adds its
   own `gpui-kit.d.ts` and `jsconfig.json` there; leave them.
3. Clone the shipped layout on this machine (it switches to the clone):
   `herdr-app do layout.clone '{"name":"main","as":"Herdr-Notification"}'`.
   Clone rather than copying someone else's file: the shipped layout differs
   between versions.
4. Edit `~/.config/herdr-app/layouts/Herdr-Notification.json`:
   - on the root object (`"id": "root"`), add `"toast": "system-toast"`;
   - in the children of the column with `"id": "work"`, append
     `{"id": "notify-watch", "type": "block", "size": {"px": 0}, "content": {"mod": "system-toast", "props": {"watch": true}}}`.

   The app reloads it on save. `herdr-app status` must show
   `"layout": "Herdr-Notification"` and no errors.

## Verify

Use a fake agent in a background tab of the current space, so the person's
view does not change (`herdr-app status | jq -r .space` gives the space id):

```sh
hc run --bg --no-parent --no-notify --name notify-test --cwd "$PWD" \
  --label herdr.space=<space id> bash "$PWD/notify/fake-agent.sh" 6
```

- With Herdr frontmost: when it finishes, Herdr's sound plays and nothing
  appears (ask the person to watch). `jq '."system-toast.posted"'
  ~/.config/herdr-app/shared.json` stays empty.
- With another app frontmost (ask the person, or `open -a Finder`): a banner
  appears and its group (`herdr-<terminal>`) shows up in that list.
- Back to Herdr (`open -a Herdr`): the list empties and the banner is gone.
- Clicking a banner lands on that agent's tab: the person checks this.
- Clean up with `hc kill notify-test; hc rm notify-test`.

## Undo

`herdr-app do layout.switch '{"name":"main"}'`, then delete the clone and the
mod folder. Do this once Herdr ships its own Notification Center support.
