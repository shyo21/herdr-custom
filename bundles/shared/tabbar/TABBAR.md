# Tab bar: numbers instead of session titles, and session groups

Since Herdr 0.1.19 the default `main` layout uses `sheet-tabs` for its tab
bar, which names an unnamed tab after its agent's live session title or
running program, shows a hover tooltip on the active tab, and switches tabs
when scrolling over the tab bar. None of this has a setting: it is code in
the shipped `sheet-tabs` mod, which Herdr restores on every start.

`sheet-tabs-custom/` is Herdr 0.1.21's `sheet-tabs` with this setup's four
changes, and nothing else:

| Change | Effect |
|---|---|
| Numbers | A tab shows its name: the one the person gave it, or its position ("1", "2", ...) when nobody named it. The list of hidden tabs shows the same |
| No active-tab tooltip | Hovering the active tab does not show a redundant tooltip with its number or name |
| No scroll switching | Scrolling over the tab bar does not switch tabs. It moves the strip instead, which stays where it was scrolled, and the hidden-tab counts follow it |
| Session groups | The sidebar's groups (`sidebar/SIDEBAR.md`) show here: a line in the group's color along the top of its tabs; a group without tabs as a short stub of that line where its tabs would sit; a dot in the group's color beside a grouped tab in the hidden-tab list. Group names show only in the sidebar, nowhere in the tab bar, not even on hover. Dragging a tab (a press that moves a few pixels; a plain click still selects) dims it and shows a line where it lands, before the tab under the pointer in its left half and after it in its right half, in the color of the group it lands in. Dropped among a group's tabs it joins that group there, among the other tabs it leaves its group and stays there, on a stub it joins that group, and right of the last tab (the `+` button and the empty bar after it) it leaves its group and goes last. A tab without an agent moves only among the tabs in no group, and a tab under a running parent's does not drag. Pressing a group's line and dragging moves the whole group (a stub drags the same way): before or after another group by the pointer's half of that group's tabs, or after all groups when dropped among the other tabs; a press on the line that does not move selects the tab under it. A drop that changes no group (a tab in no group moved among the others) moves the tab right here, as before; the sidebar carries out the others, and a drop it refuses changes nothing and says why in a notification. The tab's right-click menu stays Herdr's |

They are part of the setup, not choices. The fourth needs the
`sheet-side-custom` sidebar of the same layout, which keeps the groups: the
tab bar only shows them and asks it to carry out drops, through two shared
values `sidebar/SIDEBAR.md` "The record" describes. Everything else is Herdr 0.1.21's:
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

In a space with at least two groups, an empty group and some tabs in no
group, the sidebar sorted "Grouped by space":

- Each group's tabs carry a line in its color along their top, the empty
  group a short stub of its line with no name; the hidden-tab list shows
  the same colors as dots. No group name shows in the tab bar, also while
  the pointer rests on a line or a stub.
- Drag a tab: it dims, and a line follows the pointer, before or after the
  tab under it by the half it is in, in the color of the group it would
  land in. Drop it among another group's tabs, on the boundary between two
  groups from either side, among the tabs in no group, on the stub, and
  right of the last tab. Each time the tab lands as the line showed, the
  sidebar shows the same groups and order at once, and nothing jumps back
  a second later. A plain click still selects a tab.
- Drag a tab with no agent (a plain shell) toward a group's tabs: no line
  shows there, and dropped there it stays where it was.
- Press a group's line and drag: the whole group dims, and dropped before or
  after another group, or among the tabs in no group, it moves there in the
  bar and in the sidebar. A press on the line that does not move selects
  that tab.

Ask the person to try the pointer checks; never drive the pointer on their
display yourself.

## After a Herdr update

The installed copy does not follow the shipped mod. It keeps working as it
is until a new copy of this folder carries Herdr's changes; do not edit it
to follow Herdr.

## Undo

Point the `Herdr-Custom` layout's block with `"id": "tabs"` back at
`"sheet-tabs"`, then delete `mods/sheet-tabs-custom/`. Herdr's own tab bar
shows no groups, and the sidebar still keeps its tabs in the groups' order.
