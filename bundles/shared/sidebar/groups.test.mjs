// node --test sidebar/groups.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import {
  PRESETS, adoptTabOrder, apply, arrange, autoColor, cleanName, closedSpaces, hexToHsv, hsvToHex, moveTargets, parseColor, readStore,
  tabMoves, tabOrder,
} from "./sheet-side-custom/groups.js";

// Terminals t1..t4 sit in space S, t9 in space T; t5 is a child whose parent runs; t6 is a shell.
const env = {
  spaceOf: t => ({ t1: "S", t2: "S", t3: "S", t4: "S", t5: "S", t6: "S", t9: "T" })[t] ?? null,
  parentRunning: t => t === "t5",
  isAgent: t => t !== "t6",
};
const run = (store, op) => apply(store, op, env);
const names = (store, space) => (store[space] ?? []).map(g => g.name);
const group = (store, space, name) => store[space].find(g => g.name === name);

test("a new group goes below the space's existing groups, with the terminals given", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  s = run(s, { op: "new", space: "S", name: "B", terminals: ["t2", "t3"] });
  assert.deepEqual(names(s, "S"), ["A", "B"]);
  assert.deepEqual(group(s, "S", "B").members, ["t2", "t3"]);
});

test("a group stays, empty, when its last member leaves; only delete removes it", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  s = run(s, { op: "remove", terminals: ["t1"] });
  assert.deepEqual(names(s, "S"), ["A"]);
  assert.deepEqual(group(s, "S", "A").members, []);
  s = run(s, { op: "new", space: "S", name: "B", terminals: ["t2"] });
  s = run(s, { op: "move", group: "B", terminals: ["t2"] });
  s = run(s, { op: "delete", space: "S", name: "A" });
  assert.deepEqual(names(s, "S"), ["B"]);
});

test("new group from a group's only member leaves the old group in place", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  s = run(s, { op: "new", space: "S", name: "B", terminals: ["t1"] });
  assert.deepEqual(names(s, "S"), ["A", "B"]);
  assert.deepEqual(group(s, "S", "A").members, []);
  assert.deepEqual(group(s, "S", "B").members, ["t1"]);
});

test("delete frees every member at once", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1", "t2", "t3"] });
  s = run(s, { op: "delete", space: "S", name: "A" });
  assert.deepEqual(s.S, []);
});

test("move takes a terminal out of its group into another of its own space only", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  s = run(s, { op: "new", space: "S", name: "B" });
  s = run(s, { op: "move", group: "B", terminals: ["t1"] });
  assert.deepEqual(group(s, "S", "A").members, []);
  assert.deepEqual(group(s, "S", "B").members, ["t1"]);
  s = run(s, { op: "new", space: "T", name: "C" });
  assert.throws(() => run(s, { op: "move", group: "C", terminals: ["t1"] }), /no group "C" in this terminal's space/);
});

test("a name the space already has, or a blank one, is refused; another space may reuse it", () => {
  let s = run({}, { op: "new", space: "S", name: "A" });
  assert.throws(() => run(s, { op: "new", space: "S", name: "A" }), /already has a group "A"/);
  assert.throws(() => run(s, { op: "new", space: "S", name: "  " }), /name is blank/);
  s = run(s, { op: "new", space: "S", name: "B" });
  assert.throws(() => run(s, { op: "rename", space: "S", name: "B", to: "A" }), /already has a group "A"/);
  s = run(s, { op: "new", space: "T", name: "A" });
  assert.deepEqual(names(s, "T"), ["A"]);
});

test("rename keeps the group's color, place and members", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  s = run(s, { op: "new", space: "S", name: "B" });
  const before = group(s, "S", "A");
  s = run(s, { op: "rename", space: "S", name: "A", to: "  Z " });
  assert.deepEqual(names(s, "S"), ["Z", "B"]);
  assert.deepEqual(group(s, "S", "Z"), { ...before, name: "Z" });
});

test("a child whose parent runs, a shell, a terminal without a tab and a missing group are refused", () => {
  const s = run({}, { op: "new", space: "S", name: "A" });
  assert.throws(() => run(s, { op: "move", group: "A", terminals: ["t5"] }), /running parent/);
  assert.throws(() => run(s, { op: "move", group: "A", terminals: ["t6"] }), /not an agent session/);
  assert.throws(() => run(s, { op: "move", group: "A", terminals: ["t8"] }), /no tab/);
  assert.throws(() => run(s, { op: "remove", terminals: ["t1"] }), /in no group/);
  assert.throws(() => run(s, { op: "delete", space: "S", name: "X" }), /no group "X"/);
  assert.throws(() => run(s, { op: "fly" }), /unknown operation "fly"/);
});

