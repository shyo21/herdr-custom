// node --test sidebar/live.test.mjs
// live.js's TabKeeper against a stand-in for Herdr's mod API: one space S, tabs a, b, c, …, each
// holding the session t1, t2, t3, … unless a test says otherwise.
import test from "node:test";
import assert from "node:assert/strict";
import { registerHooks } from "node:module";

const API = ["agents", "appHome", "machines", "notify", "panes", "readTextFile", "run", "setShared", "shared",
  "spaces", "terminals", "watchFolder", "writeTextFile"];
registerHooks({
  resolve: (specifier, context, next) => specifier === "herdr" ? { url: "herdr:stand-in", shortCircuit: true } : next(specifier, context),
  load: (url, context, next) => url === "herdr:stand-in"
    ? { format: "module", shortCircuit: true, source: API.map(name => `export const ${name} = (...a) => globalThis.herdr.${name}(...a);`).join("\n") }
    : next(url, context),
});
const { TabKeeper } = await import("./sheet-side-custom/live.js");

// emptyFirst: an empty space R listed before S.
// parents: terminal -> its parent; ended: terminals that have finished.
// shared: more agent sessions, terminal -> the tab they share, listed after the tabs' own.
function world({ tabs = ["a", "b", "c"], machine = null, layout = "ready", store = {}, emptyFirst = false, parents = {}, ended = [],
  shared = {} } = {}) {
  const own = () => h.order.map(tab => ({ address: `t${tabs.indexOf(tab) + 1}`, tab }));
  const more = Object.entries(shared).map(([address, tab]) => ({ address, tab }));
  const h = {
    order: [...tabs], runs: [], notes: [], record: { "sheet-side-custom.groups": store },
    spaces: () => [...(emptyFirst ? [{ id: "R", name: "other", machine: null, tabs: [] }] : []),
      { id: "S", name: "repo", machine, tabs: h.order.map((id, i) => ({ id, index: i + 1 })) }],
    agents: () => [...own(), ...more].map(a => ({ ...a, space: "S" })),
    panes: () => [...own(), ...more].map(a => ({ terminal: a.address, tab: a.tab })),
    terminals: () => [...tabs.map((_tab, i) => `t${i + 1}`), ...Object.keys(shared)]
      .map(address => ({ address, state: ended.includes(address) ? "finished" : "live", parent: parents[address] ?? null })),
    machines: () => machine ? [{ name: machine, layout }] : [],
    run: (name, args) => { h.runs.push([name, args]); return null; },
    notify: n => { h.notes.push(n); return "n"; },
    shared: key => h.record[key],
    setShared: (key, value) => { h.record[key] = value; return null; },
    land: () => {
      for (const [, { id, index }] of h.runs.splice(0)) { h.order.splice(h.order.indexOf(id), 1); h.order.splice(index - 1, 0, id); }
    },
    store: () => h.record["sheet-side-custom.groups"],
  };
  for (const name of ["appHome", "readTextFile", "watchFolder", "writeTextFile"]) h[name] = () => { throw new Error(`${name} is not part of these tests`); };
  globalThis.herdr = h;
  return h;
}
const group = (name, members) => ({ name, color: "ansi6", members });

test("the tab bar takes the groups' order, and waits while the moves are on their way", () => {
  const h = world({ store: { S: [group("G", ["t3"])] } });
  const keeper = new TabKeeper();
  keeper.keep(h.store(), 0);
  assert.deepEqual(h.runs, [["tab.move", { id: "c", index: 1 }]]);
  keeper.keep(h.store(), 1000);
  assert.equal(h.runs.length, 1);
  h.land();
  keeper.keep(h.store(), 1500);
  assert.deepEqual(h.order, ["c", "a", "b"]);
  assert.deepEqual(h.runs, []);
  h.order = ["a", "c", "b"];
  keeper.keep(h.store(), 1600);
  assert.deepEqual(h.runs, [["tab.move", { id: "c", index: 1 }]]);
});

test("moves that never land are told once and not sent again until something changes", () => {
  const h = world({ store: { S: [group("G", ["t3"])] } });
  const keeper = new TabKeeper();
  keeper.keep(h.store(), 0);
  h.runs.length = 0;
  keeper.keep(h.store(), 2999);
  assert.deepEqual([h.runs.length, h.notes.length], [0, 0]);
  keeper.keep(h.store(), 3000);
  assert.equal(h.notes.length, 1);
  assert.match(h.notes[0].body, /did not move the tabs of repo/);
  keeper.keep(h.store(), 9000);
  assert.deepEqual([h.runs.length, h.notes.length], [0, 1]);
  keeper.keep({ S: [group("G", ["t2"])] }, 9500);
  assert.deepEqual(h.runs, [["tab.move", { id: "b", index: 1 }]]);
  h.land();
  keeper.keep({ S: [group("G", ["t2"])] }, 9600);
  h.order = ["a", "b", "c"];
  keeper.keep(h.store(), 9700);
  assert.deepEqual(h.runs, [["tab.move", { id: "c", index: 1 }]]);
});

