# Notifications in the macOS Notification Center

Herdr (0.1.19 and 0.1.20 at the time of writing) shows its notices only as a toast inside its own window, so a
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
| Notifier app | `~/Applications/Herdr Notifier.app`, built at install from `herdr-notifier/` | Posts and removes the banners (they carry Herdr's icon) and handles their clicks |
| `toast-custom` mod | `~/.config/herdr-app/mods/toast-custom/` (`main.js`, `mod.json` from this folder) | Receives every notice, posts or suppresses it, closes at once; tracks posted agent banners in shared state `toast-custom.posted` |
| Layout copy | `~/.config/herdr-app/layouts/Herdr-Custom.json` | A clone of the shipped `main` layout that names the mod and hosts a zero-size watcher block. It is the home for every local change; the tab bar step uses it too |

The same mod runs twice: as the toast overlay Herdr opens per notice, and as
the watcher block (props `{"watch": true}`) that sees Herdr come to the front.
Shipped layouts are restored on every start, which is why a clone is needed.
The clone does not follow later changes to the shipped `main` layout.
`herdr-app check` loads the mod once with no notice; the mod returns at once
when `checking()` is true, so a check posts nothing.

## The notifier app

macOS posts a banner only from an app bundle, so the bundle carries a small
Swift program, `herdr-notifier`, compiled at install with `swiftc` from the
Command Line Tools (the same package that provides `python3` for
auto-resume, so nothing more is installed):

- `herdr-notifier post <tag> <title> <body> [<command> <args json>]` posts a
  silent banner; the same tag replaces the earlier one. The mod passes the
  notice's action as `<command> <args json>`.
- `herdr-notifier remove <tag>...` removes those banners.
- `herdr-notifier list` prints the ids of the banners still shown; the checks
  below use it.
- With no arguments, as macOS starts it for a click: it runs the banner's
  command as `Herdr do <command> <args json>` with the CLI inside Herdr's app
  bundle (found by its id, `dev.herdr.app`), then brings Herdr forward. Each
  click goes on a line of `~/Library/Logs/herdr-notifier.log` with the
  command's exit code. Started by hand, it only brings Herdr forward.

It must sit in `~/Applications`: macOS refused to post from a bundle under
`/tmp`. Its id is `io.github.shyo21.herdr-notifier` and its icon a copy of
`Herdr.icns` from Herdr's app bundle. It goes by two names: Finder and
Spotlight show the file name, Herdr Notifier, and System Settings >
Notifications lists it under the name in its `Info.plist`, Herdr
(`CFBundleName` and `CFBundleDisplayName`). Banners show no app name. Herdr
itself posts no macOS notifications, so no second Herdr row appears there,
and `open -a Herdr` still opens Herdr. It is signed ad hoc at build. A
failed post or removal exits non-zero with the reason on stderr, which the
mod shows in the window.

## Install

1. Build the notifier app (from this bundle's folder):

   ```sh
   app="$HOME/Applications/Herdr Notifier.app"
   mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
   swiftc -O -swift-version 5 -o "$app/Contents/MacOS/herdr-notifier" notify/herdr-notifier/herdr-notifier.swift
   cp notify/herdr-notifier/Info.plist "$app/Contents/Info.plist"
   cp /Applications/Herdr.app/Contents/Resources/Herdr.icns "$app/Contents/Resources/"
   codesign --force --sign - "$app"
   "$app/Contents/MacOS/herdr-notifier" post herdr-setup-test test test
   ```

   The first post asks for permission and waits up to two minutes. The prompt
   can stay hidden (a Focus mode, say); then the post fails with "알림 허용
   창에 답이 없습니다", the person turns notifications on in System Settings >
   Notifications > Herdr, and the post is run again. Banner style
   ("배너" / Banners) is the one that goes away by itself. Remove the test
   banner with `"$app/Contents/MacOS/herdr-notifier" remove herdr-setup-test`.
2. Copy `toast-custom/` to `~/.config/herdr-app/mods/toast-custom/` and run
   `herdr-app check ~/.config/herdr-app/mods/toast-custom`. The app adds its
   own `gpui-kit.d.ts` and `jsconfig.json` there; leave them.
3. Clone the shipped layout on this machine (it switches to the clone):
   `herdr-app do layout.clone '{"name":"main","as":"Herdr-Custom"}'`.
   No spaces in the name: a layout file whose name has one is not read.
   Clone rather than copying someone else's file: the shipped layout differs
   between versions.
4. Edit `~/.config/herdr-app/layouts/Herdr-Custom.json`:
   - on the root object (`"id": "root"`), add `"toast": "toast-custom"`;
   - in the children of the column with `"id": "work"`, append
     `{"id": "notify-watch", "type": "block", "size": {"px": 0}, "content": {"mod": "toast-custom", "props": {"watch": true}}}`.

   The app reloads it on save. `herdr-app status` must show
   `"layout": "Herdr-Custom"` and no errors.

## Verify

Use a fake agent in a background tab of the current space, so the person's
view does not change (`herdr-app status` gives the space id under `space`):

```sh
hc run --bg --no-parent --no-notify --name notify-test --cwd "$PWD" \
  --label herdr.space=<space id> bash "$PWD/notify/fake-agent.sh" 6
```

- With Herdr frontmost: when it finishes, Herdr's sound plays and nothing
  appears (ask the person to watch). The `toast-custom.posted` value in
  `~/.config/herdr-app/shared.json` stays empty.
- With another app frontmost (ask the person to bring one forward; do not
  switch apps yourself): a banner appears and its group
  (`herdr-<terminal>`) shows up in that list and in
  `"$HOME/Applications/Herdr Notifier.app/Contents/MacOS/herdr-notifier" list`.
- Back to Herdr (ask the person to bring it forward): both lists empty and the
  banner is gone.
- Clicking a banner lands on that agent's tab: the person checks this, and
  `~/Library/Logs/herdr-notifier.log` gets a `click ... agent.focus exit 0`
  line.
- Clean up with `hc kill notify-test; hc rm notify-test`.

## Undo

Once Herdr ships its own Notification Center support: remove the `toast`
field and the `notify-watch` block from `Herdr-Custom.json`, then delete the
mod folder. If the layout holds nothing else of yours (no tab bar step),
`herdr-app do layout.switch '{"name":"main"}'` and delete it instead.
Then delete `~/Applications/Herdr Notifier.app`.
