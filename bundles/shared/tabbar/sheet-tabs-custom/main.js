// Modified copy of Herdr's built-in sheet-tabs mod (github.com/herdrdev/herdr-app,
// defaults/mods/sheet-tabs/main.js at v0.1.21), under the Apache License 2.0 in
// LICENSE-APACHE at the top of this bundle. Changes from it: unnamed tabs show
// their position number, in the tab bar and in the hidden-tab list, instead of
// an agent's session title; no tooltip on the active tab; scrolling over the tab
// bar never switches tabs, and the strip stays where it was scrolled; the
// hidden-tab counts are taken where the strip settles after a scroll past an end;
// the sidebar's session groups (sheet-side-custom) show as a line in the group's
// color along the top of its tabs, an empty group as a short stub of that line,
// and a dot in the hidden-tab list, never the group's name; a tab dragged in the
// bar joins the group of the tabs it lands among, or leaves its own, and a
// group's line or stub drags the whole group, the sidebar carrying out each drop that changes a group; a line
// shows where it lands.
import { View, div, svg, image, PathBuilder, Background } from "gpui-kit";
import { Button, h_flex, v_flex, ScrollHandle } from "gpui-base";
import { spaces, panes, checking, run, openOverlay, closeOverlay, props, theme, window, shared, setShared, layout, settings, notify } from "herdr";
import { SIDEBAR, DEFAULT_SIDEBAR_WIDTH, expanded, findNode, railWidth, sidebarMode, sidebarWidthKey, resizeSidebar, rememberWidth, toggleSidebar, hideSidebar, showSidebar } from "./sidebar.js";


const TAB_HEIGHT = 35;
// The sidebar mod sheet-side-custom keeps the session groups and the tabs in their order. It writes
// what this bar shows of them under VIEW_KEY, { <space id>: { groups: [{ name, color }], tabs:
// { <tab id>: { group, kind } } } }, and carries out the drops queued under DROP_KEY; its groups.js
// names both keys and holds the rules.
const VIEW_KEY = "sheet-side-custom.tabs";
const DROP_KEY = "sheet-side-custom.drops";
// The sidebar takes a drop on its next render; one still queued after this was never seen.
const DROP_WAIT_MS = 3000;
// A press that moves this far is a drag.
const DRAG_PX = 4;
const fill = (t, color) => (color?.startsWith("#") ? color : t[color]) ?? t.dim;

// Black or white text, whichever reads better on a program's background.
function inkOn(hex) {
  const lin = v => (v /= 255) <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
  const [r, g, b] = [1, 3, 5].map(i => lin(parseInt(hex.slice(i, i + 2), 16)));
  const light = 0.2126 * r + 0.7152 * g + 0.0722 * b;
  return (light + 0.05) / 0.05 >= 1.05 / (light + 0.05) ? "#000000" : "#ffffff";
}

function mix(background, foreground, weight) {
  return "#" + [1, 3, 5].map(i => {
    const base = parseInt(background.slice(i, i + 2), 16);
    const ink = parseInt(foreground.slice(i, i + 2), 16);
    return Math.round(base + (ink - base) * weight).toString(16).padStart(2, "0");
  }).join("");
}

function shownPanel(panel, body) {
  return panel && !panel.hidden ? body?.active ?? null : null;
}

function savedPanels() {
  try {
    const panels = JSON.parse(localStorage.getItem("panels") ?? "{}");
    if (panels && typeof panels === "object" && !Array.isArray(panels)) return panels;
  } catch {}
  return {};
}

export default class Tabs extends View {
  init(_props, cx) {
    // Opened as the popup listing tabs scrolled out of view.
    if (props()?.hidden) {
      this.menu = { ids: props().hidden, at: 0, focus: cx.focus_handle(), scroll: ScrollHandle.new() };
      this.menu.focus.focus();
      return;
    }
    // drag: { kind: "tab", tab } or { kind: "group", group, name }, with from, active and over.
    this.drag = null;
    this.dropped = false;
    this.scroll = ScrollHandle.new();
    this.shown = [];
    this.widths = new Map();
    this.edges = { left: [], right: [] };
    this.counts = "0|0";
  }

  // The scroll position only settles after layout: look once things have moved.
  measure(cx) {
    if (!this.shown.length || this.measuring) return;
    this.measuring = cx.timer.after(30, cx => {
      this.measuring = null;
      // Size observers schedule a fresh measurement when the strip gets space.
      const next = this.hidden(), key = e => `${e.left}|${e.right}`;
      if (key(next) !== key(this.edges)) { this.edges = next; cx.notify(); }
    });
  }

