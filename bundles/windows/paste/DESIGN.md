# Ctrl+V image paste in Claude Code (optional, Windows)

Claude Code on Windows pastes a clipboard image with Alt+V; on macOS it is
Ctrl+V. In Herdr on Windows, Ctrl+V pastes clipboard text, and when the
clipboard holds no text Herdr hands Ctrl+V to the program, which Claude Code
ignores. So a person used to Ctrl+V on a Mac sees nothing happen.

This mod is a choice the person makes, not part of the setup: it changes what
Ctrl+V does inside Herdr. Explain it and ask, as "Ask the person" below says.
Nothing outside Herdr changes: the mod does not touch Claude Code's own
settings (`keybindings.json`), so Claude Code in Windows Terminal or any other
terminal keeps Alt+V. macOS needs nothing: Ctrl+V already pastes images in
Herdr there.

## Behaviour

| In Herdr on this computer | Without the mod | With the mod |
|---|---|---|
| Ctrl+V, text in the clipboard, any tab | pastes the text | the same |
| Ctrl+V, an image in the clipboard, a Claude Code tab | nothing | pastes the image, as Alt+V does |
| Ctrl+V, an image in the clipboard, any other tab (opencode, a shell, vim) | Ctrl+V goes to the program (opencode pastes the image itself) | the same |
| Alt+V in a Claude Code tab | pastes the image | the same |
| Ctrl+V in a space on another machine | Herdr copies the image there and pastes its path | the same |
| Claude Code outside Herdr | Alt+V | the same |
| Any layout other than `Herdr-Custom` (Herdr's `main`, say) | Herdr's own Ctrl+V | the same: the mod's binding belongs to `Herdr-Custom` only |
| A Herdr update | new default shortcuts arrive by themselves | the same: the mod brings them in (below) |

What the mod does on Ctrl+V: when the clipboard holds no text and the focused
tab on this computer runs Claude Code (Herdr reports it as `claude-code`), it
sends Alt+V to that terminal; otherwise it runs Herdr's own
`terminal.paste_image`, which is what Ctrl+V did before. A mod can read only
the clipboard's text, not whether an image is there, so an empty clipboard or
copied files in a Claude Code tab also send Alt+V.

## Keeping keys.json current

Herdr gives a release's new default shortcuts to `keys.json` only while the
file is untouched; one edited line makes the whole file the person's, and
updates leave it alone. The install edits it, so the mod takes that job over
(`keys.js`, `rebase.js`). On the first start after the install it records
Herdr's default keys for the running version. On the first start after a
Herdr update it fetches the new default and rebuilds `keys.json` from it: every
line where the file differed from the old default (the mod's three Ctrl+V
lines, and any key the person changed, added or removed) goes onto the new
default, and on a key both changed, the person's line wins. Then Herdr shows a
notice, "키 설정을 새 Herdr 에 맞췄습니다".

Herdr has no command that prints its default keys, but it writes its default
`keys.json` within seconds when the file is missing, byte for byte the file it
ships. So the mod moves `keys.json` aside to `keys.json.paste-custom`, reads
what Herdr writes, writes the rebuilt file, and deletes the aside copy. It
moves and deletes with `cmd.exe` through Herdr's `exec`, which shows no window
(Herdr's own Changes panel runs `git` the same way). The recorded default
lives in Herdr's shared mod state (`shared.json`, key `paste-custom.keys`).

If any step fails, the mod puts the person's file back as it was and shows a
notice titled "키 설정 맞추기 실패" with the reason. If `keys.json.paste-custom`
is still there when it starts, an earlier run did not finish and that file is
the person's `keys.json` from then: the mod touches nothing and says so in the
notice. Decide with the person which file to keep, then delete the aside copy;
the next start tries again. The mod also leaves `keys.json` alone while
`keys.error` reports a broken file.

The mod runs only while a layout that holds it is shown, so after an update
the rebuild waits until `Herdr-Custom` is shown. This assumes Herdr's native
Windows mode, not the WSL local mode, where `exec` runs inside WSL.

## Side effects to tell the person

- `keys.json` is now edited, so Herdr no longer updates it; the mod does, as
  "Keeping keys.json current" says, once per Herdr version. It shows a notice
  when it has done so, and one with the reason if it could not.
- On the first start after the install and after each Herdr update, the keys
  are Herdr's defaults for a second or two while the mod rebuilds the file.
- In a Claude Code tab, Ctrl+V with an empty clipboard or copied files now
  sends Alt+V. On the check below nothing was pasted and no message stayed on
  screen, as before.
- If the mod fails on a Ctrl+V, Herdr shows a notice titled "Ctrl+V 붙여넣기
  실패" with the reason, and the next Ctrl+V tries again.
- Nothing changes for other programs or outside Herdr.

## Parts

| Part | Where | Role |
|---|---|---|
| `paste-custom` mod | `<app home>\mods\paste-custom\` (`main.js`, `keys.js`, `rebase.js`, `mod.json` from this folder) | Receives Ctrl+V and decides as above; keeps `keys.json` current |
| Layout block | `layouts\Herdr-Custom.json`, block `paste-watch` | A zero-size block that keeps a copy of the mod shown: a mod command reaches shown copies only |
| Key bindings | `<app home>\keys.json` | `"ctrl-v": "paste-custom.paste"` in a new `layout:Herdr-Custom` section; Herdr's own `"ctrl-v": "terminal.paste_image"` moved from `terminal` to `global` |

Herdr picks the most specific section: `terminal` wins over `layout:<name>`,
which wins over `global`. Herdr's default puts Ctrl+V in `terminal`, where it
would hide the layout's binding, so the install moves that line to `global`:
every other layout keeps Herdr's Ctrl+V, and only `Herdr-Custom` hands it to
the mod. A text field (the terminal's find bar, the command palette) still
pastes text with Ctrl+V in both.

## Ask the person

Before running `install.ps1`, tell the person, in their language:

- what happens now: in Claude Code inside Herdr, Ctrl+V does not paste an
  image on Windows, Alt+V does (Claude Code's own key on Windows);
- what the mod changes, as the "Behaviour" table says, and that nothing
  outside Herdr changes;
- that the mod keeps `keys.json` current across Herdr updates, and the side
  effects in the section above;
- how to turn it off later ("Turning it off").

Then ask whether to install it. It is their choice; do not recommend either
way. Their answer is `-Paste yes` or `-Paste no`.

## Install

`install.ps1 -Paste yes` does it, in its paste and tabbar steps:

1. Backs up `<app home>\keys.json`, then deletes `"ctrl-v"` from the
   `terminal` section, adds `"ctrl-v": "terminal.paste_image"` to the
   `global` section, and adds a section
   `"layout:Herdr-Custom": {"ctrl-v": "paste-custom.paste"}`, keeping every
   other key. If `ctrl-v` is not `terminal.paste_image` in `terminal`, or
   `global` already binds it, the person changed it: it stops for you to ask.
2. Copies `paste-custom/` to `<app home>\mods\paste-custom\` and runs
   `herdr-app check` on it.
3. Installs the layout with the `paste-watch` block
   (`layout/Herdr-Custom.paste.json`) and switches to it. The mod starts and
   records Herdr's default keys: `keys.json` is moved aside and put back
   within seconds, which `install.ps1` waits for.

`install.ps1 -Paste no` after an install that had the mod removes it with the
person's agreement (`-Yes remove-paste`): the three changes are undone and the
mod folder deleted, as "Turning it off" describes.

## Verify

With the person, in a Claude Code tab and a PowerShell tab:

- Copy an image (Win+Shift+S), press Ctrl+V in the Claude Code tab: `[Image #1]`
  appears in the input. Clear it.
- Copy some text, press Ctrl+V in both tabs: the text is pasted.
- Copy an image, press Ctrl+V in the PowerShell tab: nothing, as before.
- Switch to Herdr's `main` layout (`ctrl-shift-l`), copy some text, press
  Ctrl+V in the PowerShell tab: the text is pasted. Switch back.

## Turning it off

`install.ps1 -Paste no -Yes remove-paste` does all of this, with backups,
switching the layout before it deletes the mod (checked on the desktop,
2026-12-09): remove the `paste-watch` block from `Herdr-Custom.json` and delete
`<app home>\mods\paste-custom\`. In `keys.json`, delete the
`layout:Herdr-Custom` section and the `global` Ctrl+V line, and put
`"ctrl-v": "terminal.paste_image"` back in `terminal`. If the person changed
no other key, `install.ps1` writes the default text the mod recorded for this
Herdr version (`paste-custom.keys` in `shared.json`), so the file is Herdr's
default again and Herdr updates it itself; otherwise updates leave it alone from then on, as Herdr does for any
edited file. The `paste-custom.keys` entries left in `shared.json` do
nothing.

## The Windows build

Checked on a Windows 11 machine, installed as "Install" says and driven by
real key presses sent in the logged-in session:

| Case | Result |
|---|---|
| Claude Code tab, image, Ctrl+V | `[Image #1]` in the input |
| Claude Code tab, image, Alt+V | `[Image #2]`: Alt+V still works |
| Claude Code tab, text, Ctrl+V | the text in the input |
| Claude Code tab, empty clipboard, Ctrl+V | nothing pasted, no message left on screen |
| PowerShell tab, text, Ctrl+V | the text at the prompt |
| PowerShell tab, image, Ctrl+V | nothing, as without the mod |
| Command palette, text, Ctrl+V | the text in the palette |
| Herdr's `main` layout: Claude Code tab, image, Ctrl+V | nothing, Herdr's own Ctrl+V |
| Herdr's `main` layout: Claude Code tab, PowerShell tab, find bar and command palette, text, Ctrl+V | the text, as without the mod |

The Alt+V, empty clipboard and PowerShell image rows were checked with an
earlier install that bound Ctrl+V in `terminal`; the mod handles them the same
way under the binding above.

Keeping `keys.json` current, on Herdr 0.1.20:

| Case | Result |
|---|---|
| Moving `keys.json` away | Herdr wrote its default within seconds, byte for byte the file it ships |
| First start | the default recorded, `keys.json` back unchanged, the aside copy gone |
| An update, reproduced by recording an older default (one shortcut missing, one extra) with the person's own key added | `keys.json` became the new default with the missing shortcut, without the extra one, with the person's key and the Ctrl+V lines; the notice shown |
| `keys.json.paste-custom` left over | `keys.json` and the aside copy untouched, the failure notice with its path; after deleting it, the next start rebuilt the file |
| Windows opened while it ran | none: `cmd.exe` ran without a window |

`herdr-app check` passes. It needs a window, so run it in the logged-in
session, not over ssh ("cannot open windows while headless").

A real Herdr update, from 0.1.20 to 0.1.21 (2026-12-09): on its first start
after the update the mod rebuilt `keys.json`, kept the Ctrl+V lines, recorded
0.1.21's default, and showed the notice "키 설정을 새 Herdr 에 맞췄습니다" once.

Not verified on Windows yet: opencode, which takes the same path as the
PowerShell tab.
