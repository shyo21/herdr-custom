# Tab bar: numbers instead of session titles

Since Herdr 0.1.19 the default `main` layout uses `sheet-tabs` for its tab
bar, which names an unnamed tab after its agent's live session title or
running program, shows a hover tooltip on the active tab, and switches tabs
when scrolling over the tab bar. None of this has a setting: it is code in
the shipped `sheet-tabs` mod, which Herdr restores on every start. The
shipped `+` menu (`new-menu`) opens agent tabs unnamed since 0.1.19, so it
no longer needs a clone. This step changes the tab bar with one personal
clone, `sheet-tabs-custom`.

Make all three changes; they are part of the setup this folder installs:

| Change | Mod | Effect |
|---|---|---|
| Numbers | clone of `sheet-tabs` | A tab shows its name: the one the person gave it, or its position ("1", "2", ...) when nobody named it |
| No active-tab tooltip | clone of `sheet-tabs` | Hovering the active tab does not show a redundant tooltip with its number or name |
| No scroll switching | clone of `sheet-tabs` | Scrolling over the tab bar no longer switches tabs |

Only the window's layout uses the clone: in any other layout the shipped
behaviour comes back. The agents list in the sidebar keeps showing session
titles. The skill's rule that agents leave tabs unnamed (the "Skill" step
in `HANDOFF.md`) relies on the first change to show numbers.

`reference/sheet-tabs-custom/` holds the source Mac's edited clone (Herdr
0.1.19). Clone on this machine rather than copying it, since `sheet-tabs`
ships helper files (`sidebar.js`, `foot-*.svg`, `preview.svg`) and changes
between versions; use `reference/` to compare your edit.

## Make the clone

1. `herdr-app do mod.clone '{"name":"sheet-tabs","as":"sheet-tabs-custom"}'`.
   A clone copies `sheet-tabs` (including `sidebar.js` and its SVGs), rewrites
   its own `mods/sheet-tabs/` asset paths to `mods/sheet-tabs-custom/`, and
   records `cloned_from` in its `mod.json`.
2. In `mods/sheet-tabs-custom/main.js` (the app home is in `herdr-app --skill`):
   - Numbers: where each tab item gets its text (`label(c, lead)` in 0.1.19),
     use the tab's own name, `c.name`. Delete the helpers that only served the
     old label (`label`, `clean`). `TabInfo.name` in `herdr.d.ts` is the
     person's name, or the position when `named` is false.
   - No active-tab tooltip: drop `.tooltip(name)` on the active tab while
     keeping its `max_w(...)` call intact.
   - No scroll switching: delete the root's `.on_scroll_wheel(...)` and the
     `wheel` method with its `this.swipe` state.
   - Leave the `+` button pointing at the shipped `new-menu` (since 0.1.19 it
     already opens agent tabs unnamed) and window icons pointing at
     `mods/tabs/win-*.svg`.
3. In the `Herdr-Custom` layout from the notification step, set the tab bar
   block's mod: the block with `"id": "tabs"` gets
   `"content": {"mod": "sheet-tabs-custom"}`. If the person skipped that step,
   first `herdr-app do layout.clone '{"name":"main","as":"Herdr-Custom"}'`;
   never edit the shipped `main`, which Herdr restores on every start.
4. `herdr-app check` the clone, then `herdr-app status` (no errors) and
   `herdr-app shot` to look at the tab bar. The picture holds whatever is on
   the person's screen: it is for you to look at and goes nowhere else.
   Compare your `main.js` and `mod.json` with `reference/sheet-tabs-custom/`.

## Verify

- The tab bar shows numbers for unnamed tabs; a tab the person renamed shows
  that name.
- Hovering the active tab shows no tooltip.
- The person opens an agent from the `+` menu: `herdr-app ls` lists its tab
  with a numeric `name`, and the tab bar shows that number.
- The person scrolls over the tab bar: the tab stays.
  Ask them to try it; never drive the pointer on their display yourself.

## After a Herdr update

The clone does not follow the shipped mod. After an update, diff the shipped
`mods/sheet-tabs/main.js` (and `sidebar.js`) against what it was when cloned
(keep an unedited copy, or re-clone under a scratch name), carry over what
changed, and run `herdr-app check` again.

## Undo

Point the tab bar block back at `"sheet-tabs"`, then delete
`mods/sheet-tabs-custom/`.
