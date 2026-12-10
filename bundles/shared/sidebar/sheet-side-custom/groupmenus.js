// The group menus (a session row's, a group header's), the panels they open at their right on
// hover (Move to group, Color), and their dialogs (a name; a color by picker or hex value), drawn
// like the space menu in menus.js. A panel is a popup of its own, opened over the menu the way
// Herdr's win98 mod opens its submenus.
import { div, Background, PathBuilder } from "gpui-kit";
import { h_flex, v_flex, InputState, Input } from "gpui-base";
import { closeOverlay, notify, openOverlay, props, shared, theme } from "herdr";
import { icon } from "./menus.js";
import { PRESETS, SELF, STORE_KEY, groupOf, hexToHsv, hsvToHex, moveTargets, parseColor, readStore } from "./groups.js";
import { change } from "./live.js";
import { PALETTE } from "./spaces.js";

// A popup's height for render() below: 31 per row, 9 per divider, 33 per swatch row, 5 padding above and below.
export const menuHeight = (rows, dividers, swatchRows = 0) => 10 + rows * 31 + dividers * 9 + swatchRows * 33;
export const fill = (t, color) => (color?.startsWith("#") ? color : t[color]) ?? t.dim;
const TOKENS = PALETTE.map(([token]) => token);
if (TOKENS.join() !== PRESETS.join()) throw new Error("groups.js PRESETS must list spaces.js PALETTE's tokens in order");
const PANEL_WIDTH = { move: 200, color: 12 + 7 * 28 + 6 * 3 };
const HUES = ["#ff0000", "#ffff00", "#00ff00", "#00ffff", "#0000ff", "#ff00ff", "#ff0000"];
const SV_HEIGHT = 140;
const RECT = () => PathBuilder.fill().move_to("0%", "0%").line_to("100%", "0%").line_to("100%", "100%").line_to("0%", "100%").close().build();
const layer = (angle, from, to) => globalThis.window.paint_path(RECT(), Background.linear_gradient(angle, from, to))
  .absolute().top(0).left(0).size_full();
const clamp = x => Math.min(1, Math.max(0, x));

export class GroupMenu {
  constructor(options, cx) {
    this.options = options;
    // A panel opened by hovering marks nothing until the keyboard moves in it.
    this.at = options.menu === "group-sub" && !options.keyboard ? -1 : 0;
    this.swatchAt = -1;
    this.sub = null;
    this.bounds = [];
    this.focus = cx.focus_handle();
    if (options.menu === "group-name" || options.menu === "group-color") {
      const value = options.value ?? "";
      this.input = InputState.new({ value });
      if (value) this.input.set_selected_range({ start: 0, end: value.length });
      this.input.on("submit", (_e, cx) => this.save(cx));
      this.input.on("change", (_e, cx) => {
        // The picker writes the field too; only a color the markers don't show yet moves them.
        const typed = parseColor(this.input.value());
        if (this.hsv && typed && typed !== hsvToHex(this.hsv)) this.hsv = hexToHsv(typed);
        cx.notify();
      });
      if (options.menu === "group-color") this.hsv = hexToHsv(value) ?? hexToHsv("#4f8cff");
      this.input.focus();
      cx.timer.after(600, () => this.input.focus());
      return;
    }
    if (options.menu !== "group-sub" || options.keyboard) this.focus.focus();
  }

  groups() {
    return readStore(shared(STORE_KEY))[this.options.space] ?? [];
  }

  // Closes this popup and, for a panel, the menu it hangs off.
  closeAll() {
    this.closeSub();
    closeOverlay(props().overlay);
    if (this.options.parent) closeOverlay(this.options.parent);
  }

  // A refused change is told in a notification; the popups close either way.
  run(op) {
    try { change(op); }
    catch (err) { notify({ title: "Group not changed", body: err.message, level: "error" }); }
    this.closeAll();
  }

  dialog(menu, values) {
    this.closeAll();
    openOverlay({ mod: SELF, kind: "dialog", width: 360, height: menu === "group-color" ? 400 : 226,
      props: { menu, space: this.options.space, ...values } });
  }