test("tabs that did not move are not taken as the groups' new order", () => {
  const h = world({ store: { S: [group("G", ["t1", "t2"])] } });
  h.order = ["b", "a", "c"];
  const keeper = new TabKeeper();
  keeper.keep(h.store(), 0);
  keeper.keep(h.store(), 3000);
  keeper.keep(h.store(), 3500);
  assert.deepEqual(h.store().S[0].members, ["t1", "t2"]);
});

test("a new member order from the sidebar moves the tabs, even when the tab bar changed too", () => {
  const h = world({ store: { S: [group("G", ["t1", "t2", "t3"])] } });
  const keeper = new TabKeeper();
  keeper.keep(h.store(), 0);
  h.record["sheet-side-custom.groups"] = { S: [group("G", ["t3", "t1", "t2"])] };
  h.order = ["b", "a", "c"];
  keeper.keep(h.store(), 100);
  h.land();
  assert.deepEqual(h.order, ["c", "a", "b"]);
  assert.deepEqual(h.store().S[0].members, ["t3", "t1", "t2"]);
});

test("a reorder among a group's own tabs in the tab bar becomes the group's order", () => {
  const h = world({ store: { S: [group("G", ["t1", "t2"])] } });
  const keeper = new TabKeeper();
  keeper.keep(h.store(), 0);
  assert.deepEqual(h.runs, []);
  h.order = ["b", "a", "c"];
  keeper.keep(h.store(), 100);
  assert.deepEqual(h.runs, []);
  assert.deepEqual(h.store().S[0].members, ["t2", "t1"]);
});

test("a tab dropped between a group's tabs, or one pulled away from them, is put back", () => {
  const h = world({ tabs: ["a", "b", "c", "d"], store: { S: [group("G", ["t1", "t2"])] } });
  const keeper = new TabKeeper();
  keeper.keep(h.store(), 0);
  h.order = ["a", "c", "b", "d"];
  keeper.keep(h.store(), 100);
  h.land();
  assert.deepEqual(h.order, ["a", "b", "c", "d"]);
  keeper.keep(h.store(), 200);
  h.order = ["b", "c", "d", "a"];
  keeper.keep(h.store(), 300);
  h.land();
  assert.deepEqual(h.order, ["a", "b", "c", "d"]);
  assert.deepEqual(h.store().S[0].members, ["t1", "t2"]);
});

test("the first look puts the tab bar in order; it adopts nothing", () => {
  const h = world({ tabs: ["a", "b", "c"], store: { S: [group("G", ["t1", "t2"])] } });
  h.order = ["b", "a", "c"];
  new TabKeeper().keep(h.store(), 0);
  h.land();
  assert.deepEqual(h.order, ["a", "b", "c"]);
  assert.deepEqual(h.store().S[0].members, ["t1", "t2"]);
});

test("a dropped session's tab goes where it was dropped, in its own space, once", () => {
  const h = world({ emptyFirst: true });
  const keeper = new TabKeeper();
  keeper.placeNext("S", { tab: "a", after: "c" });
  keeper.keep(h.store(), 0);
  h.land();
  assert.deepEqual(h.order, ["b", "c", "a"]);
  keeper.keep(h.store(), 100);
  h.order = ["a", "b", "c"];
  keeper.keep(h.store(), 200);
  assert.deepEqual(h.runs, []);
});

test("another machine's tabs wait until its layout has loaded", () => {
  const h = world({ machine: "m", layout: "loading", store: { S: [group("G", ["t3"])] } });
  const keeper = new TabKeeper();
  keeper.keep(h.store(), 0);
  assert.deepEqual(h.runs, []);
  globalThis.herdr.machines = () => [{ name: "m", layout: "ready" }];
  keeper.keep(h.store(), 100);
  assert.deepEqual(h.runs, [["tab.move", { id: "c", index: 1 }]]);
});

test("a tab follows its parent's tab while the parent runs, and not after it has ended", () => {
  const h = world({ parents: { t3: "t1" } });
  new TabKeeper().keep(h.store(), 0);
  h.land();
  assert.deepEqual(h.order, ["a", "c", "b"]);
  const g = world({ parents: { t3: "t1" }, ended: ["t1"] });
  new TabKeeper().keep(g.store(), 0);
  assert.deepEqual(g.runs, []);
});

