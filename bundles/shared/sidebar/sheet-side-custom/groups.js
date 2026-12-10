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

export const groupOf = (groups, address) => groups.find(g => g.members.includes(address))?.name ?? null;

export const moveTargets = (groups, current) => groups.map(g => g.name).filter(name => name !== current);

// One space's rows in tab order, split by the space's groups (in their order, empty ones too).
export function arrange(items, groups, addressOf) {
  const shown = groups.map(g => ({ name: g.name, color: g.color, members: [] }));
  const loose = [];
  for (const item of items) {
    const i = groups.findIndex(g => g.members.includes(addressOf(item)));
    if (i < 0) loose.push(item);
    else shown[i].members.push(item);
  }
  return { groups: shown, loose };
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
      for (const t of terminals) {
        const space = check(t);
        if (!list(space).some(g => g.name === op.group)) throw new Error(`no group "${op.group}" in this terminal's space`);
        leave(t);
        find(space, op.group).members.push(t);
      }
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
    case "ungroup":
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