  openSub(i, kind, bounds, keyboard = false) {
    if (this.sub?.index === i) return;
    this.closeSub();
    const { space, address, name } = this.options;
    const height = kind === "move" ? menuHeight(moveTargets(this.groups(), groupOf(this.groups(), address)).length, 0) : menuHeight(0, 0, 1);
    // Level with the item, past the menu's padding: the panel's first row lines up with it.
    const at = bounds ? { x: bounds.x + bounds.width + 8, y: bounds.y - 5 } : undefined;
    const id = openOverlay({ mod: SELF, kind: "popup", width: PANEL_WIDTH[kind], height, ...(at ? { at } : {}),
      props: { menu: "group-sub", sub: kind, space, address, name, parent: props().overlay, keyboard } });
    this.sub = { id, index: i };
  }

  closeSub() {
    if (!this.sub) return;
    closeOverlay(this.sub.id);
    this.sub = null;
  }

  rowItems() {
    const { address } = this.options;
    const groups = this.groups();
    const current = groupOf(groups, address);
    const items = [];
    if (moveTargets(groups, current).length) items.push({ label: "Move to group", icon: "folder", sub: "move" });
    items.push({ label: "New group…", icon: "folder-plus", action: () => this.dialog("group-name", { mode: "new", terminals: [address] }) });
    if (current !== null) items.push({ label: "Remove from group", icon: "x", divided: true, action: () => this.run({ op: "remove", terminals: [address] }) });
    return items;
  }

  headerItems() {
    const { space, name } = this.options;
    if (!this.groups().some(g => g.name === name)) throw new Error(`no group "${name}" in this space any more`);
    return [
      { label: "Rename…", icon: "square-pen", action: () => this.dialog("group-name", { mode: "rename", name, value: name }) },
      { label: "Color", icon: "circle-check", sub: "color" },
      { label: "Delete group", icon: "x", divided: true, action: () => this.run({ op: "delete", space, name }) },
    ];
  }

  pickColor(color) {
    this.run({ op: "color", space: this.options.space, name: this.options.name, color });
  }

  customColor(current) {
    const hex = parseColor(fill(theme(), current));
    this.dialog("group-color", { name: this.options.name, value: hex ?? "" });
  }

  save(cx) {
    const { menu, mode, space, name, terminals } = this.options;
    const text = this.input.value();
    try {
      if (menu === "group-color") {
        const color = parseColor(text);
        if (!color) throw new Error("Give a hex color such as #4f8cff.");
        change({ op: "color", space, name, color });
      } else if (mode === "new") change({ op: "new", space, name: text, terminals });
      else change({ op: "rename", space, name, to: text });
      closeOverlay(props().overlay);
    } catch (err) {
      this.error = err.message;
      cx.notify();
    }
  }

  setHsv(hsv, cx) {
    this.hsv = hsv;
    this.input.set_value(hsvToHex(hsv));
    this.error = null;
    cx.notify();
  }

  // Saturation and brightness across a square, hue along a bar; a press or a drag picks.
  picker(t) {
    const { h, s, v } = this.hsv;
    const width = this.pickerWidth ?? 324;
    const track = (part, pick) => el => el
      .on_mouse_down("left", (e, cx) => { this.dragging = part; if (e.local_position) pick(e.local_position, cx); })
      .on_window_mouse_move((e, cx) => {
        if (this.dragging !== part) return;
        if (e.pressed_button !== "left") this.dragging = null;
        else pick(e.local_position, cx);
      });
    const square = div().id("group-color-square").relative().w_full().h(SV_HEIGHT).rounded(6).overflow_hidden()
      .bg(hsvToHex({ h, s: 1, v: 1 })).cursor_pointer()
      .on_size_change((size, cx) => { if (size.width !== this.pickerWidth) { this.pickerWidth = size.width; cx.notify(); } })
      .child(layer(90, "#ffffff", "#ffffff00"))
      .child(layer(180, "#00000000", "#000000"))
      .child(div().absolute().left(s * width - 6).top((1 - v) * SV_HEIGHT - 6).size(12).rounded_full()
        .border_2().border_color("#ffffff"));
    const bar = h_flex().id("group-color-hue").relative().w_full().h(14).mt(10).rounded(4).cursor_pointer()
      .children(HUES.slice(0, -1).map((from, i) => div().relative().flex_1().h_full().child(layer(90, from, HUES[i + 1]))))
      .child(div().absolute().left(h / 360 * width - 3).top(-2).w(6).h(18).rounded(3).border_2().border_color("#ffffff"));
    return v_flex().pt(14)
      .child(track("square", (p, cx) => this.setHsv({ h, s: clamp(p.x / width), v: 1 - clamp(p.y / SV_HEIGHT) }, cx))(square))
      .child(track("hue", (p, cx) => this.setHsv({ h: clamp(p.x / width) * 359.9, s, v }, cx))(bar));
  }

