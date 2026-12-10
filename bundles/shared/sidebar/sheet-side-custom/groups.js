// Session groups. The one record is Herdr's shared value STORE_KEY:
//   { <space id>: [{ name, color, members: [terminal address, ...] }, ...] }
// in display order. The sidebar's menus and agents' herdr-group requests both change it through
// apply(). No Herdr imports: groups.test.mjs runs this file under node.

export const STORE_KEY = "sheet-side-custom.groups";
// What the tab bar shows of each space's groups, written by the keeper (live.js) from tabView(), and
// the drops the person makes in the tab bar, queued there for the keeper as dropPlan() reads them.
// sheet-tabs-custom/main.js names both keys too.
export const VIEW_KEY = "sheet-side-custom.tabs";
export const DROP_KEY = "sheet-side-custom.drops";
// This mod's folder name, for the menus it opens over itself.
export const SELF = "sheet-side-custom";
// The space colors' theme tokens, in the order the space menu shows them (spaces.js PALETTE).
export const PRESETS = ["ansi6", "ansi3", "ansi4", "ansi5", "ansi2", "ansi1"];

export function cleanName(text) {
  const name = (text ?? "").trim();
  return name || null;
}

export function parseColor(text) {
  const m = /^#?([0-9a-f]{3}|[0-9a-f]{6})$/i.exec((text ?? "").trim());
  if (!m) return null;
  const hex = m[1].length === 3 ? [...m[1]].map(c => c + c).join("") : m[1];
  return `#${hex.toLowerCase()}`;
}

const hsl = (h, s, l) => {
  const f = n => {
    const k = (n + h / 30) % 12;
    const v = l - s * Math.min(l, 1 - l) * Math.max(-1, Math.min(k - 3, 9 - k, 1));
    return Math.round(v * 255).toString(16).padStart(2, "0");
  };
  return `#${f(0)}${f(8)}${f(4)}`;
};

// The first preset no group uses, then colors spread around the hue circle.
export function autoColor(groups) {
  const used = new Set(groups.map(g => g.color));
  const free = PRESETS.find(token => !used.has(token));
  if (free) return free;
  for (let i = 0; ; i++) {
    const color = hsl((i * 137.508 + 20) % 360, 0.55, 0.58);
    if (!used.has(color)) return color;
  }
}

// Hue in degrees, saturation and brightness from 0 to 1; null for what parseColor refuses.
export function hexToHsv(text) {
  const hex = parseColor(text);
  if (!hex) return null;
  const [r, g, b] = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) / 255);
  const max = Math.max(r, g, b), d = max - Math.min(r, g, b);
  let h = 0;
  if (d) h = max === r ? ((g - b) / d + 6) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
  return { h: h * 60, s: max ? d / max : 0, v: max };
}

export function hsvToHex({ h, s, v }) {
  const f = n => {
    const k = (n + h / 60) % 6;
    return Math.round((v - v * s * Math.max(0, Math.min(k, 4 - k, 1))) * 255).toString(16).padStart(2, "0");
  };
  return `#${f(5)}${f(3)}${f(1)}`;
}

export function readStore(value) {
  if (value === undefined || value === null) return {};
  if (typeof value !== "object" || Array.isArray(value)) throw new Error("the groups record is not an object");
  for (const [space, groups] of Object.entries(value)) {
    if (!Array.isArray(groups)) throw new Error(`the groups record's ${space}: not a list`);
    groups.forEach((g, i) => {
      const ok = g && typeof g.name === "string" && g.name && typeof g.color === "string"
        && Array.isArray(g.members) && g.members.every(m => typeof m === "string");
      if (!ok) throw new Error(`the groups record's ${space}[${i}] is not { name, color, members }`);
    });
  }
  return value;
}

// This computer's spaces the record names but Herdr no longer shows. Another machine's space ids
// carry its name ("m/…") and wait for it; with none of this computer's spaces shown, none are closed.
export function closedSpaces(recorded, shown) {
  const local = shown.filter(id => !id.includes("/"));
  return local.length ? recorded.filter(id => !id.includes("/") && !local.includes(id)) : [];
}