  // Tabs at least partly scrolled out of view on each side, nearest first.
  hidden() {
    const view = this.scroll.viewport_size().width;
    const left = [], right = [];
    if (view <= 0) return { left, right };
    let total = 0;
    for (const { id } of this.shown) {
      const w = this.widths.get(id);
      if (w === undefined) return this.edges;
      total += w;
    }
    // A scroll past either end springs back, also on a strip with nothing to scroll: count where
    // it settles, or a count shows for a moment on every scroll.
    const off = Math.min(Math.max(this.scroll.offset().x, 0), Math.max(total - view, 0));
    let x = 0;
    for (const { id, tab } of this.shown) {
      const w = this.widths.get(id);
      if (tab && x < off - 1) left.unshift(id);
      else if (tab && x + w > off + view + 1) right.push(id);
      x += w;
    }
    return { left, right };
  }

  // One space's groups as the sidebar last wrote them, or null before it has. A value of another
  // shape is told once and shows no groups.
  groupView(spaceId) {
    const all = shared(VIEW_KEY);
    if (all === undefined || all === null || spaceId === undefined) return null;
    const view = typeof all === "object" ? all[spaceId] : null;
    if (view === undefined) return null;
    if (view && Array.isArray(view.groups) && view.tabs && typeof view.tabs === "object") return view;
    const problem = `The shared value ${VIEW_KEY} for space ${spaceId} is not { groups, tabs }.`;
    if (this.viewProblem !== problem) {
      this.viewProblem = problem;
      notify({ title: "Tab groups not shown", body: problem, level: "error" });
    }
    return null;
  }

  // Dragging in the bar. A press arms it, moving DRAG_PX starts it, and the release drops it where
  // the pointer last pointed (this.drag.over), which the sidebar then carries out.
  press(source, e) {
    this.dropped = false;
    this.drag = { ...source, from: e.position, active: false, over: null };
  }

  dragMove(e, cx) {
    const d = this.drag;
    if (!d) return;
    if (e.pressed_button !== "left") {
      this.drag = null;
      if (d.active) cx.notify();
    } else if (!d.active && Math.hypot(e.position.x - d.from.x, e.position.y - d.from.y) > DRAG_PX) {
      d.active = true;
      cx.notify();
    }
  }

  // A release that ended a drag is not a click on the tab under it.
  consumeDrop() {
    const was = this.dropped;
    this.dropped = false;
    return was;
  }

  release(cx) {
    const d = this.drag;
    this.drag = null;
    if (!d?.active) return;
    this.dropped = true;
    if (d.over) this.queueDrop(this.frame.space, d, d.over, cx);
    cx.notify();
  }

  // target: { kind: "tab", tab } | { kind: "empty", group } | { kind: "end" }, under the pointer.
  hover(target, e, cx) {
    const d = this.drag;
    if (!d?.active) return;
    const over = this.dropAt(d, target, e);
    if (over?.key !== d.over?.key) { d.over = over; cx.notify(); }
  }

  leave(key, cx) {
    const d = this.drag;
    if (d?.active && d.over?.target === key) { d.over = null; cx.notify(); }
  }

  // Where a drop over target lands, as the line or stub that shows it; null where it would do
  // nothing or the rules refuse it. A tab lands before or after the tab under the pointer by the
  // half the pointer is in, and joins that tab's group; a tab without an agent stays out of groups.
  // A group lands before or after another by the pointer's half of that group's tabs together.
  dropAt(d, target, e) {
    const { view, items, info } = this.frame;
    const half = (x, width) => x < width / 2 ? "before" : "after";
    const key = target.kind === "tab" ? `tab:${target.tab}` : target.kind === "empty" ? `empty:${target.group}` : "end";
    const at = over => over && { ...over, target: key };
    if (target.kind === "end") return at({ key: "end", end: true });
    if (d.kind === "tab") {
      const plain = info(d.tab).kind !== "agent";
      if (target.kind === "empty") return plain ? null : at({ key: `into:${target.group}`, into: target.group });
      if (target.tab === d.tab) return null;
      const group = info(target.tab).group;
      if (plain && group >= 0) return null;
      const side = half(e.local_position.x, e.bounds.width);
      return at({ key: `${side}:${target.tab}`, tab: target.tab, side, group });
    }
    if (target.kind === "empty") {
      if (target.group === d.group) return null;
      const side = half(e.local_position.x, e.bounds.width);
      return at({ key: `${side}:g${target.group}`, group: target.group, side });
    }
    const group = info(target.tab).group;
    if (group === d.group) return null;
    if (group < 0) return at({ key: "end", end: true });
    // The pointer's place along all of that group's tabs, which sit together; the pointer's share of
    // its own tab keeps the event's units apart from the measured widths'.
    let x = 0, width = 0, passed = false;
    for (const item of items) {
      if (!item.tab || info(item.id).group !== group) continue;
      const w = this.widths.get(item.id) ?? 0;
      if (item.id === target.tab) { x = width + w * e.local_position.x / e.bounds.width; passed = true; }
      width += w;
    }
    if (!passed || !view) return null;
    return at({ key: `${half(x, width)}:g${group}`, group, side: half(x, width) });
  }

