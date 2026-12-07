// Optional, Windows only: inside Herdr, Ctrl+V pastes a clipboard image into Claude Code.
//
// Claude Code on Windows pastes images with Alt+V. Herdr's Ctrl+V pastes clipboard text,
// and with no text it hands Ctrl+V to the program, which Claude Code ignores. keys.json
// binds ctrl-v to "paste-custom.paste" in a "layout:Herdr-Custom" section; this mod, a
// zero-size block in that layout, receives it:
// - no clipboard text, in a Claude Code tab on this computer: Alt+V to that terminal;
// - anything else: Herdr's own terminal.paste_image, which is what Ctrl+V did before.
// Herdr's own "terminal" Ctrl+V line would win over a layout section, so the install moves
// it to "global": every other layout keeps Herdr's Ctrl+V. Claude Code's own settings are
// untouched, so Claude Code outside Herdr keeps Alt+V. keys.js keeps keys.json current
// across Herdr updates.

import { View, div } from "gpui-kit";
import { nextCommand, focused, agents, spaces, run, notify, checking } from "herdr";
import { syncKeys, reportSync } from "./keys.js";

// Claude Code reports itself as app "claude-code"; Herdr's program table names it "claude".
const isClaude = (a) => a.app === "claude-code" || a.program?.key === "claude";

function paste(cx) {
  const f = focused();
  const terminal = f?.terminal;
  if (terminal && cx.read_from_clipboard() === undefined) {
    // A space on another machine keeps Herdr's paste: it copies the image over there.
    const local = spaces().find((s) => s.id === f.space)?.machine === null;
    const agent = agents().find((a) => a.address === terminal);
    if (local && agent && isClaude(agent)) {
      run("terminal.send_key", { keys: "alt-v", terminal });
      return;
    }
  }
  run("terminal.paste_image");
}

export default class PasteCustom extends View {
  init(_props, cx) {
    // herdr-app check runs init for real: no key sync there, and a waiting loop would be
    // stranded on reload.
    if (checking()) return;
    cx.spawn(async (cx) => {
      try {
        reportSync(await syncKeys(cx));
      } catch (e) {
        notify({ title: "키 설정 맞추기 실패", body: `${e?.message ?? e}`, level: "error" });
      }
    });
    cx.spawn(async (cx) => {
      for (;;) {
        const command = await nextCommand();
        if (command !== "paste") continue;
        // Keep listening after a failure: a dead loop would leave Ctrl+V doing nothing.
        try {
          paste(cx);
        } catch (e) {
          notify({ title: "Ctrl+V 붙여넣기 실패", body: `${e?.message ?? e}`, level: "error" });
        }
      }
    });
  }

  render() {
    return div();
  }
}