export const groupOf = (groups, address) => groups.find(g => g.members.includes(address))?.name ?? null;

export const moveTargets = (groups, current) => groups.map(g => g.name).filter(name => name !== current);

// One space's rows (in tab order) split by the space's groups: the groups in their order, empty
// ones too, each with its rows in the group's member order; the other rows after, as they came.
export function arrange(items, groups, addressOf) {
  const shown = groups.map(g => ({ name: g.name, color: g.color, members: [] }));
  const loose = [];
  for (const item of items) {
    const i = groups.findIndex(g => g.members.includes(addressOf(item)));
    if (i < 0) loose.push(item);
    else shown[i].members.push(item);
  }
  shown.forEach((g, i) => g.members.sort((a, b) => groups[i].members.indexOf(addressOf(a)) - groups[i].members.indexOf(addressOf(b))));
  return { groups: shown, loose };
}

// The tab bar follows the sidebar. tabs: one space's tab ids in their order. sessions: { terminal,
// tab, parent, agent } in pane order, agents first, parent being a running parent's address or null
// and agent whether the sidebar lists it. A tab goes with its first session: right after its
// parent's tab when that runs in this space, else with its group.
function tabTree(tabs, sessions, groups) {
  const pos = new Map(tabs.map((tab, i) => [tab, i]));
  const first = new Map();
  for (const s of sessions) if (pos.has(s.tab) && !first.has(s.tab)) first.set(s.tab, s);
  const tabOf = new Map(sessions.map(s => [s.terminal, s.tab]));
  const kids = new Map(), top = [];
  for (const tab of tabs) {
    const parent = tabOf.get(first.get(tab)?.parent);
    if (parent !== undefined && parent !== tab && pos.has(parent)) {
      if (!kids.has(parent)) kids.set(parent, []);
      kids.get(parent).push(tab);
    } else top.push(tab);
  }
  const groupOfTab = tab => groups.findIndex(g => g.members.includes(first.get(tab)?.terminal));
  const rank = tab => groups[groupOfTab(tab)].members.indexOf(first.get(tab).terminal);
  // A tab and the tabs under it, each once: tabs whose parents sit in each other's tabs (several
  // panes) are under no top tab, and come last as they are.
  const walker = (placed = new Set()) => {
    const walk = tab => placed.has(tab) ? [] : (placed.add(tab), [tab, ...(kids.get(tab) ?? []).flatMap(walk)]);
    return { walk, placed };
  };
  const emit = roots => {
    const { walk, placed } = walker();
    return [...roots.flatMap(walk), ...tabs.filter(tab => !placed.has(tab)).flatMap(walk)];
  };
  const below = tab => walker().walk(tab).slice(1);
  // The top tab each tab sits under, itself for a top tab; absent for tabs under no top tab.
  const topOf = new Map(top.flatMap(t => [t, ...below(t)].map(tab => [tab, t])));
  return { pos, first, top, topOf, groupOfTab, rank, below, emit, tabOf };
}

// The sessions of a tab a group holds: the agents the sidebar lists that run under no running parent.
const unitOf = (sessions, tab) => sessions.filter(s => s.tab === tab && s.agent && s.parent === null).map(s => s.terminal);

// place: { tab, before | after: tab } or { tab, end: true } moves one ungrouped tab among the others.
export function tabOrder(tabs, sessions, groups, place = null) {
  const { top, groupOfTab, rank, emit } = tabTree(tabs, sessions, groups);
  const loose = top.filter(tab => groupOfTab(tab) < 0);
  const anchor = place?.end ? null : place?.before ?? place?.after;
  if (place && place.tab !== anchor && loose.includes(place.tab) && (place.end || loose.includes(anchor))) {
    loose.splice(loose.indexOf(place.tab), 1);
    loose.splice(place.end ? loose.length : loose.indexOf(anchor) + (place.after ? 1 : 0), 0, place.tab);
  }
  const blocks = groups.map((_g, i) => top.filter(tab => groupOfTab(tab) === i).sort((a, b) => rank(a) - rank(b)));
  return emit([...blocks.flat(), ...loose]);
}

