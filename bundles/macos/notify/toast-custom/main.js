// Herdr's notifications go to the macOS Notification Center instead of the
// in-window toast; a layout names this mod in its "toast" field.
//
// - Agent notices post nothing while Herdr is the frontmost app (Herdr's own
//   sound still plays), and the banners they left are removed the moment
//   Herdr becomes frontmost again.
// - Other notices (a settings error, a machine login) always post a banner and
//   are never removed, so a failure cannot disappear unseen.
// - A notice that cannot be posted is drawn in the window with the reason.
//
// The same mod runs twice: as the toast overlay Herdr opens for each notice,
// and as a zero-size block in the layout (props {"watch": true}) that sees
// Herdr come to the front.

import { View, div, image } from "gpui-kit";
import { v_flex, h_flex } from "gpui-base";
import { props, closeOverlay, run, theme, exec, window, shared, setShared, notify, checking } from "herdr";

const DOT = { error: "blocked", warning: "working", success: "done", info: "accent" };
// Agent banners still in Notification Center, removed on return.
const POSTED = "toast-custom.posted";

const quote = (s) => "'" + String(s).replace(/'/g, "'\\''") + "'";
const agentOf = (p) => (p.action?.name === "agent.focus" ? p.action.args?.terminal : undefined);
const posted = () => (Array.isArray(shared(POSTED)) ? shared(POSTED) : []);
// Herdr writes an agent notice's body as "<space> / <tab>"; the person wants a middle dot.
const bodyOf = (p) => {
  const b = p.body ?? "";
  const i = agentOf(p) ? b.lastIndexOf(" / ") : -1;
  return i < 0 ? b : `${b.slice(0, i)} · ${b.slice(i + 3)}`;
};

async function notifier(args) {
  const r = await exec("terminal-notifier", args);
  if (r.code !== 0) throw new Error(`terminal-notifier ${r.code}: ${(r.stderr || r.stdout).trim().split("\n")[0]}`);
}

async function removeBanners(groups) {
  const failed = [];
  for (const g of groups) {
    try {
      await notifier(["-remove", g]);
    } catch (e) {
      failed.push({ g, why: `${e?.message ?? e}` });
    }
  }
  const kept = new Set(failed.map((f) => f.g));
  setShared(POSTED, posted().filter((g) => !groups.includes(g) || kept.has(g)));
  if (failed.length) {
    notify({ title: "Herdr 알림을 지우지 못했습니다", body: failed.map((f) => `${f.g}: ${f.why}`).join(", "), level: "error" });
  }
}

export default class SystemToast extends View {
  init(_props, cx) {
    const p = props() ?? {};
    if (p.watch) {
      // false, so banners left from before a restart go on the first activation.
      this.wasActive = false;
      return;
    }
    this.failed = null;
    // herdr-app check runs this once with no notice: posting would leave an
    // empty "Herdr" banner in Notification Center.
    if (checking()) return;
    const agent = agentOf(p);
    if (agent && window().active) {
      closeOverlay(p.overlay);
      return;
    }
    cx.spawn(async (cx) => {
      try {
        // A click relaunches terminal-notifier after this mod is gone, with
        // launchd's PATH, so the action runs through the CLI's full path.
        const which = await exec("/usr/bin/which", ["herdr-app"]);
        const cli = which.stdout.trim();
        if (which.code !== 0 || !cli) throw new Error("herdr-app CLI not found on PATH");
        // One entry per agent: a newer notice replaces the older one.
        const group = agent ? `herdr-${agent}` : `herdr-notice-${p.title ?? "notice"}`;
        const args = [
          "-title", p.title || "Herdr",
          "-message", bodyOf(p) || p.title || "Herdr",
          "-group", group,
          "-activate", "dev.herdr.app",
        ];
        if (p.action?.name) {
          args.push("-execute", `${quote(cli)} do ${quote(p.action.name)} ${quote(JSON.stringify(p.action.args ?? {}))}`);
        }
        await notifier(args);
        closeOverlay(p.overlay);
        if (agent) {
          setShared(POSTED, [...new Set([...posted(), group])]);
          // Herdr came to the front while this was posting.
          if (window().active) await removeBanners([group]);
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
        const groups = posted();
        cx.spawn(async () => removeBanners(groups));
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
          .child(div().truncate().text_size(11).text_color(t.blocked).child(`macOS 알림 실패 · ${this.failed}`)),
      );
  }
}
