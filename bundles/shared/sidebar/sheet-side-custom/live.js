// The groups record against the running app: who is where now, changing the record, keeping the
// tab bar in the sidebar's order, what the tab bar shows of the groups and the drops made there, and
// the requests agents send with herdr-group (a JSON file in <app home>/groups/requests, answered by
// a file of the same name in <app home>/groups/results).
import { agents, appHome, machines, notify, panes, readTextFile, run, setShared, shared, spaces, terminals, watchFolder, writeTextFile } from "herdr";
import { DROP_KEY, STORE_KEY, VIEW_KEY, adoptTabOrder, apply, closedSpaces, dropPlan, gatherTabs, groupOf, readStore, tabMoves, tabOrder, tabView } from "./groups.js";

export function liveEnv() {
  const tabSpace = new Map(spaces().flatMap(s => s.tabs.map(tab => [tab.id, s.id])));
  const paneOf = new Map(panes().filter(p => p.terminal).map(p => [p.terminal, p]));
  const all = terminals();
  const byAddress = new Map(all.map(k => [k.address, k]));
  const live = new Set(all.filter(k => k.state === "live").map(k => k.address));
  const listed = new Map(agents().map(a => [a.address, a]));
  const parentRunning = t => Boolean(byAddress.get(t)?.parent && live.has(byAddress.get(t).parent));
  const byTab = new Map();
  for (const a of listed.values()) {
    if (parentRunning(a.address)) continue;
    if (!byTab.has(a.tab)) byTab.set(a.tab, []);
    byTab.get(a.tab).push(a.address);
  }
  return {
    spaceOf: t => {
      const pane = paneOf.get(t);
      return pane ? tabSpace.get(pane.tab) ?? null : null;
    },
    parentRunning,
    isAgent: t => listed.has(t),
    tabMates: t => listed.has(t) && !parentRunning(t) ? byTab.get(listed.get(t).tab) : [t],
  };
}

// Applies one change to the shared record; throws with the reason, and then nothing changed.
export function change(op) {
  setShared(STORE_KEY, apply(readStore(shared(STORE_KEY)), op, liveEnv()));
}

// One space's tabs in order, and its sessions for groups.js tabOrder: agents first, so a tab goes with
// its first agent; then the other terminals, which only place the tabs of their children.
export function spaceTabs(space) {
  const tabs = [...space.tabs].sort((a, b) => a.index - b.index).map(tab => tab.id);
  const here = new Set(tabs);
  const all = terminals();
  const live = new Set(all.filter(k => k.state === "live").map(k => k.address));
  const parentOf = new Map(all.map(k => [k.address, k.parent && live.has(k.parent) ? k.parent : null]));
  const listed = agents().filter(a => here.has(a.tab))
    .map(a => ({ terminal: a.address, tab: a.tab, parent: parentOf.get(a.address) ?? null, agent: true }));
  const seen = new Set(listed.map(s => s.terminal));
  const rest = panes().filter(p => p.terminal && here.has(p.tab) && !seen.has(p.terminal))
    .map(p => ({ terminal: p.terminal, tab: p.tab, parent: parentOf.get(p.terminal) ?? null, agent: false }));
  return { tabs, sessions: [...listed, ...rest] };
}

const SETTLE_MS = 3000;
// A drop the tab bar made this long ago is not carried out: the person has moved on.
const DROP_MAX_MS = 10000;

// Puts each space's tabs in the sidebar's order, from the agents list's copy on every render. A
// group's tabs reordered in the tab bar while the record stayed (they still sit together) change the
// group's member order instead. Moves still on their way hold that space; moves that never land are
// told once and not sent again until the tabs or the record change. Before that it carries out the
// drops the person made in the tab bar and keeps each tab's sessions in one group, and after it
// publishes what the tab bar shows of the groups.
export class TabKeeper {
  constructor() {
    this.seen = new Map();
    this.pending = new Map();
    this.failed = new Map();
    this.place = null;
  }

  // One ungrouped tab to put next to another (or last) on the next pass: a dropped session's.
  placeNext(space, place) {
    this.place = { space, place };
  }