// A group whose tabs (with the tabs under them) still sit together, in another order than its
// members, was reordered in the tab bar: it takes the tab bar's order. Returns { name, members } each.
export function adoptTabOrder(tabs, sessions, groups) {
  const { pos, top, groupOfTab, below, tabOf } = tabTree(tabs, sessions, groups);
  return groups.flatMap((g, i) => {
    const own = top.filter(tab => groupOfTab(tab) === i).flatMap(tab => [tab, ...below(tab)]).map(tab => pos.get(tab));
    if (own.length < 2 || Math.max(...own) - Math.min(...own) + 1 !== own.length) return [];
    const at = m => pos.get(tabOf.get(m)) ?? Infinity;
    const members = [...g.members].sort((a, b) => at(a) - at(b));
    return members.join("\n") === g.members.join("\n") ? [] : [{ name: g.name, members }];
  });
}

// Groups hold tabs: the sessions of one tab a group may hold share the group of the tab's first
// one, or none, and sit together in it in the tab's order. Returns the space's groups made so (the
// same array when nothing changes) and each session that had to leave another group for it; one
// that was in no group joins without a word.
export function gatherTabs(groups, sessions) {
  const work = groups.map(g => ({ ...g, members: [...g.members] }));
  const moved = [];
  for (const tab of new Set(sessions.map(s => s.tab))) {
    const unit = unitOf(sessions, tab);
    if (unit.length < 2) continue;
    const home = work.find(g => g.members.includes(unit[0])) ?? null;
    for (const t of unit.slice(1)) {
      const from = work.find(g => g.members.includes(t));
      if (from && from !== home) moved.push({ terminal: t, from: from.name, to: home?.name ?? null, lead: unit[0] });
    }
    for (const g of work) if (g !== home) g.members = g.members.filter(m => !unit.includes(m));
    if (!home) continue;
    const at = home.members.findIndex(m => unit.includes(m));
    const rest = home.members.filter(m => !unit.includes(m));
    home.members = [...rest.slice(0, at), ...unit, ...rest.slice(at)];
  }
  return { groups: JSON.stringify(work) === JSON.stringify(groups) ? groups : work, moved };
}

// What the tab bar shows of one space: the groups in order, and for each tab the index of the group
// it sits in (-1 for none; a tab under another sits in that one's) and its kind: "child" for a tab
// that sits under another and goes where that one goes, "agent" when its first session may join a
// group, "plain" for any other tab, which moves only among the tabs in no group.
export function tabView(tabs, sessions, groups) {
  const { first, top, topOf, groupOfTab, below } = tabTree(tabs, sessions, groups);
  const kind = tab => {
    const s = first.get(tab);
    return topOf.get(tab) !== tab ? "child" : s?.agent && s.parent === null ? "agent" : "plain";
  };
  const view = { groups: groups.map(g => ({ name: g.name, color: g.color })), tabs: {} };
  // Keyed in a fixed order, so a reorder alone leaves the view as it was.
  for (const tab of [...tabs].sort()) view.tabs[tab] = { group: -1, kind: kind(tab) };
  for (const t of top) {
    const g = groupOfTab(t);
    for (const tab of [t, ...below(t)]) view.tabs[tab].group = g;
  }
  return view;
}

// Where a tab's sessions (moving) land among a group's members by another tab's (by): before the
// first of those or after the last, counted after moving has left, as apply()'s move takes it.
export function placeBy(members, moving, by, side) {
  const rest = members.filter(m => !moving.includes(m));
  const own = rest.filter(m => by.includes(m));
  if (!own.length) throw new Error("the session it was dropped by is not in that group");
  return side === "after" ? rest.indexOf(own.at(-1)) + 1 : rest.indexOf(own[0]);
}