  // A drop that changes no group moves the tab here, as Herdr's bar does, so it works without the
  // sidebar; the others are queued for the sidebar, and the person is told when one is not taken.
  queueDrop(spaceId, d, o, cx) {
    const { view, items, info } = this.frame;
    if (d.kind === "tab" && info(d.tab).group < 0 && (o.end || (o.tab !== undefined && o.group < 0))) {
      const tabs = items.filter(item => item.tab).map(item => item.id);
      const from = tabs.indexOf(d.tab), to = tabs.indexOf(o.tab);
      const index = o.end ? tabs.length - 1 : o.side === "before" ? (from > to ? to : to - 1) : (from > to ? to + 1 : to);
      if (from >= 0 && index !== from) run("tab.move", { id: d.tab, index: index + 1 });
      return;
    }
    const drop = d.kind === "tab"
      ? o.end ? { kind: "tab", tab: d.tab, end: true }
        : o.into !== undefined ? { kind: "tab", tab: d.tab, into: view.groups[o.into].name }
          : { kind: "tab", tab: d.tab, [o.side]: o.tab }
      : o.end ? { kind: "group", name: d.name, end: true } : { kind: "group", name: d.name, [o.side]: view.groups[o.group].name };
    const queue = shared(DROP_KEY);
    if (queue !== undefined && queue !== null && !Array.isArray(queue)) {
      notify({ title: "Tab not moved", body: `The shared value ${DROP_KEY} is not a list.`, level: "error" });
      return;
    }
    const request = { id: `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`, at: Date.now(), space: spaceId, ...drop };
    setShared(DROP_KEY, [...(queue ?? []), request]);
    cx.timer.after(DROP_WAIT_MS, () => {
      const left = shared(DROP_KEY);
      if (!Array.isArray(left) || !left.some(r => r.id === request.id)) return;
      setShared(DROP_KEY, left.filter(r => r.id !== request.id));
      notify({ title: "Tab not moved", level: "error",
        body: `The sidebar did not take the drop within ${DROP_WAIT_MS / 1000} s. It carries out drops while Herdr shows the Herdr-Custom layout.` });
    });
  }

  savePanel(space, value) {
    const panels = savedPanels();
    if (checking() || panels[space] === value) return;
    localStorage.setItem("panels", JSON.stringify({ ...panels, [space]: value }));
  }

  showPanel(value, cx) {
    const pending = { want: value };
    this.pending = pending;
    // The commands and a reset can both land before the next paint.
    cx.timer.after(1000, cx => {
      if (this.pending !== pending) return;
      this.pending = null;
      cx.notify();
    });
    if (value) {
      run("layout.select", { stack: "panel-body", child: value });
      run("layout.show", { id: "panel" });
    } else {
      run("layout.hide", { id: "panel" });
    }
  }

  choosePanel(space, value, cx) {
    if (space) this.savePanel(space.id, value);
    this.showPanel(value, cx);
  }

  syncSidebar(sidebar) {
    const previous = this.sidebarMode;
    const mode = this.sidebarMode = sidebarMode();
    if (!sidebar) return;

    const width = sidebar.size?.px ?? DEFAULT_SIDEBAR_WIDTH;
    // Only on a switch from rail, or while hidden: a visible sidebar being dragged narrow is the user's.
    if (mode === "hide" && !expanded(width) && (previous === "rail" || sidebar.hidden)) {
      if (previous === "rail" && !sidebar.hidden) hideSidebar();
      const remembered = shared(sidebarWidthKey());
      resizeSidebar(expanded(remembered) ? remembered : DEFAULT_SIDEBAR_WIDTH);
    } else if (mode === "rail" && previous === "hide" && sidebar.hidden) {
      if (expanded(width)) setShared(sidebarWidthKey(), width);
      resizeSidebar(railWidth());
      showSidebar();
    }
  }

