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

What the mod does on Ctrl+V: when the clipboard holds no text and the focused
tab on this computer runs Claude Code (Herdr reports it as `claude-code`), it
sends Alt+V to that terminal; otherwise it runs Herdr's own
`terminal.paste_image`, which is what Ctrl+V did before. A mod can read only
the clipboard's text, not whether an image is there, so an empty clipboard or
copied files in a Claude Code tab also send Alt+V.

## Side effects to tell the person

- Ctrl+V works only while the layout with the `paste-watch` block is shown.
  With another layout (Herdr's own `main`, say), Ctrl+V in a terminal does
  nothing at all, text included; Ctrl+Shift+V and Shift+Insert still paste
  text. Switching back to `Herdr-Custom` brings it back.
- In a Claude Code tab, Ctrl+V with an empty clipboard or copied files now
  sends Alt+V. On the check below nothing was pasted and no message stayed on
  screen, as before.
- If the mod fails on a Ctrl+V, Herdr shows a notice titled "Ctrl+V 붙여넣기
  실패" with the reason, and the next Ctrl+V tries again.
- Nothing changes for other programs or outside Herdr.

## Parts

| Part | Where | Role |
|---|---|---|
| `paste-custom` mod | `<app home>\mods\paste-custom\` (`main.js`, `mod.json` from this folder) | Receives Ctrl+V and decides as above |
| Layout block | `layouts\Herdr-Custom.json`, block `paste-watch` | A zero-size block that keeps a copy of the mod shown: a mod command reaches shown copies only |
| Key binding | `<app home>\keys.json`, section `terminal` | `"ctrl-v": "paste-custom.paste"` in place of Herdr's `"terminal.paste_image"` |

The binding sits in the `terminal` section because that section wins over a
`layout:<name>` one, and Herdr's own Ctrl+V binding lives there.

## Ask the person

After the tab bar step, tell the person, in their language:

- what happens now: in Claude Code inside Herdr, Ctrl+V does not paste an
  image on Windows, Alt+V does (Claude Code's own key on Windows);
- what the mod changes, as the "Behaviour" table says, and that nothing
  outside Herdr changes;
- the side effects in the section above;
- how to turn it off later ("Turning it off").

Then ask whether to install it. It is their choice; do not recommend either
way. Install it only if they say yes.

## Install

1. Copy `paste-custom/` to `<app home>\mods\paste-custom\` and run
   `herdr-app check <app home>\mods\paste-custom`.
2. In `<app home>\layouts\Herdr-Custom.json`, append to the children of the
   column with `"id": "work"`:
   `{"id": "paste-watch", "type": "block", "size": {"px": 0}, "content": {"mod": "paste-custom"}}`.
3. In `<app home>\keys.json`, set `"ctrl-v": "paste-custom.paste"` in the
   `terminal` section; keep every other key as it is. Back the file up first.
4. `herdr-app status` must show `"layout": "Herdr-Custom"` and no errors.

## Verify

With the person, in a Claude Code tab and a PowerShell tab:

- Copy an image (Win+Shift+S), press Ctrl+V in the Claude Code tab: `[Image #1]`
  appears in the input. Clear it.
- Copy some text, press Ctrl+V in both tabs: the text is pasted.
- Copy an image, press Ctrl+V in the PowerShell tab: nothing, as before.

## Turning it off

Set `"ctrl-v"` in the `terminal` section of `keys.json` back to
`"terminal.paste_image"`, remove the `paste-watch` block from
`Herdr-Custom.json`, and delete `<app home>\mods\paste-custom\`.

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
| Herdr's `main` layout shown, PowerShell tab, text, Ctrl+V | nothing: the side effect above |

`herdr-app check` passes. It needs a window, so run it in the logged-in
session, not over ssh ("cannot open windows while headless").

Not verified on Windows yet: the failure notice (it needs the mod to throw),
and opencode, which takes the same path as the PowerShell tab.