  keep(store, now) {
    store = this.takeDrops(store, now);
    const loaded = machines();
    // A closed space's groups can never show again: they leave the record.
    if (!loaded.some(m => m.name === null && m.layout !== "ready")) {
      const gone = closedSpaces(Object.keys(store), spaces().map(s => s.id));
      if (gone.length) {
        store = Object.fromEntries(Object.entries(store).filter(([id]) => !gone.includes(id)));
        setShared(STORE_KEY, store);
      }
    }
    // Another machine's tabs only once its layout has loaded whole.
    const ready = new Set(loaded.filter(m => m.layout === "ready").map(m => m.name));
    const view = {};
    for (const space of spaces()) {
      if (space.machine && !ready.has(space.machine)) continue;
      const { tabs, sessions } = spaceTabs(space);
      let groups = store[space.id] ?? [];
      const gathered = gatherTabs(groups, sessions);
      if (gathered.groups !== groups) {
        groups = gathered.groups;
        store = { ...store, [space.id]: groups };
        setShared(STORE_KEY, store);
        if (gathered.moved.length) notify({ title: "Sessions moved to their tab's group", level: "info",
          body: gathered.moved.map(m => `${m.terminal} left ${m.from} for ${m.to ?? "no group"}, where ${m.lead} is: they share a tab.`).join("\n") });
      }
      view[space.id] = tabView(tabs, sessions, groups);
      const record = JSON.stringify(groups);
      const order = tabs.join("\n");
      const pending = this.pending.get(space.id);
      if (pending) {
        if (order === pending.want) this.pending.delete(space.id);
        else if (now - pending.at < SETTLE_MS) continue;
        else {
          this.pending.delete(space.id);
          this.failed.set(space.id, pending.signature);
          notify({ title: "Tab order not kept", level: "error",
            body: `Herdr did not move the tabs of ${space.name} into the sidebar's order within ${SETTLE_MS / 1000} s.` });
        }
      }
      const seen = this.seen.get(space.id);
      this.seen.set(space.id, { record, order });
      if (seen && seen.record === record && seen.order !== order) {
        const adopted = adoptTabOrder(tabs, sessions, groups);
        if (adopted.length) {
          try { for (const { name, members } of adopted) change({ op: "reorder", space: space.id, name, members }); }
          catch (err) { notify({ title: "Group order not changed", body: err.message, level: "error" }); }
          continue;
        }
      }
      const place = this.place?.space === space.id ? this.place.place : null;
      if (place) this.place = null;
      const want = tabOrder(tabs, sessions, groups, place);
      const wanted = want.join("\n");
      const signature = `${order}|${wanted}`;
      if (wanted === order || this.failed.get(space.id) === signature) continue;
      this.failed.delete(space.id);
      for (const move of tabMoves(tabs, want)) run("tab.move", move);
      this.pending.set(space.id, { want: wanted, at: now, signature });
    }
    if (JSON.stringify(view) !== JSON.stringify(shared(VIEW_KEY) ?? null)) setShared(VIEW_KEY, view);
  }

  // With no record to read the tab bar shows no groups.
  unreadable() {
    if (JSON.stringify(shared(VIEW_KEY) ?? null) !== "{}") setShared(VIEW_KEY, {});
  }

  // Carries out the drops the tab bar queued, each once, and returns the record as it then is.
  takeDrops(store, now) {
    const queue = shared(DROP_KEY);
    if (queue === undefined || queue === null || (Array.isArray(queue) && queue.length === 0)) return store;
    setShared(DROP_KEY, []);
    if (!Array.isArray(queue)) {
      notify({ title: "Tab drops not read", body: `The shared value ${DROP_KEY} is not a list.`, level: "error" });
      return store;
    }
    for (const drop of queue) {
      try {
        if (!(now - drop.at <= DROP_MAX_MS)) throw new Error(`The drop waited more than ${DROP_MAX_MS / 1000} s for the sidebar.`);
        const space = spaces().find(s => s.id === drop.space);
        if (!space) throw new Error(`No space ${drop.space}.`);
        const { tabs, sessions } = spaceTabs(space);
        const { ops, place } = dropPlan(tabs, sessions, readStore(shared(STORE_KEY))[space.id] ?? [], drop);
        for (const op of ops) change({ ...op, space: space.id });
        if (place) this.placeNext(space.id, place);
      } catch (err) {
        notify({ title: "Tab not moved", body: err.message ?? String(err), level: "error" });
      }
    }
    return readStore(shared(STORE_KEY));
  }
}

