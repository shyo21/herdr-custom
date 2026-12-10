// Session groups: a group is the value of one label on its members' terminals, so it can be
// changed at any time and is gone once no terminal carries it. No Herdr imports: groups.test.mjs
// runs this file under node.

export const GROUP_LABEL = "herdr-custom.group";
// This mod's folder name, for the menus it opens over itself.
export const SELF = "sheet-side-custom";

export const groupName = terminal => terminal?.labels?.[GROUP_LABEL] || null;

// A child shows under its parent's row while the parent runs, so it joins no group until then.
export const groupable = (terminal, live) => !terminal.parent || !live.has(terminal.parent);

export function cleanName(text) {
  const name = (text ?? "").trim();
  return name || null;
}

export const labelArg = name => `${GROUP_LABEL}=${name ?? ""}`;

// One space's rows, in tab order: its groups in the order of their first member, then the rest.
export function arrange(items, groupOf) {
  const groups = new Map();
  const loose = [];
  for (const item of items) {
    const name = groupOf(item);
    if (name === null) { loose.push(item); continue; }
    if (!groups.has(name)) groups.set(name, []);
    groups.get(name).push(item);
  }
  return { groups: [...groups].map(([name, members]) => ({ name, members })), loose };
}

export function colorIndex(name, count) {
  let hash = 0;
  for (const ch of name) hash = (hash * 31 + ch.codePointAt(0)) >>> 0;
  return hash % count;
}

export function rowMenu(current, names) {
  return [
    ...names.filter(name => name !== current).map(name => ({ kind: "move", name })),
    { kind: "new" },
    ...(current === null ? [] : [{ kind: "remove" }]),
  ];
}