test("automatic colors avoid the space's other groups; past the presets they are new colors", () => {
  let s = {};
  for (const name of ["a", "b", "c", "d", "e", "f", "g", "h"]) s = run(s, { op: "new", space: "S", name });
  const colors = s.S.map(g => g.color);
  assert.deepEqual(colors.slice(0, 6), PRESETS);
  assert.equal(new Set(colors).size, colors.length);
  for (const c of colors.slice(6)) assert.match(c, /^#[0-9a-f]{6}$/);
  s = run(s, { op: "new", space: "T", name: "x" });
  assert.equal(group(s, "T", "x").color, PRESETS[0]);
});

test("a color set by hand may repeat another group's; it is a preset or a hex value", () => {
  let s = run({}, { op: "new", space: "S", name: "A" });
  s = run(s, { op: "new", space: "S", name: "B" });
  s = run(s, { op: "color", space: "S", name: "B", color: group(s, "S", "A").color });
  assert.equal(group(s, "S", "B").color, group(s, "S", "A").color);
  s = run(s, { op: "color", space: "S", name: "B", color: "#ABC" });
  assert.equal(group(s, "S", "B").color, "#aabbcc");
  assert.throws(() => run(s, { op: "color", space: "S", name: "B", color: "blue-ish" }), /not a color/);
});

test("autoColor skips colors in use and hand-picked ones count as used", () => {
  assert.equal(autoColor([{ color: PRESETS[0] }, { color: "#123456" }]), PRESETS[1]);
});

test("hex values parse with or without #, three or six digits", () => {
  assert.equal(parseColor("#4F8CFF"), "#4f8cff");
  assert.equal(parseColor("4f8cff"), "#4f8cff");
  assert.equal(parseColor(" #abc "), "#aabbcc");
  assert.equal(parseColor("#abcd"), null);
  assert.equal(parseColor("red"), null);
});

test("names are trimmed; blank is none", () => {
  assert.equal(cleanName("  의존성 크기 "), "의존성 크기");
  assert.equal(cleanName(" "), null);
});

test("the stored value is checked: missing is empty, a malformed one is an error", () => {
  assert.deepEqual(readStore(undefined), {});
  assert.deepEqual(readStore(null), {});
  const good = { S: [{ name: "A", color: "ansi6", members: ["t1"] }] };
  assert.deepEqual(readStore(good), good);
  assert.throws(() => readStore([]), /not an object/);
  assert.throws(() => readStore({ S: {} }), /S: not a list/);
  assert.throws(() => readStore({ S: [{ name: "", color: "ansi6", members: [] }] }), /S\[0\]/);
  assert.throws(() => readStore({ S: [{ name: "A", color: "ansi6", members: [1] }] }), /S\[0\]/);
});

test("display: the store's groups in order, empty ones too, members in the group's order, the rest after", () => {
  const groups = [{ name: "B", color: "ansi3", members: ["t3", "t1"] }, { name: "A", color: "ansi6", members: [] }];
  const items = ["t1", "t2", "t3", "t4"].map(address => ({ address }));
  const { groups: shown, loose } = arrange(items, groups, it => it.address);
  assert.deepEqual(shown.map(g => [g.name, g.color, g.members.map(m => m.address)]), [["B", "ansi3", ["t3", "t1"]], ["A", "ansi6", []]]);
  assert.deepEqual(loose.map(m => m.address), ["t2", "t4"]);
});

test("move targets are the space's other groups, empty ones included", () => {
  const groups = [{ name: "A", members: ["t1"] }, { name: "B", members: [] }, { name: "C", members: [] }];
  assert.deepEqual(moveTargets(groups, "A"), ["B", "C"]);
  assert.deepEqual(moveTargets(groups, null), ["A", "B", "C"]);
});

test("a new group takes only terminals of its own space, and a color given to it", () => {
  assert.throws(() => run({}, { op: "new", space: "S", name: "A", terminals: ["t1", "t9"] }), /t9 is in another space/);
  const s = run({}, { op: "new", space: "S", name: "A", color: "#123456" });
  assert.equal(group(s, "S", "A").color, "#123456");
});

test("renaming a group to its own name, spaces around it aside, changes nothing", () => {
  const s = run({}, { op: "new", space: "S", name: "A" });
  assert.deepEqual(run(s, { op: "rename", space: "S", name: "A", to: " A " }), s);
});

test("a refused change leaves the record it was given untouched", () => {
  const s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  const before = JSON.stringify(s);
  assert.throws(() => run(s, { op: "move", group: "A", terminals: ["t2", "t5"] }), /running parent/);
  assert.throws(() => run(s, { op: "new", space: "S", name: "B", terminals: ["t1", "t9"] }), /another space/);
  run(s, { op: "delete", space: "S", name: "A" });
  assert.equal(JSON.stringify(s), before);
});

test("the old name ungroup is no operation any more", () => {
  const s = run({}, { op: "new", space: "S", name: "A" });
  assert.throws(() => run(s, { op: "ungroup", space: "S", name: "A" }), /unknown operation "ungroup"/);
});

test("move with a position puts the terminal there, also within its own group", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1", "t2"] });
  s = run(s, { op: "move", group: "A", terminals: ["t3"], index: 1 });
  assert.deepEqual(group(s, "S", "A").members, ["t1", "t3", "t2"]);
  s = run(s, { op: "move", group: "A", terminals: ["t2"], index: 0 });
  assert.deepEqual(group(s, "S", "A").members, ["t2", "t1", "t3"]);
  s = run(s, { op: "move", group: "A", terminals: ["t4"], index: 3 });
  assert.deepEqual(group(s, "S", "A").members, ["t2", "t1", "t3", "t4"]);
  s = run(s, { op: "move", group: "A", terminals: ["t1"] });
  assert.deepEqual(group(s, "S", "A").members, ["t2", "t3", "t4", "t1"]);
});