  // The first space follows the saved layout clicks. Only a space switch
  // restores a panel from the tab row's own store.
  syncPanel(space, panel, body, enabled, cx) {
    if (!space || !panel) return;
    const now = shownPanel(panel, body);
    const stored = savedPanels()[space.id];
    if (space.id !== this.space) {
      const switching = this.space !== undefined;
      this.space = space.id;
      this.pending = null;
      const want = enabled.includes(stored) ? stored : null;
      if (switching && want !== now) {
        this.showPanel(want, cx);
        return;
      }
    }
    if (this.pending && this.pending.want !== now) return;
    this.pending = null;
    // Keep choices for panels available in a different composition.
    if (now !== null || typeof stored !== "string" || enabled.includes(stored)) {
      this.savePanel(space.id, now);
    }
  }

  renderMenu(t) {
    const close = () => closeOverlay(props().overlay);
    const allPanes = panes();
    const space = spaces().find(s => s.active);
    const tabs = (space?.tabs ?? []).filter(tab => this.menu.ids.includes(tab.id));
    const view = this.groupView(space?.id);
    const dot = tab => {
      const g = view?.tabs[tab.id]?.group ?? -1;
      return g >= 0 && view.groups[g] ? fill(t, view.groups[g].color) : null;
    };
    const pick = tab => { close(); run("tab.select", { id: tab.id }); };
    return v_flex().id("hidden-tabs").track_focus(this.menu.focus).w_full().min_h(0).p(5).bg(t.popover).text_size(12.8)
      .when(tabs.length > 9, el => el.h(300).overflow_y_scrollbar().mode("hover").track_scroll(this.menu.scroll))
      .on_key_down((e, cx) => {
        if (e.key === "escape") close();
        else if ((e.key === "up" || e.key === "down") && tabs.length) {
          this.menu.at = (this.menu.at + (e.key === "down" ? 1 : tabs.length - 1)) % tabs.length;
          if (tabs.length > 9) this.menu.scroll.scroll_to_item(this.menu.at);
        }
        else if (e.key === "enter") { if (tabs[this.menu.at]) pick(tabs[this.menu.at]); }
        else return;
        cx.stop_propagation();
        cx.notify();
      })
      .children(tabs.map((tab, i) => {
        const lead = allPanes.find(p => p.tab === tab.id && p.program?.agent) ?? allPanes.find(p => p.tab === tab.id);
        const program = lead?.program;
        return h_flex().id(`hidden-tab-${tab.id}`).h(31).px(8).gap(9).rounded(7).items_center().flex_none()
          .text_color(t.foreground).when(i === this.menu.at, el => el.bg(t.selected)).hover(s => s.bg(t.hover)).cursor_pointer()
          .on_click(() => pick(tab))
          .child(div().size(14).flex_none().when(Boolean(program?.icon), el => el.child(program.tint ? svg(program.icon).size(14).text_color(t.muted) : image(program.icon).size(14))))
          .child(div().size(7).rounded_full().flex_none().when(Boolean(dot(tab)), el => el.bg(dot(tab))))
          .child(div().flex_1().min_w(0).truncate().child(tab.name))
          .when(tab.status === "working", el => el.child(svg("mods/workspace-chrome/spinner.svg").size(12).flex_none().text_color(t.working).spin(900)))
          .when(tab.status === "blocked" || tab.status === "done", el => el.child(div().size(6).rounded(3).flex_none().bg(t[tab.status])));
      }));
  }