function spaceFor(req, env) {
  if (req.space) {
    const hits = spaces().filter(s => s.id === req.space || s.name === req.space);
    if (hits.length === 1) return hits[0].id;
    throw new Error(hits.length ? `several spaces are named "${req.space}": give its id` : `no space "${req.space}"`);
  }
  const t = req.terminals?.[0];
  if (t) {
    const space = env.spaceOf(t);
    if (!space) throw new Error(`${t} has no tab in Herdr`);
    return space;
  }
  const space = req.caller ? env.spaceOf(req.caller) : null;
  if (!space) throw new Error(`${req.caller ?? "this terminal"} has no tab in Herdr: give --space`);
  return space;
}

// What a space holds now, for agents: each group with its sessions, then the sessions in none.
function listing(ids) {
  const store = readStore(shared(STORE_KEY));
  const sessions = agents().map(a => ({ terminal: a.address, space: a.space, tab: a.tab_index, title: a.title }));
  const session = t => sessions.find(s => s.terminal === t) ?? { terminal: t, tab: null, title: null };
  return ids.map(id => {
    const groups = store[id] ?? [];
    return {
      id, name: spaces().find(s => s.id === id)?.name ?? null,
      groups: groups.map(g => ({ name: g.name, color: g.color, sessions: g.members.map(session) })),
      ungrouped: sessions.filter(s => s.space === id && groupOf(groups, s.terminal) === null),
    };
  });
}

// After a change the answer waits until the space's tabs have moved into the groups' order, so its
// tab numbers are the new ones; past SETTLE_MS it answers anyway, and the keeper tells the person
// what did not move.
async function answer(req, wait, keeper) {
  const env = liveEnv();
  if (req.op === "list") return { spaces: listing(req.all ? spaces().map(s => s.id) : [spaceFor(req, env)]) };
  const id = spaceFor(req, env);
  change({ ...req, space: id });
  keeper.keep(readStore(shared(STORE_KEY)), Date.now());
  for (let waited = 0; waited < SETTLE_MS; waited += 100) {
    const space = spaces().find(s => s.id === id);
    if (!space) break;
    const { tabs, sessions } = spaceTabs(space);
    if (tabOrder(tabs, sessions, readStore(shared(STORE_KEY))[id] ?? []).join("\n") === tabs.join("\n")) break;
    await wait(100);
  }
  return { spaces: listing([id]) };
}

// Runs in the agents list's copy only: one answer per request.
export function serveRequests(cx, keeper) {
  const home = appHome().replace(/[\\/]+$/, "");
  const inbox = `${home}/groups/requests`;
  const outbox = `${home}/groups/results`;
  const seen = new Set();
  let failures = 0;
  const wait = ms => new Promise(resolve => cx.timer.after(ms, () => resolve()));
  cx.spawn(async () => {
    for (;;) {
      let paths;
      try {
        paths = await watchFolder(inbox);
        failures = 0;
      } catch (err) {
        // The installer makes the folder; a third failure in a row is no passing state.
        if (++failures === 3) notify({ title: "Groups: agents' requests are not read", body: `${inbox}: ${err.message ?? err}`, level: "error" });
        await wait(5000);
        continue;
      }
      for (const path of paths) {
        const name = path.split(/[\\/]/).pop();
        if (!/^[\w.-]+\.json$/.test(name) || seen.has(name)) continue;
        const text = await readTextFile(path);
        if (text === null) continue;
        seen.add(name);
        let result;
        try { result = { ok: true, ...(await answer(JSON.parse(text), wait, keeper)) }; }
        catch (err) { result = { ok: false, error: err.message ?? String(err) }; }
        try { await writeTextFile(`${outbox}/${name}`, JSON.stringify(result), null); }
        catch (err) { notify({ title: "Groups: an answer was not written", body: `${outbox}/${name}: ${err.message ?? err}`, level: "error" }); }
      }
    }
  });
}