test("a position outside the group, or not a whole number, is refused", () => {
  const s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  assert.throws(() => run(s, { op: "move", group: "A", terminals: ["t2"], index: 2 }), /position 2 is outside group "A"/);
  assert.throws(() => run(s, { op: "move", group: "A", terminals: ["t2"], index: -1 }), /position -1 is outside group "A"/);
  assert.throws(() => run(s, { op: "move", group: "A", terminals: ["t2"], index: 0.5 }), /position 0.5 is outside group "A"/);
  assert.deepEqual(group(run(s, { op: "move", group: "A", terminals: ["t2"], index: 1 }), "S", "A").members, ["t1", "t2"]);
});

test("order moves a group to a place among the space's groups", () => {
  let s = {};
  for (const name of ["A", "B", "C"]) s = run(s, { op: "new", space: "S", name });
  s = run(s, { op: "order", space: "S", name: "C", index: 0 });
  assert.deepEqual(names(s, "S"), ["C", "A", "B"]);
  s = run(s, { op: "order", space: "S", name: "C", index: 2 });
  assert.deepEqual(names(s, "S"), ["A", "B", "C"]);
  assert.throws(() => run(s, { op: "order", space: "S", name: "A", index: 3 }), /position 3 is outside the space's 3 groups/);
  assert.throws(() => run(s, { op: "order", space: "S", name: "A", index: -1 }), /position -1 is outside/);
  assert.throws(() => run(s, { op: "order", space: "S", name: "X", index: 0 }), /no group "X"/);
});

test("reorder sets a group's member order, and only to the same members", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1", "t2", "t3"] });
  s = run(s, { op: "reorder", space: "S", name: "A", members: ["t3", "t1", "t2"] });
  assert.deepEqual(group(s, "S", "A").members, ["t3", "t1", "t2"]);
  assert.throws(() => run(s, { op: "reorder", space: "S", name: "A", members: ["t3", "t1"] }), /not the members of group "A"/);
  assert.throws(() => run(s, { op: "reorder", space: "S", name: "A", members: ["t3", "t1", "t4"] }), /not the members of group "A"/);
  assert.throws(() => run(s, { op: "reorder", space: "S", name: "A", members: ["t3", "t1", "t1"] }), /not the members of group "A"/);
});

// Tabs a..f; sessions name their tab; "x" is a tab with no agent.
const sess = (terminal, tab, parent = null) => ({ terminal, tab, parent });

