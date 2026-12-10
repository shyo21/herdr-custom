// Session groups. The one record is Herdr's shared value STORE_KEY:
//   { <space id>: [{ name, color, members: [terminal address, ...] }, ...] }
// in display order. The sidebar's menus and agents' herdr-group requests both change it through
// apply(). No Herdr imports: groups.test.mjs runs this file under node.

export const STORE_KEY = "sheet-side-custom.groups";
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
// tab, parent } in pane order, parent being a running parent's address or null. A tab goes with its
// first session: right after its parent's tab when that runs in this space, else with its group.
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
  return { pos, top, groupOfTab, rank, below, emit, tabOf };
}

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

// env: spaceOf(address) -> space id or null (no tab), parentRunning(address), isAgent(address).
// Returns a new record; throws an Error naming what is wrong, and then nothing changes.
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
  const terminals = op.terminals ?? [];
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
      let at = op.index;
      for (const t of terminals) {
        const space = check(t);
        if (!list(space).some(g => g.name === op.group)) throw new Error(`no group "${op.group}" in this terminal's space`);
        leave(t);
        const members = find(space, op.group).members;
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
      for (const t of terminals) {
        if (!Object.values(next).some(gs => gs.some(g => g.members.includes(t)))) throw new Error(`${t} is in no group`);
        leave(t);
      }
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
