# Tab bar: numbers instead of session titles (optional)

Since Herdr 0.1.16 the tab bar names a tab nobody named after its agent's
live session title, and the + menu opens agent tabs already named after the
program ("Claude Code"), which the tab bar also replaces with the session
title. Scrolling over the tab bar switches tabs. None of this has a setting:
it is code in the shipped `tabs` and `new-menu` mods, which Herdr restores
on every start. This step changes it with personal clones of the two mods.

These are preferences, so ask the person which of the three they want and
make only those:

| Change | Mod | Effect |
|---|---|---|
| Numbers | clone of `tabs` | A tab shows its name: the one the person gave it, or its position ("1", "2", ...) when nobody named it |
| Unnamed agent tabs | clone of `new-menu`, and the `tabs` clone's + button | An agent started from the + menu opens unnamed. With "Numbers" it then shows its number like any other tab; without it, the shipped tab bar shows its session title |
| No scroll switching | clone of `tabs` | Scrolling over the tab bar no longer switches tabs |

Only the window's layout uses the clones: in any other layout the shipped
behaviour comes back. The agents list in the sidebar keeps showing session
titles. The skill's rule that agents leave tabs unnamed (step "Skill" in
`HANDOFF.md`) shows numbers only with the first change.

`reference/` holds the source Mac's edited clones (Herdr 0.1.16). Clone on
this machine rather than copying them, since the shipped mods change between
versions; use them to compare your edit.

## Make the clones

1. For any of the three changes,
   `herdr-app do mod.clone '{"name":"tabs","as":"tabs-custom"}'`, and for the
   second change also
   `herdr-app do mod.clone '{"name":"new-menu","as":"new-menu-custom"}'`.
   A clone rewrites its own asset paths to the new name and records
   `cloned_from` in its `mod.json`.
2. In `mods/tabs-custom/main.js` (the app home is in `herdr-app --skill`):
   - Numbers: where each tab item gets its text (`label(c, lead)` in 0.1.16),
     use the tab's own name, `c.name`. Delete the helpers that only served the
     old label (`label`, `clean`). `TabInfo.name` in `herdr.d.ts` is the
     person's name, or the position when `named` is false.
   - No scroll switching: delete the root's `.on_scroll_wheel(...)` and the
     `wheel` method with its `this.swipe` state.
   - Unnamed agent tabs: the + button opens `new-menu-custom` instead of
     `new-menu` (`openOverlay({ mod: ... })`).
3. In `mods/new-menu-custom/main.js`: drop `name:` from the two `tab.new`
   calls that start an agent, the digit-key one and the list-click one. The
   plain Terminal row passes no name already.
4. In the `Herdr-Custom` layout from the notification step, set the tab bar
   block's mod: the block with `"id": "tabs"` gets
   `"content": {"mod": "tabs-custom"}`. If the person skipped that step,
   first `herdr-app do layout.clone '{"name":"main","as":"Herdr-Custom"}'`;
   never edit the shipped `main`, which Herdr restores on every start.
5. `herdr-app check` each clone, then `herdr-app status` (no errors) and
   `herdr-app shot` to look at the tab bar. The picture holds whatever is on
   the person's screen: it is for you to look at and goes nowhere else.
   Compare your files with `reference/`.

## Verify

- The tab bar shows numbers for unnamed tabs; a tab the person renamed shows
  that name.
- With the second change, the person opens an agent from the + menu:
  `herdr-app ls` lists its tab with a numeric `name`, and with "Numbers" the
  tab bar shows that number.
- With the third change, the person scrolls over the tab bar: the tab stays.
  Ask them to try it; never drive the pointer on their display yourself.

## After a Herdr update

The clones do not follow the shipped mods. After an update, diff the shipped
`mods/tabs/main.js` and `mods/new-menu/main.js` against what they were when
cloned (keep an unedited copy, or re-clone under a scratch name), carry over
what changed, and run `herdr-app check` again.

## Undo

Point the tab bar block back at `"tabs"`, then delete the two clone folders.