test("tab bar order: groups first in group and member order, then the other tabs as they are", () => {
  const tabs = ["a", "b", "x", "c", "d", "e"];
  const sessions = [sess("t1", "a"), sess("t2", "b"), sess("t3", "c"), sess("t4", "d"), sess("t5", "e")];
  const groups = [{ name: "G", members: ["t4", "t2"] }, { name: "H", members: [] }, { name: "K", members: ["t1"] }];
  assert.deepEqual(tabOrder(tabs, sessions, groups), ["d", "b", "a", "x", "c", "e"]);
  assert.deepEqual(tabOrder(tabs, sessions, []), tabs);
});

test("tab bar order: a tab under a running parent sits right after the parent's tab", () => {
  const tabs = ["c", "a", "b", "d"];
  const sessions = [sess("t3", "c", "t1"), sess("t1", "a"), sess("t2", "b"), sess("t4", "d", "t3")];
  assert.deepEqual(tabOrder(tabs, sessions, []), ["a", "c", "d", "b"]);
  const groups = [{ name: "G", members: ["t2", "t1"] }];
  assert.deepEqual(tabOrder(tabs, sessions, groups), ["b", "a", "c", "d"]);
});

test("tab bar order: a parent with no tab in the space leaves the child's tab with the others", () => {
  const tabs = ["a", "b"];
  const sessions = [sess("t1", "a"), sess("t2", "b", "t9")];
  assert.deepEqual(tabOrder(tabs, sessions, [{ name: "G", members: ["t2"] }]), ["b", "a"]);
  assert.deepEqual(tabOrder(["b", "a"], sessions, []), ["b", "a"]);
});

test("tab bar order: a tab follows the group of its first session", () => {
  const tabs = ["a", "b", "c"];
  const sessions = [sess("t1", "a"), sess("t2", "b"), sess("t3", "b"), sess("t4", "c")];
  assert.deepEqual(tabOrder(tabs, sessions, [{ name: "G", members: ["t3"] }]), ["a", "b", "c"]);
  assert.deepEqual(tabOrder(tabs, sessions, [{ name: "G", members: ["t4", "t2"] }]), ["c", "b", "a"]);
});

test("tab bar order: a dropped tab goes before, after or at the end of the other tabs", () => {
  const tabs = ["a", "b", "c", "d"];
  const sessions = ["a", "b", "c", "d"].map((tab, i) => sess(`t${i + 1}`, tab));
  const groups = [{ name: "G", members: ["t1"] }];
  assert.deepEqual(tabOrder(tabs, sessions, groups, { tab: "d", before: "c" }), ["a", "b", "d", "c"]);
  assert.deepEqual(tabOrder(tabs, sessions, groups, { tab: "b", after: "c" }), ["a", "c", "b", "d"]);
  assert.deepEqual(tabOrder(tabs, sessions, groups, { tab: "b", end: true }), ["a", "c", "d", "b"]);
  assert.deepEqual(tabOrder(tabs, sessions, groups, { tab: "c", before: "c" }), ["a", "b", "c", "d"]);
  assert.deepEqual(tabOrder(tabs, sessions, groups, { tab: "c", after: "c" }), ["a", "b", "c", "d"]);
});

test("adopting the tab bar: a group whose tabs stay together takes their order", () => {
  const sessions = ["a", "b", "c", "d"].map((tab, i) => sess(`t${i + 1}`, tab));
  const groups = [{ name: "G", color: "ansi6", members: ["t1", "t2", "t3"] }, { name: "H", color: "ansi3", members: ["t4"] }];
  assert.deepEqual(adoptTabOrder(["b", "c", "a", "d"], sessions, groups), [{ name: "G", members: ["t2", "t3", "t1"] }]);
  assert.deepEqual(adoptTabOrder(["a", "b", "c", "d"], sessions, groups), []);
  assert.deepEqual(adoptTabOrder(["b", "d", "a", "c"], sessions, groups), []);
});

test("adopting the tab bar: a group's child tabs count as its own, and tabless members keep their place last", () => {
  const sessions = [sess("t1", "a"), sess("t2", "b"), sess("t5", "e", "t1"), sess("t3", "c")];
  const groups = [{ name: "G", members: ["t1", "t9", "t2"] }];
  assert.deepEqual(adoptTabOrder(["b", "a", "e", "c"], sessions, groups), [{ name: "G", members: ["t2", "t1", "t9"] }]);
  assert.deepEqual(adoptTabOrder(["b", "a", "c", "e"], sessions, groups), []);
});

