import { div, image, svg } from "gpui-kit";
import { h_flex, v_flex } from "gpui-base";
import { agents, terminals, panes, focused, spaces, hc, run, shared, setAgentOrder, window, layoutOptions, openOverlay, notify } from "herdr";
import { SELF, STORE_KEY, arrange, groupOf, moveTargets, placeBy, readStore } from "./groups.js";
import { fill, menuHeight } from "./groupmenus.js";
import { TabKeeper, change, liveEnv, serveRequests } from "./live.js";

// A drop past the rows of a space, or on the other sessions while dragging a group: after all groups.
const LAST = Symbol("after all groups");

const rank = { blocked: 4, done: 3, working: 2, idle: 1 };
const urgency = status => rank[status] ?? 0;
const sections = { blocked: "Needs you", done: "Done", working: "Working", idle: "Idle" };
export const groupedBySpace = () => shared("agents.sort") === "grouped";

// Keep the same title rules as the shipped Agents list.
const clean = s => (s ?? "").replace(/^(?:\[ [!.] \] |[✋⏳]\uFE0F?(?=\s)|(?!(?:\p{Emoji}\uFE0F|[#*]\u20E3))[^\p{L}\p{N}\p{Ps}\p{Pi}\p{Emoji_Presentation}])+/u, "").trim();

function labelsFor(list) {
  const leads = new Map();
  for (const pane of panes()) {
    if (!pane.terminal) continue;
    const lead = leads.get(pane.tab);
    if (!lead || (!lead.program?.agent && (pane.program?.agent || (!lead.focused && pane.focused)))) leads.set(pane.tab, pane);
  }
  const tabs = new Map(spaces().flatMap(s => s.tabs).map(tab => [tab.id, tab]));
  const counts = new Map();
  for (const a of list) counts.set(a.tab, (counts.get(a.tab) ?? 0) + 1);
  const labels = new Map();
  const seen = new Map();
  for (const a of list) {
    const tab = tabs.get(a.tab);
    const many = counts.get(a.tab) > 1;
    const lead = many ? a : leads.get(a.tab);
    const program = lead?.program?.name;
    const live = clean(lead?.title);
    const path = /^[~/]|^[A-Za-z]:\\/.test((lead?.title ?? "").replace(/^[^\p{L}\p{N}~/]+/u, ""));
    const telling = live && live !== (lead?.terminal ?? lead?.address) && live !== program && !path && !live.includes("@") && live.toLowerCase() !== lead?.program?.key;
    const label = tab ? ((tab.name === program || !tab.named || many) && telling ? live : tab.name) : a.title || a.program?.name || "";
    const detail = /^\d+$/.test(label) ? null : label;
    const key = JSON.stringify([a.space_name, detail]);
    seen.set(key, (seen.get(key) ?? 0) + 1);
    labels.set(a.address, { label, detail, key });
  }
  for (const entry of labels.values()) {
    if (entry.detail === null && seen.get(entry.key) > 1) entry.detail = entry.label;
  }
  return labels;
}

function age(ms) {
  const minutes = Math.floor(ms / 60000);
  if (minutes < 1) return "<1m";
  if (minutes < 60) return `${minutes}m`;
  const hours = Math.floor(minutes / 60);
  return hours < 24 ? `${hours}h` : `${Math.floor(hours / 24)}d`;
}

function appIcon(program, size, t) {
  if (!program?.icon) return null;
  return program.tint
    ? svg(program.icon).size(size).flex_none().text_color(t.foreground)
    : image(program.icon).size(size).flex_none();
}

// The line on the left of rows of one tab: from the first row's middle to the last row's.
function sameTab(t, part) {
  return div().absolute().left(2).w(2).bg(t.dim).top(part === "first" ? 15 : 0).bottom(part === "last" ? 15 : 0)
    .when(part === "first", el => el.rounded_t(1)).when(part === "last", el => el.rounded_b(1));
}

function mark(t, status, compact = false) {
  if (status === "blocked") return h_flex().h(18).px(compact ? 4 : 6).flex_none().items_center().justify_center().rounded(5)
    .bg(t.blocked + "26").text_color(t.blocked).text_size(10.5).font_semibold().child(compact ? "!" : "Needs you");
  const slot = h_flex().w(14).flex_none().items_center().justify_center();
  if (status === "working") return slot.child(svg("mods/workspace-chrome/spinner.svg").size(12).text_color(t.working).spin(900));
  const dot = div().size(7).rounded_full();
  if (status === "idle") return slot.child(dot.border(1.5).border_color(t.idle ?? t.dim));
  return status === "done" ? slot.child(dot.bg(t.done)) : slot;
}

// Agent address -> helpers folded (true) or shown (false), as the person last chose. Read fresh
// each time: several copies of this mod share the store, and none may write over another's click.
function helperChoices() {
  try {
    const value = JSON.parse(localStorage.getItem("helpers.folded") ?? "{}");
    return value && typeof value === "object" && !Array.isArray(value) ? value : {};
  } catch { return {}; }
}
const saveHelperChoices = choices => localStorage.setItem("helpers.folded", JSON.stringify(choices));

export class AgentList {
  constructor(cx, persist) {
    this.persist = persist;
    this.idleOpen = localStorage.getItem("idle.open") === "true";
    this.folded = new Set();
    this.pendingPins = new Map();
    this.writingPins = new Set();
    this.restoringPins = new Set();
    try { this.changed = JSON.parse(localStorage.getItem("agents.changed") ?? "{}"); }
    catch { this.changed = {}; }
    if (!this.changed || typeof this.changed !== "object" || Array.isArray(this.changed)) this.changed = {};

    if (persist) cx.timer.every(30000, cx => { if (window()?.visible && agents().length) cx.notify(); });
    // Only the list's own copy moves tabs. A tab moved elsewhere does not redraw this list (an
    // outside tab.move went unseen for about 13 s), so it also looks every second.
    this.keeper = persist ? new TabKeeper() : null;
    if (persist) serveRequests(cx, this.keeper);
    if (persist) cx.timer.every(1000, () => {
      let store;
      try { store = readStore(shared(STORE_KEY)); } catch { this.keeper.unreadable(); return; } // the list shows why
      this.keeper.keep(store, Date.now());
    });
    this.drag = null;
    this.dragged = false;
  }

  // Dragging in the list grouped by space. A press arms it; moving 5 px starts it; release drops on
  // the row last hovered. drag: { kind: "row" | "group", space, key, address | name, over }.
  press(source, e) {
    this.dragged = false;
    this.drag = { ...source, from: e.position, active: false, over: null };
  }

  dragMove(e, cx) {
    const d = this.drag;
    if (!d) return;
    if (e.pressed_button !== "left") {
      this.drag = null;
      if (d.active) cx.notify();
    } else if (!d.active && Math.hypot(e.position.x - d.from.x, e.position.y - d.from.y) > 4) {
      d.active = true;
      this.dragged = true;
      cx.notify();
    }
  }

  // target: { space, key, kind: "row" | "header" | "end", address?, group?, name?, tab?, unit? }, or
  // null. A session lands before a row when the pointer is in the row's upper half, after it in the
  // lower half, so a group's first and last places can be reached from either direction. The rows of
  // one tab (unit: their addresses) count as one: a session lands before or after them all, by the
  // pointer's half of them together, and never among its own tab's rows.
  hoverTarget(target, cx, e = null, side = null) {
    const d = this.drag;
    if (!d?.active) return;
    let half = side ?? (e?.local_position && e.bounds && e.local_position.y >= e.bounds.height / 2 ? "after" : "before");
    let over = target && target.space === d.space && target.key !== d.key ? { ...target, side: half } : null;
    if (over?.kind === "row" && d.kind === "row" && over.tab === d.tab) over = null;
    if (over?.unit?.length > 1) {
      if (side === null && e?.local_position && e.bounds) {
        half = over.unit.indexOf(over.address) + e.local_position.y / e.bounds.height >= over.unit.length / 2 ? "after" : "before";
      }
      const address = half === "before" ? over.unit[0] : over.unit.at(-1);
      over = { ...over, key: `r:${address}`, address, side: half };
    }
    if (over?.key !== d.over?.key || over?.side !== d.over?.side) { d.over = over; cx.notify(); }
  }

  release(cx) {
    const d = this.drag;
    this.drag = null;
    if (!d?.active) return;
    if (d.over) this.drop(d, d.over);
    cx.notify();
  }

  // A click that ends a drag is not a click.
  consumeClick() {
    const was = this.dragged;
    this.dragged = false;
    return was;
  }

  overGroup(d) {
    const o = d.over;
    if (!o) return null;
    return o.kind === "header" ? o.name : o.kind === "row" && o.group ? o.group : LAST;
  }

  drop(d, over) {
    try {
      const groups = readStore(shared(STORE_KEY))[d.space] ?? [];
      if (d.kind === "group") {
        const target = this.overGroup(d);
        if (target === d.name) return;
        const others = groups.filter(g => g.name !== d.name);
        const index = target === LAST ? others.length : others.findIndex(g => g.name === target) + (over.side === "after" ? 1 : 0);
        change({ op: "order", space: d.space, name: d.name, index });
        return;
      }
      if (over.kind === "header") change({ op: "move", group: over.name, terminals: [d.address] });
      else if (over.kind === "row" && over.group) {
        // The place counts after the dragged session's whole tab has left, before or after the
        // whole tab of the row it lands by.
        const env = liveEnv();
        const members = groups.find(g => g.name === over.group).members;
        const index = placeBy(members, env.tabMates(d.address), env.tabMates(over.address), over.side);
        change({ op: "move", group: over.group, terminals: [d.address], index });
      } else {
        if (groupOf(groups, d.address) !== null) change({ op: "remove", terminals: [d.address] });
        const tabOf = address => agents().find(a => a.address === address)?.tab;
        const tab = tabOf(d.address);
        this.keeper?.placeNext(d.space, over.kind === "end" ? { tab, end: true } : { tab, [over.side]: tabOf(over.address) });
      }
    } catch (err) {
      notify({ title: "Group not changed", body: err.message, level: "error" });
    }
  }

  // The drop line or mark a row or header shows, and whether it is the one being dragged.
  dropLine(t, el, line) {
    return el.when(Boolean(line), el => el.child(div().absolute().left(0).right(0).h(2).bg(t.accent)
      .when(line === "top", l => l.top(0)).when(line === "bottom", l => l.bottom(0))));
  }

  restorePins(all) {
    const stored = localStorage.getItem("agents.pendingPins");
    if (!stored) return;
    let pins;
    try { pins = JSON.parse(stored); } catch { return; }
    if (!Array.isArray(pins) || !pins.length) return;

    const live = new Map(all.filter(terminal => terminal.state === "live").map(terminal => [terminal.address, terminal]));
    // The core's label is the confirmation, even if the write was sent earlier.
    const pending = pins.filter(address => {
      if (typeof address !== "string" || !address) return false;
      const terminal = live.get(address);
      if (!terminal || terminal.labels?.["herdr.pinned"]) {
        this.restoringPins.delete(address);
        return !terminal;
      }
      if (!this.restoringPins.has(address)) {
        this.restoringPins.add(address);
        run("terminal.pin", { terminal: address, pinned: true });
      }
      return true;
    });
    if (pending.length !== pins.length) localStorage.setItem("agents.pendingPins", JSON.stringify(pending));
  }

  togglePin(agent, cx) {
    const request = this.pendingPins.get(agent.address);
    this.writePin(agent.address, !(request?.visible ? request.pinned : agent.pinned), cx);
  }

  writePin(address, pinned, cx) {
    const request = { pinned, accepted: false, visible: true };
    this.pendingPins.set(address, request);
    this.hovered = null;
    cx.notify();
    // The feedback can expire while an older request still holds up this one.
    cx.timer.after(4000, cx => {
      if (this.pendingPins.get(address) !== request) return;
      request.visible = false;
      if (request.accepted) this.pendingPins.delete(address);
      cx.notify();
    });

    // Use the same core label as terminal.pin, with a result we can check.
    // Serialize clicks on one row so a slow pin cannot overwrite a newer unpin.
    if (this.writingPins.has(address)) return;
    this.writingPins.add(address);
    cx.spawn(async cx => {
      try {
        for (let next = this.pendingPins.get(address); next; next = this.pendingPins.get(address)) {
          let accepted = false;
          try {
            const result = await hc(["label", address, `herdr.pinned=${next.pinned ? "1" : ""}`]);
            accepted = result.code === 0;
          } catch {}
          if (this.pendingPins.get(address) !== next) continue;
          if (accepted && next.visible) next.accepted = true;
          else this.pendingPins.delete(address);
          cx.notify();
          break;
        }
      } finally {
        this.writingPins.delete(address);
      }
    });
  }

  track(list, now) {
    let dirty = false;
    for (const a of list) {
      const status = a.status === "done" ? "idle" : a.status;
      const previous = this.changed[a.address];
      if ((previous?.s ?? previous?.status) === status) continue;
      this.changed[a.address] = { s: status, at: now };
      dirty = true;
    }
    if (!dirty) return;
    const addresses = new Set(list.map(a => a.address));
    for (const [address, entry] of Object.entries(this.changed)) {
      if (!addresses.has(address) && now - entry.at > 30 * 86400000) {
        delete this.changed[address];
      }
    }
    // A fold outlives its agent only as long as the agent's age record does.
    if (this.persist) {
      const choices = helperChoices();
      const stale = Object.keys(choices).filter(a => !addresses.has(a) && !(a in this.changed));
      if (stale.length) { for (const a of stale) delete choices[a]; saveHelperChoices(choices); }
    }
    if (this.persist) localStorage.setItem("agents.changed", JSON.stringify(this.changed));
  }

  // tabLine: "first", "middle" or "last" for a row among others of the same tab, which a line on
  // their left joins.
  row(t, a, { label, detail }, members, now, byPriority, folded, forced, { indent = 0, onMenu = null, target = null, tabLine = null } = {}) {
    const toggle = (_e, cx) => {
      cx.stop_propagation();
      saveHelperChoices({ ...helperChoices(), [a.address]: !folded });
      cx.notify();
    };
    const duration = age(now - this.changed[a.address].at);
    const machine = a.address.includes("/") ? a.address.split("/")[0] : null;
    const pic = appIcon(a.program, 15, t);
    const full = byPriority || a.pinned;
    const title = full ? a.space_name || label : detail ?? (/^\d+$/.test(label) ? a.program?.name || label : label);
    const helperStatus = members.reduce((top, kid) => urgency(kid.status) > urgency(top) ? kid.status : top, null);
    const d = this.drag?.active ? this.drag : null;
    const line = target && d?.kind === "row" && d.over?.key === target.key ? (d.over.side === "after" ? "bottom" : "top") : null;
    return this.dropLine(t, h_flex().id(`agent-${a.address}`).relative().h(30).px(8).gap(7).rounded(7).flex_none().items_center()
      .when(indent > 0, el => el.ml(indent))
      .when(Boolean(tabLine), el => el.child(sameTab(t, tabLine)))
      .when(Boolean(onMenu), el => el.on_mouse_down("right", onMenu))
      .when(Boolean(target), el => el
        .on_mouse_down("left", e => this.press({ kind: "row", space: target.space, key: target.key, address: a.address, tab: a.tab }, e)))
      // A row that takes no drop (pinned, under a running parent) clears the place while dragging.
      .on_mouse_move((e, cx) => this.hoverTarget(target, cx, e))
      // A dragged session takes its whole tab along.
      .when(Boolean(target) && d?.kind === "row" && d.tab === a.tab, el => el.opacity(0.5))
      .when(a.focused, el => el.bg(t.selected))
      .hover(s => s.bg(t.hover)).cursor_pointer()
      .tooltip([a.space_name, detail, machine].filter(Boolean).join(" · "))
      .on_hover((over, cx) => {
        if (over) this.hovered = a.address;
        else if (this.hovered === a.address) this.hovered = null;
        cx.notify();
      })
      .on_click(() => { if (!this.consumeClick()) run("pane.focus", { pane: a.pane }); })
      .when(Boolean(pic), el => el.child(div().id(`agent-icon-${a.address}`).flex_none().child(pic)
        .when(members.length > 0 && !forced, icon => icon.on_click(toggle))))
      .child(h_flex().flex_1().min_w(0).items_center().gap(5)
        .child(div().min_w(0).max_w(full && detail ? 112 : 200).truncate().text_color(a.status === "idle" && !a.focused ? t.muted : t.foreground).child(title))
        .when(full && Boolean(detail), el => el.child(div().flex_1().min_w(0).truncate().text_color(t.dim).child(`· ${detail}`))))
      .when(Boolean(machine), el => el.child(div().text_size(10).text_color(t.dim).child(machine)))
      .when(members.length > 0, el => el.child(h_flex().id(`helper-fold-${a.address}`).gap(2).flex_none().items_center()
        .text_size(11.5).text_color(folded ? t[helperStatus] ?? t.dim : t.dim)
        .when(!forced, btn => btn.h(18).px(3).rounded(4).cursor_pointer()
          .hover(s => s.bg(t.hover).text_color(t.foreground))
          .on_click(toggle).tooltip(folded ? "Show helpers" : "Hide helpers"))
        .child(svg(`mods/workspace-chrome/chevron-${folded ? "right" : "down"}.svg`).size(11))
        .when(folded, btn => btn.child(String(members.length)))))
      .when(this.hovered === a.address, el => el.child(
        div().id(`pin-${a.address}`).p(2).rounded(4).flex_none().text_color(t.dim).cursor_pointer()
          .hover(s => s.bg(t.hover).text_color(t.foreground))
          .tooltip(a.pinned ? "Unpin" : "Pin to the top")
          .on_click((_e, cx) => {
            cx.stop_propagation();
            this.togglePin(a, cx);
          })
          .child(svg(`mods/workspace-chrome/${a.pinned ? "pin-off" : "pin"}.svg`).size(13))))
      .when(this.hovered !== a.address, el => el.child(div().flex_none().text_size(11.5).text_color(t.dim).child(duration)))
      .child(mark(t, a.status, byPriority && !a.pinned)), line);
  }

  // through: the row sits between rows of one tab, and their line runs past it.
  subRow(t, parent, { terminal: k, status, lines }, shown, listed, byPriority, indent = 0, target = null, through = false) {
    const pic = appIcon(k.program, 14, t);
    return h_flex().id(`helper-${parent}-${k.address}`).relative().h(26).pl(28).pr(8).rounded(7).flex_none().items_center()
      .when(indent > 0, el => el.ml(indent))
      .when(through, el => el.child(sameTab(t, "middle")))
      // A drop on a helper row is a drop on the row it hangs off.
      .when(Boolean(target), el => el.on_mouse_move((_e, cx) => this.hoverTarget(target, cx, null, "after")))
      .when(k.address === shown, el => el.bg(t.selected)).hover(s => s.bg(t.hover)).cursor_pointer()
      .on_click(() => run(listed.has(k.address) ? "pane.focus" : "terminal.peek", { terminal: k.address }))
      .children(lines.map(line => div().self_start().mt(-4).w(9).h(17).mr(4).flex_none()
        .when(Boolean(line), el => el.border_l(1.5).border_color(t.input))
        .when(line === "└" || line === "├", el => el.border_b(1.5).rounded_bl(6))))
      .when(Boolean(pic), el => el.child(div().mr(8).child(pic)))
      .child(div().flex_1().min_w(0).truncate().text_color(k.address === shown ? t.foreground : t.muted).child(k.name || k.template || k.program?.name || k.address))
      .child(mark(t, status, byPriority));
  }

  rows(t, rail) {
    const all = terminals();
    if (this.persist) this.restorePins(all);
    const list = agents().map(agent => {
      const request = this.pendingPins.get(agent.address);
      if (!request?.visible) return agent;
      if (request.accepted && agent.pinned === request.pinned) {
        this.pendingPins.delete(agent.address);
        return agent;
      }
      return { ...agent, pinned: request.pinned };
    });
    const listed = new Map(list.map(a => [a.address, a.status]));
    const families = new Map();
    for (const k of all) {
      if (!k.parent || k.state !== "live") continue;
      if (!families.has(k.parent)) families.set(k.parent, []);
      families.get(k.parent).push(k);
    }
    const tree = (parent, lead = []) => {
      const members = families.get(parent) ?? [];
      return members.flatMap((k, i) => {
        const last = i === members.length - 1;
        const status = listed.get(k.address) ?? (k.status === "error" ? "blocked" : k.status === "done" ? "idle" : k.status);
        return [{ terminal: k, status, lines: [...lead, last ? "└" : "├"] }, ...tree(k.address, [...lead, last ? "" : "│"])];
      });
    };
    const helpers = new Map(list.map(a => [a.address, tree(a.address)]));
    const nested = new Set([...helpers.values()].flatMap(ks => ks.map(k => k.terminal.address)));
    const status = a => [a.status, ...helpers.get(a.address).map(k => k.status === "done" ? "idle" : k.status)]
      .reduce((top, next) => urgency(next) > urgency(top) ? next : top, null);
    const now = Date.now();
    this.track(list, now);
    const top = list.filter(a => rail || a.pinned || !nested.has(a.address)).map(a => ({ agent: a, state: status(a) }));
    const byPriority = !groupedBySpace();
    if (byPriority) top.sort((a, b) => urgency(b.state) - urgency(a.state)
      || this.changed[b.agent.address].at - this.changed[a.agent.address].at
      || b.agent.seq - a.agent.seq);
    const pinned = top.filter(item => item.agent.pinned);
    const rest = top.filter(item => !item.agent.pinned);
    // Grouped by space: each space's groups (groups.js) first, then its other rows, and navigation in
    // that order. A row whose parent runs shows under the parent and joins no group.
    let store = {}, storeError = null;
    try { store = readStore(shared(STORE_KEY)); } catch (err) { storeError = err.message; }
    // The tab bar follows the groups whatever this list shows.
    if (this.keeper && storeError === null) this.keeper.keep(store, now);
    else if (this.keeper) this.keeper.unreadable();
    const terminal = new Map(all.map(k => [k.address, k]));
    const live = new Set(all.filter(k => k.state === "live").map(k => k.address));
    const free = ({ agent }) => !(terminal.get(agent.address)?.parent && live.has(terminal.get(agent.address).parent));
    const arranged = new Map();
    if (!byPriority && !rail) {
      for (const item of rest) {
        if (!arranged.has(item.agent.space)) arranged.set(item.agent.space, []);
        arranged.get(item.agent.space).push(item);
      }
      for (const [space, items] of arranged) arranged.set(space, arrange(items, store[space] ?? [], it => free(it) ? it.agent.address : null));
      rest.splice(0, rest.length, ...[...arranged.values()].flatMap(({ groups, loose }) => [...groups.flatMap(g => g.members), ...loose]));
    }

    const ordered = [...pinned, ...rest];
    setAgentOrder(ordered.map(({ agent }) => agent.address));
    // A fixed cell centered in the rail: the rail is wider where window buttons sit above it.
    if (rail) return ordered.map(({ agent: a }, i) => h_flex().flex_none().justify_center().child(h_flex().id(`agent-${a.address}`).w(36).h(26).px(1).gap(3)
      .rounded(6).flex_none().items_center().when(a.focused, el => el.bg(t.selected)).hover(s => s.bg(t.hover))
      .tooltip(`${a.space_name} · ${a.tab_name}`).on_click(() => run("pane.focus", { pane: a.pane }))
      .child(h_flex().flex_1().min_w(0).justify_end().child(appIcon(a.program, 15, t) ?? div().text_color(a.focused ? t.foreground : t.muted).child(String(i + 1))))
      .child(mark(t, a.status, true))));

    const titles = labelsFor(ordered.map(({ agent }) => agent));
    const shown = focused()?.agent;
    const groups = pinned.length ? [{ id: "pinned", label: "Pinned", members: pinned }] : [];
    for (const item of rest) {
      const { agent, state } = item;
      const section = state ?? "idle";
      const id = byPriority ? `status-${section}` : `space-${agent.space}`;
      if (groups.at(-1)?.id === id) groups.at(-1).members.push(item);
      else groups.push({ id, label: byPriority ? sections[section] : agent.space_name, members: [item], state: byPriority ? section : null });
    }
    const problem = storeError === null ? [] : [div().px(16).py(4).text_size(12).line_height("18px").text_color(t.blocked)
      .child(`Groups not shown: ${storeError}`)];
    return [...problem, ...groups.flatMap(({ id, label, members, state }) => {
      const idle = state === "idle";
      const open = idle ? this.idleOpen : !this.folded.has(id);
      const top = members.reduce((top, { agent }) => urgency(agent.status) > urgency(top) ? agent.status : top, null);
      const header = h_flex().id(`agent-section-${id}`).mt(4).h(26).px(8).gap(7).flex_none().items_center().text_size(11.5)
        .text_color(idle ? t.muted : t[state] ?? t.dim).child(div().font_medium().truncate().child(label))
        .when(byPriority || !open, el => el.child(div().text_color(t.dim).child(String(members.length))))
        .rounded(7).hover(s => s.bg(t.hover)).cursor_pointer()
        .on_mouse_move((_e, cx) => this.hoverTarget(null, cx))
        .on_click((_e, cx) => {
          if (idle) {
            this.idleOpen = !open;
            if (this.persist) localStorage.setItem("idle.open", String(this.idleOpen));
          } else if (open) this.folded.add(id);
          else this.folded.delete(id);
          cx.notify();
        })
        .child(div().flex_1())
        .when(!open && !byPriority && top && top !== "idle", el => el.child(mark(t, top, true)))
        .when(!open || idle, el => el.child(svg(`mods/workspace-chrome/chevron-${open ? "down" : "right"}.svg`).size(13).text_color(t.dim)));
      const choices = helperChoices();
      const tabLines = new Map();
      const render = ({ agent: a }, indent = 0, onMenu = null, target = null) => {
        const kids = helpers.get(a.address);
        const forced = kids.some(k => k.status === "blocked");
        // Until the person chooses, the layout's option decides; a helper that needs you always shows.
        const folded = (choices[a.address] ?? layoutOptions().helpers === "folded") && !forced;
        const tabLine = tabLines.get(a.address) ?? null;
        const through = tabLine === "first" || tabLine === "middle";
        return [this.row(t, a, titles.get(a.address), kids, now, byPriority, folded, forced, { indent, onMenu, target, tabLine }),
          ...(folded ? [] : kids.map(k => this.subRow(t, a.address, k, shown, listed, byPriority, indent, target, through)))];
      };
      if (!open) return [header];
      const space = members[0].agent.space;
      const block = id.startsWith("space-") ? arranged.get(space) : undefined;
      if (!block) return [header, ...members.flatMap(item => render(item))];
      // Rows of one tab sit next to each other (a group holds whole tabs); a line joins them, and
      // a drag takes them as one.
      const units = new Map();
      for (const list of [...block.groups.map(g => g.members), block.loose]) {
        list.forEach(({ agent: a }, i) => {
          const before = list[i - 1]?.agent.tab === a.tab, after = list[i + 1]?.agent.tab === a.tab;
          if (before || after) tabLines.set(a.address, before && after ? "middle" : before ? "last" : "first");
          if (!before) units.set(a.address, []);
          const unit = before ? units.get(list[i - 1].agent.address) : units.get(a.address);
          unit.push(a.address);
          units.set(a.address, unit);
        });
      }
      const movable = item => storeError === null && free(item);
      const menu = item => movable(item) ? () => this.openRowMenu(space, item.agent.address, store[space] ?? []) : null;
      const target = (item, group) => movable(item)
        ? { space, key: `r:${item.agent.address}`, kind: "row", address: item.agent.address, group, tab: item.agent.tab, unit: units.get(item.agent.address) }
        : null;
      const last = block.groups.at(-1)?.name;
      const d = this.drag?.active && this.drag.space === space ? this.drag : null;
      const end = { space, key: "end", kind: "end" };
      return [header,
        ...block.groups.map(g => this.groupBlock(t, id, space, g, g.name === last, storeError === null,
          item => render(item, 12, menu(item), target(item, g.name)))),
        ...block.loose.flatMap(item => render(item, 0, menu(item), target(item, null))),
        // Below the last other session is that row's lower half. A space whose sessions are all in
        // groups keeps a thin place for leaving them, always there so a drag moves nothing.
        ...(block.loose.length === 0 && block.groups.length > 0 && storeError === null
          ? [this.dropLine(t, div().id(`agent-drop-end-${space}`).relative().h(8)
            .on_mouse_move((_e, cx) => this.hoverTarget(end, cx)), d?.kind === "row" && d.over?.key === "end" ? "top" : null)] : [])];
    })];
  }

  // A group's header and, unless folded, its rows, in one block that drags as a whole. Folding is
  // kept like a space section's: in memory.
  groupBlock(t, section, space, { name, color, members }, last, movable, render) {
    const id = `${section}-group-${name}`;
    const open = !this.folded.has(id);
    const top = members.reduce((top, { agent }) => urgency(agent.status) > urgency(top) ? agent.status : top, null);
    const target = movable ? { space, key: `g:${name}`, kind: "header", name } : null;
    const d = this.drag?.active && this.drag.space === space ? this.drag : null;
    // Dragging a session onto the header puts it in the group; dragging a group shows where it lands.
    const into = d?.kind === "row" && d.over?.key === target?.key;
    const over = d?.kind === "group" ? this.overGroup(d) : null;
    const line = d?.kind === "group" && d.name !== name && (over === name || (over === LAST && last))
      ? (over === LAST || d.over.side === "after" ? "bottom" : "top") : null;
    const header = h_flex().id(`agent-${id}`).mt(2).h(26).px(8).gap(7).flex_none().items_center().text_size(11.5)
      .rounded(7).hover(s => s.bg(t.hover)).cursor_pointer()
      .when(into, el => el.bg(`${t.accent}33`))
      .when(Boolean(target), el => el
        .on_mouse_down("left", e => this.press({ kind: "group", space, key: target.key, name }, e))
        .on_mouse_move((_e, cx) => this.hoverTarget(target, cx)))
      .on_click((_e, cx) => {
        if (this.consumeClick()) return;
        if (open) this.folded.add(id);
        else this.folded.delete(id);
        cx.notify();
      })
      .on_mouse_down("right", () => this.openGroupMenu(space, name))
      .child(div().size(8).rounded(2).flex_none().bg(fill(t, color)))
      .child(div().min_w(0).truncate().font_medium().text_color(t.muted).child(name))
      .child(div().flex_none().text_color(t.dim).child(String(members.length)))
      .child(div().flex_1())
      .when(!open && top && top !== "idle", el => el.child(mark(t, top, true)))
      .child(svg(`mods/workspace-chrome/chevron-${open ? "down" : "right"}.svg`).size(13).text_color(t.dim));
    // A dragged group lands by the pointer's half of this whole block, header and sessions together;
    // this runs after the rows' own handlers and so has the last word.
    return this.dropLine(t, v_flex().id(`agent-block-${id}`).relative().flex_none()
      .when(Boolean(target), el => el.on_mouse_move((e, cx) => { if (this.drag?.kind === "group") this.hoverTarget(target, cx, e); }))
      .when(d?.kind === "group" && d.name === name, el => el.opacity(0.5))
      .child(header).children(open ? members.flatMap(render) : []), line);
  }

  openRowMenu(space, address, groups) {
    const current = groupOf(groups, address);
    const targets = moveTargets(groups, current).length;
    openOverlay({ mod: SELF, kind: "popup", width: 240,
      height: menuHeight((targets ? 1 : 0) + 1 + (current === null ? 0 : 1), current === null ? 0 : 1),
      props: { menu: "group-row", space, address } });
  }

  openGroupMenu(space, name) {
    openOverlay({ mod: SELF, kind: "popup", width: 236, height: menuHeight(3, 1), props: { menu: "group", space, name } });
  }
}