  // Modeled on Herdr's prompt mod.
  renderDialog(t) {
    const { menu, mode } = this.options;
    const color = menu === "group-color";
    const preview = color ? parseColor(this.input.value()) : null;
    const button = (id, text, primary, action) => h_flex().id(id).h(32).px(14).items_center().rounded(8)
      .border_1().border_color(primary ? t.solid : t.input).bg(primary ? t.solid : t.raised)
      .text_color(primary ? t.solid_foreground : t.foreground).text_size(12.5).font_medium().cursor_pointer()
      .hover(s => s.opacity(0.88)).on_click(action).child(text);
    return v_flex().id("group-dialog").track_focus(this.focus)
      .on_key_down((e, cx) => { if (e.key === "escape") { closeOverlay(props().overlay); cx.stop_propagation(); } })
      .w_full().min_h(0).p(18).bg(t.popover).text_color(t.foreground)
      .child(h_flex().items_center()
        .child(div().flex_1().text_size(15).font_semibold()
          .child(color ? "Group color" : mode === "new" ? "New group" : "Rename group"))
        .child(div().text_size(11).text_color(t.dim).child("Esc")))
      .when(color, el => el.child(this.picker(t)))
      .child(div().pt(16).pb(7).text_size(11.5).text_color(t.dim).child(color ? "Hex color" : "Name"))
      .child(h_flex().gap(8).items_center()
        .when(color, el => el.child(div().size(24).rounded(6).flex_none().border_1().border_color(t.input).bg(preview ?? t.background)))
        .child(Input.new(this.input).flex_1().h(36).px(10).rounded(9).border_1().border_color(t.accent).bg(t.background)
          .text_size(12.8).text_color(t.foreground)))
      .when(Boolean(this.error), el => el.child(div().pt(6).text_size(11.5).text_color(t.blocked).child(this.error)))
      .child(h_flex().pt(20).gap(8).justify_end()
        .child(button("group-dialog-cancel", "Cancel", false, () => closeOverlay(props().overlay)))
        .child(button("group-dialog-save", "Save", true, (_e, cx) => this.save(cx))));
  }

  swatches(t, current) {
    const cells = [...TOKENS.map(token => ({ token, fill: t[token], checked: token === current, action: () => this.pickColor(token) })),
      { token: "custom", fill: current?.startsWith("#") ? current : null, checked: Boolean(current?.startsWith("#")), action: () => this.customColor(current) }];
    return { cells, row: h_flex().h(33).px(1).gap(3).items_center().children(cells.map((cell, j) =>
      h_flex().id(`group-swatch-${cell.token}`).size(28).items_center().justify_center().rounded(5)
        .tooltip(cell.token === "custom" ? "Custom…" : PALETTE[j][1]).cursor_pointer().hover(s => s.bg(t.hover))
        .when(j === this.swatchAt, el => el.bg(t.selected))
        .on_click(cell.action)
        .child(cell.fill
          ? h_flex().size(16).items_center().justify_center().rounded(4).bg(cell.fill)
            .when(cell.checked, el => el.child(icon("check", 11).text_color(t.chrome)))
          : icon("plus", 14).text_color(t.muted)))) };
  }

