// The group menus (a session row's, a group header's) and their dialogs (a name, a hex color),
// drawn like the space menu in menus.js.
import { div } from "gpui-kit";
import { h_flex, v_flex, InputState, Input } from "gpui-base";
import { closeOverlay, notify, openOverlay, props, shared } from "herdr";
import { icon } from "./menus.js";
import { PRESETS, SELF, STORE_KEY, groupOf, moveTargets, parseColor, readStore } from "./groups.js";
import { change } from "./live.js";
import { PALETTE } from "./spaces.js";

// A popup's height for render() below: 31 per row, 9 per divider, 33 per swatch row, 5 padding above and below.
export const menuHeight = (rows, dividers, swatchRows = 0) => 10 + rows * 31 + dividers * 9 + swatchRows * 33;
export const fill = (t, color) => (color?.startsWith("#") ? color : t[color]) ?? t.dim;
const TOKENS = PALETTE.map(([token]) => token);
if (TOKENS.join() !== PRESETS.join()) throw new Error("groups.js PRESETS must list spaces.js PALETTE's tokens in order");

export class GroupMenu {
  constructor(options, cx) {
    this.options = options;
    this.at = 0;
    this.open = false;
    this.swatchAt = -1;
    this.focus = cx.focus_handle();
    if (options.menu === "group-name" || options.menu === "group-color") {
      const value = options.value ?? "";
      this.input = InputState.new({ value });
      if (value) this.input.set_selected_range({ start: 0, end: value.length });
      this.input.on("submit", (_e, cx) => this.save(cx));
      this.input.on("change", (_e, cx) => cx.notify());
      this.input.focus();
      cx.timer.after(600, () => this.input.focus());
      return;
    }
    this.focus.focus();
  }

  groups() {
    return readStore(shared(STORE_KEY))[this.options.space] ?? [];
  }

  // A refused change is told in a notification; the popup closes either way.
  run(op) {
    try { change(op); }
    catch (err) { notify({ title: "Group not changed", body: err.message, level: "error" }); }
    closeOverlay(props().overlay);
  }

  dialog(menu, values) {
    closeOverlay(props().overlay);
    openOverlay({ mod: SELF, kind: "dialog", width: 360, height: 226, props: { menu, space: this.options.space, ...values } });
  }

  rowItems(t) {
    const { address, space } = this.options;
    const groups = this.groups();
    const current = groupOf(groups, address);
    const targets = moveTargets(groups, current);
    const items = [];
    if (targets.length) {
      items.push({ label: "Move to", icon: "folder", expand: this.open, action: () => { this.open = !this.open; } });
      if (this.open) for (const name of targets) {
        items.push({ label: name, fill: fill(t, groups.find(g => g.name === name).color), indent: true,
          action: () => this.run({ op: "move", group: name, terminals: [address] }) });
      }
    }
    items.push({ label: "New group…", icon: "folder-plus", action: () => this.dialog("group-name", { mode: "new", terminals: [address] }) });
    if (current !== null) items.push({ label: "Remove from group", icon: "x", divided: true, action: () => this.run({ op: "remove", terminals: [address] }) });
    return items;
  }

  headerItems() {
    const { space, name } = this.options;
    const group = this.groups().find(g => g.name === name);
    if (!group) throw new Error(`no group "${name}" in this space any more`);
    return [
      { label: "Rename…", icon: "square-pen", action: () => this.dialog("group-name", { mode: "rename", name, value: name }) },
      { label: "Color", icon: "circle-check", expand: this.open, color: group.color,
        action: () => { this.open = !this.open; this.swatchAt = -1; } },
      { label: "Ungroup", icon: "x", divided: true, action: () => this.run({ op: "ungroup", space, name }) },
    ];
  }

  pickColor(color) {
    this.run({ op: "color", space: this.options.space, name: this.options.name, color });
  }

  customColor(current) {
    this.dialog("group-color", { name: this.options.name, value: current?.startsWith("#") ? current : "" });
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
    return h_flex().h(33).px(6).gap(3).items_center().children(cells.map((cell, j) =>
      h_flex().id(`group-swatch-${cell.token}`).size(28).items_center().justify_center().rounded(5)
        .tooltip(cell.token === "custom" ? "Custom…" : PALETTE[j][1]).cursor_pointer().hover(s => s.bg(t.hover))
        .when(j === this.swatchAt, el => el.bg(t.selected))
        .on_click(cell.action)
        .child(cell.fill
          ? h_flex().size(16).items_center().justify_center().rounded(4).bg(cell.fill)
            .when(cell.checked, el => el.child(icon("check", 11).text_color(t.chrome)))
          : icon("plus", 14).text_color(t.muted))));
  }

  render(t) {
    if (this.input) return this.renderDialog(t);
    let items;
    try { items = this.options.menu === "group" ? this.headerItems() : this.rowItems(t); }
    catch (err) { items = [{ label: err.message, icon: "x", action: () => closeOverlay(props().overlay) }]; }
    this.at = Math.min(this.at, items.length - 1);
    const colorItem = items.find(item => item.color !== undefined);
    return v_flex().id("group-menu").track_focus(this.focus).w_full().min_h(0).p(5).bg(t.popover).text_size(12.8)
      .on_key_down((e, cx) => {
        if (e.key === "escape") {
          if (this.open) { this.open = false; this.swatchAt = -1; }
          else closeOverlay(props().overlay);
        } else if (e.key === "up" || e.key === "down") {
          this.swatchAt = -1;
          this.at = (this.at + (e.key === "down" ? 1 : items.length - 1)) % items.length;
        } else if (colorItem && this.open && (e.key === "left" || e.key === "right")) {
          const count = TOKENS.length + 1;
          this.swatchAt = this.swatchAt < 0 ? (e.key === "right" ? 0 : count - 1)
            : (this.swatchAt + (e.key === "right" ? 1 : count - 1)) % count;
        } else if (e.key === "enter") {
          if (colorItem && this.open && this.swatchAt >= 0) {
            if (this.swatchAt < TOKENS.length) this.pickColor(TOKENS[this.swatchAt]);
            else this.customColor(colorItem.color);
          } else items[this.at]?.action();
        } else return;
        cx.stop_propagation();
        cx.notify();
      })
      .children(items.flatMap((item, i) => {
        const row = h_flex().id(`group-menu-item-${i}`).h(31).px(8).gap(9).rounded(7).items_center().flex_none()
          .text_color(t.foreground).when(i === this.at, el => el.bg(t.selected)).hover(s => s.bg(t.hover)).cursor_pointer()
          .when(Boolean(item.indent), el => el.pl(26))
          .on_click((_e, cx) => {
            this.at = i;
            item.action();
            cx.notify();
          })
          .child(item.fill ? div().size(10).rounded(3).flex_none().bg(item.fill) : icon(item.icon, 14).text_color(t.muted))
          .child(div().flex_1().truncate().child(item.label))
          .when(item.expand !== undefined, el => el.child(icon(`chevron-${item.expand ? "down" : "right"}`, 11).text_color(t.dim)));
        const shown = item.divided ? v_flex().flex_none().child(div().mx(7).my(4).h(1).bg(t.border)).child(row) : row;
        return item.color !== undefined && this.open ? [shown, this.swatches(t, item.color)] : [shown];
      }));
  }
}