test("the groups of a space Herdr has closed are dropped from the record", () => {
  const h = world({ store: { S: [group("G", [])], X: [group("old", ["t9"])], "m/Y": [group("far", [])] } });
  new TabKeeper().keep(h.store(), 0);
  assert.deepEqual(Object.keys(h.store()), ["S", "m/Y"]);
});

test("while this computer's layout is still loading, no space counts as closed", () => {
  const h = world({ store: { S: [group("G", [])], X: [group("old", [])] } });
  globalThis.herdr.machines = () => [{ name: null, layout: "loading" }];
  new TabKeeper().keep(h.store(), 0);
  assert.deepEqual(Object.keys(h.store()), ["S", "X"]);
});

const queue = (h, ...drops) => { h.record["sheet-side-custom.drops"] = drops.map((d, i) => ({ id: `d${i}`, at: 0, space: "S", ...d })); };

test("a drop made in the tab bar is carried out once: the tab joins the group it lands in", () => {
  const h = world({ store: { S: [group("G", ["t1"])] } });
  queue(h, { kind: "tab", tab: "c", before: "a" });
  const keeper = new TabKeeper();
  keeper.keep(h.store(), 100);
  assert.deepEqual(h.store().S[0].members, ["t3", "t1"]);
  assert.deepEqual(h.record["sheet-side-custom.drops"], []);
  h.land();
  assert.deepEqual(h.order, ["c", "a", "b"]);
  keeper.keep(h.store(), 200);
  assert.deepEqual([h.runs, h.notes], [[], []]);
});

test("a tab dropped among the other tabs leaves its group and lands where it was dropped", () => {
  const h = world({ tabs: ["a", "b", "c", "d"], store: { S: [group("G", ["t1", "t2"])] } });
  queue(h, { kind: "tab", tab: "a", after: "c" });
  new TabKeeper().keep(h.store(), 100);
  h.land();
  assert.deepEqual(h.store().S[0].members, ["t2"]);
  assert.deepEqual(h.order, ["b", "c", "a", "d"]);
});

test("a group dragged in the tab bar takes its new place, and its tabs follow", () => {
  const h = world({ store: { S: [group("G", ["t1"]), group("H", ["t3"])] } });
  queue(h, { kind: "group", name: "H", before: "G" });
  new TabKeeper().keep(h.store(), 100);
  h.land();
  assert.deepEqual(h.store().S.map(g => g.name), ["H", "G"]);
  assert.deepEqual(h.order, ["c", "a", "b"]);
});

test("a drop the rules refuse, or one left waiting too long, changes nothing and is told", () => {
  const h = world({ store: { S: [group("G", ["t1"])] } });
  queue(h, { kind: "tab", tab: "b", into: "K" }, { kind: "tab", tab: "b", before: "a", at: -20000 });
  new TabKeeper().keep(h.store(), 100);
  assert.deepEqual(h.store().S[0].members, ["t1"]);
  assert.deepEqual(h.notes.map(n => n.title), ["Tab not moved", "Tab not moved"]);
  assert.match(h.notes[0].body, /no group "K"/);
  assert.match(h.notes[1].body, /waited more than 10 s/);
});

test("a tab's sessions are gathered into its first one's group, and a move out of another is told", () => {
  const h = world({ shared: { t4: "a" }, store: { S: [group("G", ["t1"]), group("H", ["t4", "t2"])] } });
  new TabKeeper().keep(h.store(), 0);
  assert.deepEqual(h.store().S.map(g => g.members), [["t1", "t4"], ["t2"]]);
  assert.equal(h.notes.length, 1);
  assert.match(h.notes[0].body, /t4 left H for G, where t1 is/);
});

test("a session that appears in a grouped tab joins the group without a word", () => {
  const h = world({ shared: { t4: "b" }, store: { S: [group("G", ["t2"])] } });
  new TabKeeper().keep(h.store(), 0);
  assert.deepEqual(h.store().S[0].members, ["t2", "t4"]);
  assert.deepEqual(h.notes, []);
});

test("the tab bar is told each tab's group and kind, and only when that changes", () => {
  const h = world({ store: { S: [group("G", ["t2"])] } });
  const keeper = new TabKeeper();
  keeper.keep(h.store(), 0);
  assert.deepEqual(h.record["sheet-side-custom.tabs"], { S: { groups: [{ name: "G", color: "ansi6" }],
    tabs: { a: { group: -1, kind: "agent" }, b: { group: 0, kind: "agent" }, c: { group: -1, kind: "agent" } } } });
  let writes = 0;
  const set = globalThis.herdr.setShared;
  globalThis.herdr.setShared = (key, value) => { if (key === "sheet-side-custom.tabs") writes++; return set(key, value); };
  h.land();
  keeper.keep(h.store(), 100);
  assert.equal(writes, 0);
  keeper.unreadable();
  assert.deepEqual(h.record["sheet-side-custom.tabs"], {});
});
