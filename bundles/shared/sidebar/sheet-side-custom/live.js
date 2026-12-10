// The groups record against the running app: who is where now, changing the record, and the
// requests agents send with herdr-group (a JSON file in <app home>/groups/requests, answered by a
// file of the same name in <app home>/groups/results).
import { agents, appHome, notify, panes, readTextFile, setShared, shared, spaces, terminals, watchFolder, writeTextFile } from "herdr";
import { STORE_KEY, apply, groupOf, readStore } from "./groups.js";

export function liveEnv() {
  const tabSpace = new Map(spaces().flatMap(s => s.tabs.map(tab => [tab.id, s.id])));
  const paneOf = new Map(panes().filter(p => p.terminal).map(p => [p.terminal, p]));
  const all = terminals();
  const byAddress = new Map(all.map(k => [k.address, k]));
  const live = new Set(all.filter(k => k.state === "live").map(k => k.address));
  const listed = new Set(agents().map(a => a.address));
  return {
    spaceOf: t => {
      const pane = paneOf.get(t);
      return pane ? tabSpace.get(pane.tab) ?? null : null;
    },
    parentRunning: t => Boolean(byAddress.get(t)?.parent && live.has(byAddress.get(t).parent)),
    isAgent: t => listed.has(t),
  };
}

// Applies one change to the shared record; throws with the reason, and then nothing changed.
export function change(op) {
  setShared(STORE_KEY, apply(readStore(shared(STORE_KEY)), op, liveEnv()));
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

function answer(req) {
  const env = liveEnv();
  if (req.op === "list") return { spaces: listing(req.all ? spaces().map(s => s.id) : [spaceFor(req, env)]) };
  const space = spaceFor(req, env);
  change({ ...req, space });
  return { spaces: listing([space]) };
}

// Runs in the agents list's copy only: one answer per request.
export function serveRequests(cx) {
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
        try { result = { ok: true, ...answer(JSON.parse(text)) }; }
        catch (err) { result = { ok: false, error: err.message ?? String(err) }; }
        try { await writeTextFile(`${outbox}/${name}`, JSON.stringify(result), null); }
        catch (err) { notify({ title: "Groups: an answer was not written", body: `${outbox}/${name}: ${err.message ?? err}`, level: "error" }); }
      }
    }
  });
}