  // A panel: the groups to move a session to, or the colors for a group.
  renderSub(t) {
    const { sub, space, address, name } = this.options;
    const box = v_flex().id("group-panel").track_focus(this.focus).w_full().min_h(0).p(5).bg(t.popover).text_size(12.8);
    const keys = (count, horizontal, choose) => box.on_key_down((e, cx) => {
      const back = horizontal ? "up" : "left";
      if (e.key === "escape" || e.key === back) closeOverlay(props().overlay);
      else if (e.key === (horizontal ? "left" : "up") || e.key === (horizontal ? "right" : "down")) {
        const step = e.key === "right" || e.key === "down" ? 1 : count - 1;
        this.at = this.at < 0 ? 0 : (this.at + step) % count;
      } else if (e.key === "enter") choose(this.at);
      else return;
      cx.stop_propagation();
      cx.notify();
    });
    if (sub === "color") {
      const current = this.groups().find(g => g.name === name)?.color;
      const { cells, row } = this.swatches(t, current);
      this.swatchAt = this.at;
      return keys(cells.length, true, j => cells[j]?.action()).child(row);
    }
    const groups = this.groups();
    const targets = moveTargets(groups, groupOf(groups, address));
    return keys(targets.length, false, j => targets[j] !== undefined && this.run({ op: "move", group: targets[j], terminals: [address] }))
      .children(targets.map((target, i) => h_flex().id(`group-panel-item-${i}`).h(31).px(8).gap(9).rounded(7).items_center().flex_none()
        .text_color(t.foreground).when(i === this.at, el => el.bg(t.selected)).hover(s => s.bg(t.hover)).cursor_pointer()
        .on_mouse_move((_e, cx) => { if (this.at !== i) { this.at = i; cx.notify(); } })
        .on_click(() => this.run({ op: "move", group: target, terminals: [address] }))
        .child(div().size(10).rounded(3).flex_none().bg(fill(t, groups.find(g => g.name === target).color)))
        .child(div().flex_1().truncate().child(target))));
  }

  render(t) {
    if (this.input) return this.renderDialog(t);
    if (this.options.menu === "group-sub") return this.renderSub(t);
    let items;
    try { items = this.options.menu === "group" ? this.headerItems() : this.rowItems(); }
    catch (err) { items = [{ label: err.message, icon: "x", action: () => closeOverlay(props().overlay) }]; }
    this.at = Math.min(this.at, items.length - 1);
    const choose = (i, cx) => {
      const item = items[i];
      if (item?.sub) this.openSub(i, item.sub, this.bounds[i], true);
      else if (item) { this.closeSub(); item.action(); }
      cx.notify();
    };
    return v_flex().id("group-menu").track_focus(this.focus).w_full().min_h(0).p(5).bg(t.popover).text_size(12.8)
      .on_key_down((e, cx) => {
        if (e.key === "escape") { this.closeSub(); closeOverlay(props().overlay); }
        else if (e.key === "up" || e.key === "down") {
          this.closeSub();
          this.at = (this.at + (e.key === "down" ? 1 : items.length - 1)) % items.length;
        } else if (e.key === "enter" || (e.key === "right" && items[this.at]?.sub)) choose(this.at, cx);
        else return;
        cx.stop_propagation();
        cx.notify();
      })
      .children(items.map((item, i) => {
        const row = h_flex().id(`group-menu-item-${i}`).h(31).px(8).gap(9).rounded(7).items_center().flex_none()
          .text_color(t.foreground).when(i === this.at, el => el.bg(t.selected)).hover(s => s.bg(t.hover)).cursor_pointer()
          // Hovering an item with a panel opens it; any other item closes it.
          .on_mouse_move((e, cx) => {
            this.bounds[i] = e.bounds;
            if (item.sub) this.openSub(i, item.sub, e.bounds);
            else this.closeSub();
            if (this.at !== i) { this.at = i; cx.notify(); }
          })
          .on_click((_e, cx) => { this.at = i; choose(i, cx); })
          .child(icon(item.icon, 14).text_color(t.muted))
          .child(div().flex_1().truncate().child(item.label))
          .when(Boolean(item.sub), el => el.child(icon("chevron-right", 11).text_color(t.dim)));
        return item.divided ? v_flex().flex_none().child(div().mx(7).my(4).h(1).bg(t.border)).child(row) : row;
      }));
  }
}
