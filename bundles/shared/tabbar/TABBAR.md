# Tab bar: numbers instead of session titles

Since Herdr 0.1.19 the default `main` layout uses `sheet-tabs` for its tab
bar, which names an unnamed tab after its agent's live session title or
running program, shows a hover tooltip on the active tab, and switches tabs
when scrolling over the tab bar. None of this has a setting: it is code in
the shipped `sheet-tabs` mod, which Herdr restores on every start.

`sheet-tabs-custom/` is Herdr 0.1.21's `sheet-tabs` with this setup's three
changes, and nothing else:

| Change | Effect |
|---|---|
| Numbers | A tab shows its name: the one the person gave it, or its position ("1", "2", ...) when nobody named it. The list of hidden tabs shows the same |
| No active-tab tooltip | Hovering the active tab does not show a redundant tooltip with its number or name |
| No scroll switching | Scrolling over the tab bar does not switch tabs. It moves the strip instead, which stays where it was scrolled, and the hidden-tab counts follow it |

They are part of the setup, not choices. Everything else is Herdr 0.1.21's:
when there are more tabs than fit, the bar shows how many are hidden on each
side (`‹ 3`, `2 ›`), and clicking a count lists those tabs to pick from.

`install.sh` (macOS) or `install.ps1` (Windows) copies the folder to
`mods/sheet-tabs-custom/` in the app home and points the `Herdr-Custom`
layout's tab bar block at it. Only that layout uses it: in any other layout
the shipped behaviour comes back. The agents list in the sidebar keeps
showing session titles. The skill's rule that agents leave tabs unnamed
relies on the numbers.

The source is Herdr's own (github.com/herdrdev/herdr-app,
`defaults/mods/sheet-tabs/` at tag `v0.1.21`), under the Apache License 2.0
in `LICENSE-APACHE`; `main.js` names its changes at the top. The other files
are Herdr's unchanged.

## Verify

With the person, in a space with several tabs:

- Unnamed tabs show numbers; a tab the person renamed shows that name.
- Hovering the active tab shows no tooltip.
- An agent opened from the `+` menu shows up as a numbered tab.
- Scrolling over the tab bar, with more tabs than fit, moves the strip and
  leaves the active tab as it is; the counts at the edges follow without
  flickering.
- With more tabs than fit, a count appears at the edge; clicking it lists
  the hidden tabs by number or name, and picking one shows it.

Ask the person to try the pointer checks; never drive the pointer on their
display yourself.

## After a Herdr update

The installed copy does not follow the shipped mod. It keeps working as it
is until a new copy of this folder carries Herdr's changes; do not edit it
to follow Herdr.

## Undo

Point the `Herdr-Custom` layout's block with `"id": "tabs"` back at
`"sheet-tabs"`, then delete `mods/sheet-tabs-custom/`.