test("tab moves turn the current order into the wanted one", () => {
  const play = (from, moves) => {
    const order = [...from];
    for (const { id, index } of moves) { order.splice(order.indexOf(id), 1); order.splice(index - 1, 0, id); }
    return order;
  };
  const cases = [[["a", "b", "c", "d"], ["d", "b", "a", "c"]], [["a", "b", "c"], ["a", "b", "c"]], [["a", "b", "c"], ["c", "b", "a"]]];
  for (const [from, to] of cases) assert.deepEqual(play(from, tabMoves(from, to)), to);
  assert.deepEqual(tabMoves(["a", "b"], ["a", "b"]), []);
  assert.throws(() => tabMoves(["a", "b"], ["a", "c"]), /not the same tabs/);
});

test("colors convert between hex and hue, saturation, brightness", () => {
  assert.deepEqual(hexToHsv("#ff0000"), { h: 0, s: 1, v: 1 });
  assert.deepEqual(hexToHsv("#000000"), { h: 0, s: 0, v: 0 });
  assert.equal(Math.round(hexToHsv("#ff0080").h), 330);
  assert.equal(hsvToHex({ h: 120, s: 1, v: 1 }), "#00ff00");
  assert.equal(hsvToHex({ h: 240, s: 0.5, v: 0.5 }), "#404080");
  for (const hex of ["#4f8cff", "#aabbcc", "#123456", "#ffffff", "#808080", "#ff0080", "#80ff00"]) assert.equal(hsvToHex(hexToHsv(hex)), hex);
  assert.equal(hexToHsv("blue"), null);
});

test("tab bar order: tabs whose first sessions' parents sit in each other's tabs all stay in the bar", () => {
  const sessions = [sess("t1", "a", "t4"), sess("t2", "a"), sess("t3", "b", "t2"), sess("t4", "b"), sess("t5", "c")];
  assert.deepEqual(tabOrder(["a", "b", "c"], sessions, []), ["c", "a", "b"]);
  assert.deepEqual(adoptTabOrder(["a", "b", "c"], sessions, [{ name: "G", members: ["t5"] }]), []);
});

test("tab bar order: a parent in the tab's own pane, or in a tab outside the space, leaves the tab where it is", () => {
  const sessions = [sess("t1", "a"), sess("t2", "b", "t3"), sess("t3", "b"), sess("t4", "c", "t9"), sess("t9", "z")];
  assert.deepEqual(tabOrder(["a", "b", "c"], sessions, []), ["a", "b", "c"]);
  assert.deepEqual(tabOrder(["c", "a", "b"], sessions, [{ name: "G", members: ["t2"] }]), ["b", "c", "a"]);
});

test("tab bar order: a place naming a grouped tab, or next to one, is ignored", () => {
  const tabs = ["a", "b", "c"];
  const sessions = ["a", "b", "c"].map((tab, i) => sess(`t${i + 1}`, tab));
  const groups = [{ name: "G", members: ["t1"] }];
  assert.deepEqual(tabOrder(tabs, sessions, groups, { tab: "a", before: "c" }), ["a", "b", "c"]);
  assert.deepEqual(tabOrder(tabs, sessions, groups, { tab: "c", before: "a" }), ["a", "b", "c"]);
  assert.deepEqual(tabOrder(tabs, sessions, groups, { tab: "a", end: true }), ["a", "b", "c"]);
});

test("adopting the tab bar: a group with one tab is left as it is", () => {
  const sessions = [sess("t1", "a"), sess("t2", "b")];
  assert.deepEqual(adoptTabOrder(["a", "b"], sessions, [{ name: "G", members: ["t9", "t1"] }]), []);
});

test("move with a position keeps several terminals in the order given", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  s = run(s, { op: "move", group: "A", terminals: ["t2", "t3"], index: 0 });
  assert.deepEqual(group(s, "S", "A").members, ["t2", "t3", "t1"]);
});

test("reorder without a member list is refused", () => {
  const s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  assert.throws(() => run(s, { op: "reorder", space: "S", name: "A" }), /not the members of group "A"/);
});

test("closed spaces: this computer's spaces Herdr no longer shows, never another machine's", () => {
  assert.deepEqual(closedSpaces(["S", "X", "m/Y"], ["S"]), ["X"]);
  assert.deepEqual(closedSpaces(["S", "X"], []), []);
  assert.deepEqual(closedSpaces(["S", "X"], ["m/Z"]), []);
  assert.deepEqual(closedSpaces(["S"], ["S", "T"]), []);
});