  render(cx) {
    const t = theme();
    if (this.menu) return this.renderMenu(t);
    const space = spaces().find(p => p.active);
    const shown = space?.tabs ?? [];
    const active = shown.findIndex(tab => tab.active);
    const selected = shown[active]?.id;
    const view = this.groupView(space?.id);
    // A tab the sidebar has not described yet is left for it to judge when dropped.
    const info = id => view?.tabs[id] ?? { group: -1, kind: "agent" };
    // The strip: the tabs in order, and a stub for each group without tabs where its tabs would sit.
    const items = [];
    if (view) {
      const used = new Set(shown.map(tab => info(tab.id).group));
      let next = 0;
      const stubs = upTo => { for (; next < upTo; next++) if (!used.has(next)) items.push({ id: `empty:${view.groups[next].name}`, group: next }); };
      for (const tab of shown) {
        const g = info(tab.id).group;
        stubs(g >= 0 ? g : view.groups.length);
        next = Math.max(next, g + 1);
        items.push({ id: tab.id, tab });
      }
      stubs(view.groups.length);
    } else items.push(...shown.map(tab => ({ id: tab.id, tab })));
    const activeItem = items.findIndex(item => item.tab?.active);
    this.frame = { space: space?.id, view, items, info };
    const allPanes = panes();
    const root = layout(), sidebar = findNode(root, SIDEBAR.id), w = window();
    rememberWidth(root, sidebar);
    this.syncSidebar(sidebar);
    // With the sidebar gone the sheet would touch the window's edge: give it the same margin as on the right.
    const leftMargin = findNode(root, "sheet-left-margin");
    if (leftMargin && Boolean(leftMargin.hidden) === Boolean(sidebar?.hidden))
      run(sidebar?.hidden ? "layout.show" : "layout.hide", { id: "sheet-left-margin" });
    // Old saved rails and a dragged-narrow sidebar can be smaller than the window buttons.
    const lightsPadding = w?.platform === "macos" && w.titlebar === "none" && !w.fullscreen && root?.traffic_lights
      ? Math.max(0, (root.traffic_lights[0] + 64) / settings().zoom - (sidebar?.hidden ? 0 : sidebar?.size?.px ?? 0))
      : 0;
    if (selected !== this.selected || activeItem !== this.selectedIndex) {
      this.selected = selected;
      this.selectedIndex = activeItem;
      if (activeItem >= 0) this.scroll.scroll_to_item(activeItem);
    }
    const enabled = shared("workspace.panels") ?? ["files", "changes"];
    const windows = w?.platform === "windows";
    const rowWidth = (this.rowWidth ?? Infinity) / settings().zoom;
    const captions = w?.buttons ? 3 * (windows ? 28 : 22) + 2 * 8 + 16 : 0;
    const restore = sidebar?.hidden ? 28 : 0;
    const compact = rowWidth - Math.max(11, lightsPadding) - 12 - captions - restore - 28 < 90;
    const left = Math.max(compact ? 4 : 11, lightsPadding);
    const right = compact ? 4 : 12;
    const captionWidth = w?.buttons && compact ? 3 * 20 + 2 * 4 : captions;
    const tabRoom = rowWidth - left - right - restore - captionWidth - 28;
    // Keep room for the active tab before giving any of it to the panels.
    const panelWidths = (enabled.includes("files") ? 64 : 0) + (enabled.includes("changes") ? 86 : 0);
    const iconWidths = enabled.filter(panel => panel === "files" || panel === "changes").length * 32;
    const panelLabels = tabRoom >= 110 + panelWidths;
    const panelIcons = panelLabels || tabRoom >= 110 + iconWidths;
    const tabWidth = tabRoom - (panelLabels ? panelWidths : panelIcons ? iconWidths : 0);
    const narrowTab = tabWidth < 145;

    const stop = (_e, cx) => cx.stop_propagation();
    const button = (id, icon, label, action, round = false, size = round ? 22 : 28) => div().id(id).size(size).flex_none().flex().items_center().justify_center()
      .rounded(round ? size / 2 : 6).when(round, el => el.bg(t.raised)).text_color(t.muted).hover(s => s.bg(t.hover).text_color(t.foreground))
      .accessibility_label(label).tooltip(label).on_mouse_down("left", stop).on_click(action).child(icon);
    // A full-screen program that paints its own background (black, say) fills the sheet under the
    // active tab: the tab takes that color too, so it still reads as part of the sheet.
    const onSheet = allPanes.filter(p => p.tab === selected);
    const sheetColor = (onSheet.find(p => p.zoomed) ?? (onSheet.length === 1 ? onSheet[0] : null))?.program_background ?? null;
    const sheetInk = sheetColor && inkOn(sheetColor);
    const closeInk = sheetColor && mix(sheetColor, sheetInk, 0.78);
    const foot = side => svg(`mods/sheet-tabs-custom/foot-${side}.svg`).size(9).absolute().bottom(0).text_color(sheetColor ?? t.background);
    // Where a drag would land: a line at one side of a tab or stub, in the color of the group the tab
    // lands in (the foreground for none), or of the group being dragged.
    const drag = this.drag?.active ? this.drag : null;
    const over = drag?.over;
    const groupOfItem = item => item.tab ? info(item.id).group : item.group;
    let lineAt = null;
    if (over && over.into === undefined) {
      const color = drag.kind === "group" ? fill(t, view?.groups[drag.group]?.color)
        : !over.end && over.group >= 0 ? fill(t, view.groups[over.group].color) : t.foreground;
      const place = over.end
        ? (drag.kind === "group" ? items.find(item => item.tab && info(item.id).group < 0) : null) ?? items.at(-1)
        : drag.kind === "tab" ? items.find(item => item.id === over.tab)
          : over.side === "before" ? items.find(item => groupOfItem(item) === over.group) : items.findLast(item => groupOfItem(item) === over.group);
      const side = over.end ? (place && groupOfItem(place) < 0 && drag.kind === "group" ? "before" : "after") : over.side;
      if (place) lineAt = { id: place.id, side, color };
    }
    const dropLine = line => div().absolute().top(4).bottom(0).w(2).rounded(1).bg(line.color)
      .when(line.side === "before", el => el.left(0)).when(line.side === "after", el => el.right(0));
    const item = (c, i) => {
      const lead = allPanes.find(p => p.tab === c.id && p.program?.agent) ?? allPanes.find(p => p.tab === c.id);
      const program = lead?.program;
      const name = c.name;
      const programSheet = c.active && sheetColor;
      const ink = c.active ? sheetInk ?? t.foreground : t.muted;
      const squeeze = c.active && narrowTab;
      const tab = h_flex().id(`tab-${c.id}`).h(TAB_HEIGHT).px(squeeze ? 4 : 13).gap(squeeze ? 4 : 7).rounded_t(9).items_center().flex_none().text_size(12.5)
        .when(c.active, el => el.bg(sheetColor ?? t.background).font_medium()
          .when(Number.isFinite(tabWidth), tab => tab.max_w(Math.max(0, tabWidth - (compact ? 0 : 18)))))
        .when(!programSheet, el => el.hover(s => s.bg(t.hover)))
        .text_color(ink)
        .on_mouse_down("left", (e, cx) => {
          cx.stop_propagation();
          this.press({ kind: "tab", tab: c.id }, e);
          // A tab under a running parent's goes where that one goes: it does not drag.
          if (e.click_count === 2 || info(c.id).kind === "child") this.drag = null;
          if (e.click_count === 2) run("tab.rename", { id: c.id });
        })
        .on_mouse_up("left", () => {
          if (this.consumeDrop() || this.drag?.active) return;
          this.drag = null;
          run("tab.select", { id: c.id });
        })
        .on_mouse_down("right", (_e, cx) => { cx.stop_propagation(); openOverlay({ mod: "menu", kind: "popup", width: 200, props: { tab: "tab", target: { id: c.id, space: space.id } } }); })
        .when(Boolean(program?.icon), el => el.child(div().flex_none().opacity(c.active ? 1 : 0.6)
          .child(program.tint ? svg(program.icon).size(14).text_color(ink) : image(program.icon).size(14))))
        .child(div().min_w(0).max_w(170).truncate().child(name))
        .when(!squeeze && Boolean(c.zoomed), el => el.child(svg("mods/pane/unzoom.svg").size(12).flex_none().text_color(t.accent)))
        .when(!squeeze && c.status === "working", el => el.child(svg("mods/workspace-chrome/spinner.svg").size(12).flex_none().text_color(t.working).spin(900)))
        .when(!squeeze && (c.status === "blocked" || c.status === "done"), el => el.child(div().size(6).rounded(3).bg(t[c.status])))
        .when(c.active && !squeeze, el => el.child(div().id(`close-${c.id}`).flex_none().text_color(closeInk ?? t.dim).hover(s => s.text_color(ink))
          .accessibility_label("Close tab").tooltip("Close tab")
          .on_mouse_down("left", stop).on_click((_e, cx) => { cx.stop_propagation(); run("tab.close", { id: c.id }); }).child(svg("mods/pane/close.svg").size(12))));
      // The group's line runs along the top of its tabs, and pressing it drags the whole group; a
      // press that does not move shows the tab under it.
      const g = info(c.id).group;
      const group = g >= 0 ? view?.groups[g] : null;
      const joined = item => item?.tab && info(item.id).group === g;
      const stripe = group && div().id(`stripe-${c.id}`).absolute().top(0).left(0).right(0).h(7).cursor_grab()
        .on_mouse_down("left", (e, cx) => { cx.stop_propagation(); this.press({ kind: "group", group: g, name: group.name }, e); })
        .on_mouse_up("left", () => {
          if (this.consumeDrop() || this.drag?.active) return;
          this.drag = null;
          run("tab.select", { id: c.id });
        })
        .child(div().absolute().top(0).h(2).bg(fill(t, group.color))
          .left(joined(items[i - 1]) ? 0 : 5).right(joined(items[i + 1]) ? 0 : 5)
          .when(!joined(items[i - 1]), el => el.rounded_l(1)).when(!joined(items[i + 1]), el => el.rounded_r(1)));
      const dim = drag && (drag.kind === "tab" ? drag.tab === c.id : g >= 0 && g === drag.group);
      return h_flex().id(`tab-slot-${c.id}`).relative().h(TAB_HEIGHT).items_start().flex_none()
        .when(c.active && !compact, el => el.px(9))
        // A rename or status dot on this or an earlier tab can push the active one out.
        .on_size_change((size, cx) => {
          this.widths.set(c.id, size.width / settings().zoom);
          if (i <= activeItem) { this.scroll.scroll_to_item(activeItem); cx.notify(); }
          this.measure(cx);
        })
        .on_mouse_move((e, cx) => this.hover({ kind: "tab", tab: c.id }, e, cx))
        .on_hover((hovered, cx) => { if (!hovered) this.leave(`tab:${c.id}`, cx); })
        .when(Boolean(dim), el => el.opacity(0.5))
        .child(tab)
        .when(c.active && !compact, el => el.child(foot("left").left(0)))
        .when(c.active && !compact, el => el.child(foot("right").right(0)))
        .when(Boolean(stripe), el => el.child(stripe))
        .when(lineAt?.id === c.id, el => el.child(dropLine(lineAt)));
    };
    // A group without tabs: a short stub of its line where its tabs would sit, with no name. A tab
    // dropped on it joins that group; pressing it drags the group, there being nothing to select.
    const stub = (g, i) => {
      const { name, color } = view.groups[g];
      const id = `empty:${name}`;
      const ink = fill(t, color);
      const into = drag?.kind === "tab" && over?.into === g;
      return div().id(`empty-slot-${g}`).relative().h(TAB_HEIGHT).w(14).flex_none().cursor_grab()
        .on_size_change((size, cx) => {
          this.widths.set(id, size.width / settings().zoom);
          if (i <= activeItem) { this.scroll.scroll_to_item(activeItem); cx.notify(); }
          this.measure(cx);
        })
        .on_mouse_down("left", (e, cx) => { cx.stop_propagation(); this.press({ kind: "group", group: g, name }, e); })
        .on_mouse_move((e, cx) => this.hover({ kind: "empty", group: g }, e, cx))
        .on_hover((hovered, cx) => { if (!hovered) this.leave(`empty:${g}`, cx); })
        .when(drag?.kind === "group" && drag.group === g, el => el.opacity(0.5))
        .when(into, el => el.child(div().absolute().top(0).bottom(0).left(1).right(1).rounded_b(4).bg(`${ink}33`)))
        .child(div().absolute().top(0).left(3).right(3).h(2).rounded(1).bg(ink))
        .when(lineAt?.id === id, el => el.child(dropLine(lineAt)));
    };
    this.shown = items;
    const ids = new Set(items.map(item => item.id));
    for (const id of this.widths.keys()) if (!ids.has(id)) this.widths.delete(id);
    if (!items.length) {
      this.measuring?.cancel();
      this.measuring = null;
      this.edges = { left: [], right: [] };
    }
    const shape = `${[...ids]}|${selected}|${this.rowWidth}`;
    if (shape !== this.shape) { this.shape = shape; this.measure(cx); }
    const hiddenLeft = this.edges.left.filter(id => ids.has(id)), hiddenRight = this.edges.right.filter(id => ids.has(id));
    // How many tabs are off that side; a click lists them.
    const more = (side, hidden) => div().h(TAB_HEIGHT).self_end().flex_none().flex().items_center().when(side === "left", el => el.mr(4)).when(side === "right", el => el.ml(4).mr(6))
      .child(h_flex().id(`more-${side}`).h(22).px(7).items_center().rounded(11).text_size(11.5).font_medium()
        .bg(t.raised).text_color(t.muted).hover(s => s.bg(t.hover).text_color(t.foreground))
        .accessibility_label(`${hidden.length} more tabs`).tooltip(`${hidden.length} more`)
        .on_mouse_down("left", stop).on_click(() => openOverlay({ mod: "sheet-tabs-custom", kind: "popup", width: 220,
          height: Math.min(310, hidden.length * 31 + 10), props: { hidden } }))
        .child(side === "left" ? `‹ ${hidden.length}` : `${hidden.length} ›`));
    const rect = PathBuilder.fill().move_to("0%", "0%").line_to("100%", "0%").line_to("100%", "100%").line_to("0%", "100%").close().build();
    const fade = side => div().absolute().top(0).h_full().w(36).when(side === "left", el => el.left(0)).when(side === "right", el => el.right(0))
      .child(globalThis.window.paint_path(rect, Background.linear_gradient(side === "left" ? 270 : 90, `${t.chrome}00`, t.chrome)).absolute().top(0).left(0).size_full());
    const panel = findNode(root, "panel"), body = findNode(root, "panel-body");
    this.syncPanel(space, panel, body, enabled, cx);
    const panelButton = (id, label, icon) => {
      const on = panel && !panel.hidden && body?.active === id;
      return h_flex().id(`panel-${id}`).h(28).px(9).gap(6).flex_none().items_center().rounded(7)
        .accessibility_label(label).when(!panelLabels, el => el.tooltip(label))
        .text_size(12.5).when(on, el => el.bg(t.selected)).text_color(on ? t.foreground : t.muted)
        .hover(s => s.bg(t.hover)).on_mouse_down("left", stop)
        .on_click((_e, cx) => this.choosePanel(space, on ? null : id, cx)).child(svg(icon).size(14)).when(panelLabels, el => el.child(label));
    };
    const windowIcon = name => svg(`mods/tabs/win-${name}.svg`).size(windows && !compact ? 16 : 14);
    const captionSize = compact ? 20 : windows ? 28 : 22;
    return h_flex().id("sheet-tab-row").relative().size_full().min_w(0).pl(left).pr(right)
      .on_size_change(({ width }, cx) => {
        if (width === this.rowWidth) return;
        this.rowWidth = width;
        cx.notify();
      })
      .on_window_mouse_move((e, cx) => this.dragMove(e, cx))
      .on_window_mouse_up("left", (_e, cx) => this.release(cx))
      .on_scroll_wheel((_e, cx) => this.measure(cx))
      .when(Boolean(sidebar?.hidden), el => el.child(h_flex().h(TAB_HEIGHT).self_end().flex_none().items_center()
        .child(Button.new("restore-sidebar").size(28).flex_none().flex().items_center().justify_center().rounded(6)
          .text_color(t.muted).hover(s => s.bg(t.hover).text_color(t.foreground)).focus(s => s.bg(t.selected))
          .accessibility_label("Show sidebar").tooltip("Show sidebar").on_mouse_down("left", stop)
          .on_click(toggleSidebar).child(svg("mods/workspace-chrome/sidebar.svg").size(15)))))
      .when(hiddenLeft.length > 0, el => el.child(more("left", hiddenLeft)))
      .child(div().relative().flex_initial().min_w(0).h_full()
        .child(h_flex().id("tab-scroll").h_full().items_end().overflow_x_scroll().track_scroll(this.scroll)
          .on_size_change((_size, cx) => {
            // A hidden-tab count appearing, going or changing its number resizes the strip while the
            // person scrolls it: jumping back to the active tab there changes the count again, and the
            // two flicker.
            const counts = `${hiddenLeft.length}|${hiddenRight.length}`;
            if (counts === this.counts && activeItem >= 0) { this.scroll.scroll_to_item(activeItem); cx.notify(); }
            this.counts = counts;
            this.measure(cx);
          })
          .children(items.map((it, i) => it.tab ? item(it.tab, i) : stub(it.group, i))))
        .when(hiddenLeft.length > 0, el => el.child(fade("left")))
        .when(hiddenRight.length > 0, el => el.child(fade("right"))))
      .when(hiddenRight.length > 0, el => el.child(more("right", hiddenRight)))
      // Past the last tab: a tab dropped here leaves its group and goes last, a group after all others.
      .child(div().id("tab-new-slot").h(TAB_HEIGHT).self_end().flex_none().flex().items_center()
        .on_mouse_move((e, cx) => this.hover({ kind: "end" }, e, cx))
        .on_hover((hovered, cx) => { if (!hovered) this.leave("end", cx); })
        .child(button("tab-new", svg("mods/workspace-chrome/plus.svg").size(15), "New tab", () => openOverlay({ mod: "new-menu", kind: "popup", width: 250, height: 512 }))))
      .child(div().id("tab-end").flex_1().h_full()
        .on_mouse_move((e, cx) => this.hover({ kind: "end" }, e, cx))
        .on_hover((hovered, cx) => { if (!hovered) this.leave("end", cx); }))
      .child(h_flex().h(TAB_HEIGHT).self_end().flex_none().items_center()
        .when(panelIcons && enabled.includes("files"), el => el.child(panelButton("files", "Files", "mods/files/file.svg")))
        .when(panelIcons && enabled.includes("changes"), el => el.child(panelButton("changes", "Changes", "mods/changes/changes.svg")))
        .when(w?.buttons, el => el.child(h_flex().ml(compact ? 0 : 16).gap(compact ? 4 : 8).flex_none()
          .child(button("minimize", windowIcon("min"), "Minimize", () => run("window.minimize"), !windows, captionSize))
          .child(button("maximize", windowIcon(w.maximized ? "restore" : "max"), w.maximized ? "Restore" : "Maximize", () => run("window.maximize"), !windows, captionSize))
          .child(button("close-window", windowIcon("close"), "Close window", () => run("window.close"), !windows, captionSize)))));
  }
}
