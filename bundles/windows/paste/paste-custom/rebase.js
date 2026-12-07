// Carries every line where the person's keys.json differed from the old default (this
// mod's Ctrl+V lines and the person's own keys) onto Herdr's new default. On a key both
// sides changed, the person's line wins. Returns the text in Herdr's own format: two-space
// JSON with the default file's line endings, which re-serialises a default byte for byte.
export function rebase(base, mine, freshText) {
  const out = JSON.parse(freshText);
  for (const section of new Set([...Object.keys(base), ...Object.keys(mine)])) {
    const was = base[section] ?? {};
    const now = mine[section] ?? {};
    for (const key of new Set([...Object.keys(was), ...Object.keys(now)])) {
      if (JSON.stringify(was[key]) === JSON.stringify(now[key])) continue;
      if (Object.hasOwn(now, key)) (out[section] ??= {})[key] = now[key];
      else if (out[section]) delete out[section][key];
    }
  }
  const eol = freshText.includes("\r\n") ? "\r\n" : "\n";
  return JSON.stringify(out, null, 2).replace(/\n/g, eol) + eol;
}
