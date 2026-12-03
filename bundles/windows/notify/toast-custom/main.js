// Herdr's notifications go to Windows notifications instead of the in-window
// toast; a layout names this mod in its "toast" field.
//
// - Agent notices post nothing while Herdr is the foreground app (Herdr's own
//   sound still plays), and the notifications they left are removed the moment
//   Herdr comes to the front again.
// - Other notices (a settings error, a machine login) always post and are never
//   removed, so a failure cannot disappear unseen.
// - A notice that cannot be posted is drawn in the window with the reason.
//
// The same mod runs twice: as the toast overlay Herdr opens for each notice,
// and as a zero-size block in the layout (props {"watch": true}) that sees
// Herdr come to the front.
//
// Windows build: toast.ps1 (Windows PowerShell, WinRT) posts and removes the
// notifications under the app id Herdr.Notify; a click opens the herdr-toast:
// protocol, handled by herdr-toast.exe (built from herdr-toast.cs). Both are
// registered under HKCU.

import { View, div, image } from "gpui-kit";
import { v_flex, h_flex } from "gpui-base";
import { props, closeOverlay, run, theme, exec, window, shared, setShared, notify, appHome, checking } from "herdr";

const DOT = { error: "blocked", warning: "working", success: "done", info: "accent" };
// Agent notifications still in the notification center, removed on return.
const POSTED = "toast-custom.posted";
const TOAST = `${appHome()}\\mods\\toast-custom\\toast.ps1`;

const agentOf = (p) => (p.action?.name === "agent.focus" ? p.action.args?.terminal : undefined);
const posted = () => (Array.isArray(shared(POSTED)) ? shared(POSTED) : []);
// Herdr writes an agent notice's body as "<space> / <tab>"; the person wants a middle dot.
const bodyOf = (p) => {
  const b = p.body ?? "";
  const i = agentOf(p) ? b.lastIndexOf(" / ") : -1;
  return i < 0 ? b : `${b.slice(0, i)} · ${b.slice(i + 3)}`;
};
// A notification tag holds at most 64 characters; app notices are keyed by a hash of their title.
const hash = (s) => {
  let h = 2166136261;
  for (const c of String(s)) h = Math.imul(h ^ c.codePointAt(0), 16777619) >>> 0;
  return h.toString(16);
};

async function notifier(args) {
  const r = await exec("powershell.exe", ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", TOAST, ...args]);
  if (r.code !== 0) throw new Error(`toast.ps1 ${r.code}: ${(r.stderr || r.stdout).trim().split("\n")[0]}`);
}

async function removeToasts(tags) {
  let why = null;
  try {
    await notifier(["remove", ...tags]);
  } catch (e) {
    why = `${e?.message ?? e}`;
  }
  setShared(POSTED, why ? posted() : posted().filter((t) => !tags.includes(t)));
  if (why) notify({ title: "Herdr 알림을 지우지 못했습니다", body: `${tags.join(", ")}: ${why}`, level: "error" });
}

export default class SystemToast extends View {
  init(_props, cx) {
    const p = props() ?? {};
    if (p.watch) {
      // false, so notifications left from before a restart go on the first activation.
      this.wasActive = false;
      return;
    }
    this.failed = null;
    // herdr-app check runs this once with no notice: posting would leave an empty "Herdr" notification.
    if (checking()) return;
    const agent = agentOf(p);
    if (agent && window().active) {
      closeOverlay(p.overlay);
      return;
    }
    cx.spawn(async (cx) => {
      try {
        // One entry per agent: a newer notice replaces the older one.
        const tag = agent ? `herdr-${agent}` : `herdr-notice-${hash(p.title ?? "notice")}`;
        const uri = agent ? `herdr-toast:focus/${agent}` : "herdr-toast:show";
        await notifier(["post", tag, p.title || "Herdr", bodyOf(p) || p.title || "Herdr", uri]);
        closeOverlay(p.overlay);
        if (agent) {
          setShared(POSTED, [...new Set([...posted(), tag])]);
          // Herdr came to the front while this was posting.
          if (window().active) await removeToasts([tag]);
        }
        return;
      } catch (e) {
        this.failed = `${e?.message ?? e}`;
      }
      cx.notify();
    });
  }

  render(cx) {
    const p = props() ?? {};
    if (p.watch) {
      const active = window().active;
      if (active && !this.wasActive && posted().length) {
        const tags = posted();
        cx.spawn(async () => removeToasts(tags));
      }
      this.wasActive = active;
      return div();
    }
    if (!this.failed) return div();
    const t = theme();
    // A replacement toast is sized by its content, so the card says its size.
    return h_flex()
      .id("toast-custom")
      .w(420)
      .h(84)
      .px(18)
      .gap(12)
      .items_center()
      .bg(t.popover)
      .cursor_pointer()
      .hover((s) => s.bg(t.hover))
      .on_click(() => {
        if (p.action?.name) run(p.action.name, p.action.args ?? {});
        closeOverlay(p.overlay);
      })
      .child(p.icon ? image(p.icon).w(18).h(18).flex_none() : div().size(8).rounded(4).flex_none().bg(t[DOT[p.level] ?? "accent"]))
      .child(
        v_flex()
          .flex_1()
          .overflow_hidden()
          .child(div().truncate().font_semibold().text_size(13).text_color(t.foreground).child(p.title ?? ""))
          .when(Boolean(p.body), (el) => el.child(div().truncate().text_size(12).text_color(t.muted).child(bodyOf(p))))
          .child(div().truncate().text_size(11).text_color(t.blocked).child(`Windows 알림 실패 · ${this.failed}`)),
      );
  }
}