// A drop the person made in the tab bar, as the changes it asks for: { ops, place }, ops being
// apply() operations without their space, place tabOrder's or null. drop is
// { kind: "tab", tab, before | after: tab }, { kind: "tab", tab, end: true },
// { kind: "tab", tab, into: group name }, { kind: "group", name, before | after: group name } or
// { kind: "group", name, end: true }. A tab joins the group of the tab it lands by, or leaves its
// own among the other tabs; landing by a tab under another is landing after that one's top tab.
// Throws with the reason when the rules refuse it.
export function dropPlan(tabs, sessions, groups, drop) {
  const none = { ops: [], place: null };
  if (drop.kind === "group") {
    const others = groups.filter(g => g.name !== drop.name);
    if (others.length === groups.length) throw new Error(`no group "${drop.name}" in this space`);
    if (drop.end) return { ops: [{ op: "order", name: drop.name, index: others.length }], place: null };
    const target = drop.before ?? drop.after;
    if (target === drop.name) return none;
    const i = others.findIndex(g => g.name === target);
    if (i < 0) throw new Error(`no group "${target}" in this space`);
    return { ops: [{ op: "order", name: drop.name, index: i + (drop.after === undefined ? 0 : 1) }], place: null };
  }
  if (drop.kind !== "tab") throw new Error(`unknown drop "${drop.kind}"`);
  const { pos, topOf, groupOfTab, tabOf } = tabTree(tabs, sessions, groups);
  if (!pos.has(drop.tab)) throw new Error("the dragged tab is no longer in this space");
  if (topOf.get(drop.tab) !== drop.tab) throw new Error("a tab under its running parent's goes where that one goes");
  const unit = unitOf(sessions, drop.tab);
  const joined = unit.find(t => groups.some(g => g.members.includes(t)));
  const leave = joined === undefined ? [] : [{ op: "remove", terminals: [joined] }];
  const join = (group, index) => {
    if (!unit.length) throw new Error("a tab without an agent session joins no group");
    return { ops: [{ op: "move", group, terminals: [unit[0]], ...(index === undefined ? {} : { index }) }], place: null };
  };
  if (drop.end) return { ops: leave, place: { tab: drop.tab, end: true } };
  if (drop.into !== undefined) {
    if (!groups.some(g => g.name === drop.into)) throw new Error(`no group "${drop.into}" in this space`);
    return join(drop.into);
  }
  const by = drop.before ?? drop.after;
  if (!pos.has(by)) throw new Error("the tab it was dropped by is no longer in this space");
  const anchor = topOf.get(by) ?? by;
  if (anchor === drop.tab) return none;
  const after = drop.after !== undefined || anchor !== by;
  const g = groupOfTab(anchor);
  if (g < 0) return { ops: leave, place: { tab: drop.tab, [after ? "after" : "before"]: anchor } };
  const beside = groups[g].members.filter(m => tabOf.get(m) === anchor);
  return join(groups[g].name, placeBy(groups[g].members, unit, beside, after ? "after" : "before"));
}

// tab.move steps (index from 1) that turn order `from` into `to`.
export function tabMoves(from, to) {
  if ([...from].sort().join("\n") !== [...to].sort().join("\n")) {
    throw new Error(`the tab orders are not the same tabs: ${from.join(",")} / ${to.join(",")}`);
  }
  const order = [...from], moves = [];
  to.forEach((id, i) => {
    if (order[i] === id) return;
    order.splice(order.indexOf(id), 1);
    order.splice(i, 0, id);
    moves.push({ id, index: i + 1 });
  });
  return moves;
}

