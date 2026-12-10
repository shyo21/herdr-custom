// node --test sidebar/groups.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import {
  PRESETS, apply, arrange, autoColor, cleanName, moveTargets, parseColor, readStore,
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

test("a group stays, empty, when its last member leaves; only ungroup deletes it", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  s = run(s, { op: "remove", terminals: ["t1"] });
  assert.deepEqual(names(s, "S"), ["A"]);
  assert.deepEqual(group(s, "S", "A").members, []);
  s = run(s, { op: "new", space: "S", name: "B", terminals: ["t2"] });
  s = run(s, { op: "move", group: "B", terminals: ["t2"] });
  s = run(s, { op: "ungroup", space: "S", name: "A" });
  assert.deepEqual(names(s, "S"), ["B"]);
});

test("new group from a group's only member leaves the old group in place", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1"] });
  s = run(s, { op: "new", space: "S", name: "B", terminals: ["t1"] });
  assert.deepEqual(names(s, "S"), ["A", "B"]);
  assert.deepEqual(group(s, "S", "A").members, []);
  assert.deepEqual(group(s, "S", "B").members, ["t1"]);
});

test("ungroup frees every member at once", () => {
  let s = run({}, { op: "new", space: "S", name: "A", terminals: ["t1", "t2", "t3"] });
  s = run(s, { op: "ungroup", space: "S", name: "A" });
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
  assert.throws(() => run(s, { op: "ungroup", space: "S", name: "X" }), /no group "X"/);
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

test("display: the store's groups in order, empty ones too, members in tab order, the rest after", () => {
  const groups = [{ name: "B", color: "ansi3", members: ["t3", "t1"] }, { name: "A", color: "ansi6", members: [] }];
  const items = ["t1", "t2", "t3", "t4"].map(address => ({ address }));
  const { groups: shown, loose } = arrange(items, groups, it => it.address);
  assert.deepEqual(shown.map(g => [g.name, g.color, g.members.map(m => m.address)]), [["B", "ansi3", ["t1", "t3"]], ["A", "ansi6", []]]);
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
  run(s, { op: "ungroup", space: "S", name: "A" });
  assert.equal(JSON.stringify(s), before);
});