// env: spaceOf(address) -> space id or null (no tab), parentRunning(address), isAgent(address),
// tabMates(address) -> the sessions of its tab a group may hold, in the tab's order, address among
// them ([address] when it is not one of them). Groups hold tabs: joining or leaving takes the whole
// tab's sessions. Returns a new record; throws an Error naming what is wrong, and then nothing
// changes.
export function apply(store, op, env) {
  const next = Object.fromEntries(Object.entries(store).map(([s, gs]) => [s, gs.map(g => ({ ...g, members: [...g.members] }))]));
  const list = space => (next[space] ??= []);
  const find = (space, name) => {
    const g = list(space).find(g => g.name === name);
    if (!g) throw new Error(`no group "${name}" in this space`);
    return g;
  };
  const freeName = (space, text) => {
    const name = cleanName(text);
    if (!name) throw new Error("the group name is blank");
    if (list(space).some(g => g.name === name)) throw new Error(`this space already has a group "${name}"`);
    return name;
  };
  const check = address => {
    const space = env.spaceOf(address);
    if (space === null) throw new Error(`${address} has no tab in Herdr`);
    if (!env.isAgent(address)) throw new Error(`${address} is not an agent session the sidebar lists`);
    if (env.parentRunning(address)) throw new Error(`${address} shows under its running parent and joins no group`);
    return space;
  };
  const leave = address => { for (const gs of Object.values(next)) for (const g of gs) g.members = g.members.filter(m => m !== address); };
  const asked = op.terminals ?? [];
  const terminals = [...new Set(asked.flatMap(t => env.tabMates(t)))];
  const position = (index, size, where) => {
    if (!Number.isInteger(index) || index < 0 || index > size) throw new Error(`position ${index} is outside ${where}`);
    return index;
  };

  switch (op.op) {
    case "new": {
      const name = freeName(op.space, op.name);
      for (const t of terminals) if (check(t) !== op.space) throw new Error(`${t} is in another space`);
      const color = op.color === undefined ? autoColor(list(op.space)) : color_(op.color);
      terminals.forEach(leave);
      list(op.space).push({ name, color, members: [...terminals] });
      return next;
    }
    case "move": {
      // index: where in the group, counted after the terminals leave; none puts them last.
      for (const t of terminals) {
        if (!list(check(t)).some(g => g.name === op.group)) throw new Error(`no group "${op.group}" in this terminal's space`);
      }
      terminals.forEach(leave);
      let at = op.index;
      for (const t of terminals) {
        const members = find(env.spaceOf(t), op.group).members;
        if (at === undefined) members.push(t);
        else members.splice(position(at++, members.length, `group "${op.group}"`), 0, t);
      }
      return next;
    }
    case "order": {
      const groups = list(op.space);
      const g = find(op.space, op.name);
      position(op.index, groups.length - 1, `the space's ${groups.length} groups`);
      groups.splice(groups.indexOf(g), 1);
      groups.splice(op.index, 0, g);
      return next;
    }
    case "reorder": {
      const g = find(op.space, op.name);
      const same = Array.isArray(op.members) && op.members.length === g.members.length
        && new Set(op.members).size === op.members.length && op.members.every(m => g.members.includes(m));
      if (!same) throw new Error(`${JSON.stringify(op.members)} are not the members of group "${op.name}"`);
      g.members = [...op.members];
      return next;
    }
    case "remove": {
      const grouped = t => Object.values(next).some(gs => gs.some(g => g.members.includes(t)));
      for (const t of asked) if (!env.tabMates(t).some(grouped)) throw new Error(`${t} is in no group`);
      terminals.forEach(leave);
      return next;
    }
    case "rename": {
      const g = find(op.space, op.name);
      const to = cleanName(op.to);
      if (to !== g.name) g.name = freeName(op.space, op.to);
      return next;
    }
    case "color":
      find(op.space, op.name).color = color_(op.color);
      return next;
    case "delete":
      find(op.space, op.name);
      next[op.space] = list(op.space).filter(g => g.name !== op.name);
      return next;
    default:
      throw new Error(`unknown operation "${op.op}"`);
  }
}

function color_(text) {
  if (PRESETS.includes(text)) return text;
  const hex = parseColor(text);
  if (!hex) throw new Error(`"${text}" is not a color: give one of ${PRESETS.join(", ")} or a hex value such as #4f8cff`);
  return hex;
}
