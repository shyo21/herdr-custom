# Sidebar: session groups

Herdr's `main` layout uses `sheet-side` for its sidebar. Its agents list
shows each agent session once, grouped by space or sorted by priority; the
only nesting is an `hc run` child under its running parent, fixed when the
child starts.

`sheet-side-custom/` is Herdr 0.1.21's `sheet-side` with one addition:
groups the person and agents can change at any time, here or in the tab bar
(`tabbar/TABBAR.md`), which shows them too.

| Change | Effect |
|---|---|
| Groups | In the agents list sorted "Grouped by space", a space's groups come first, in their order (a new one goes last), each under a header with its color, name and session count; their sessions are indented under it in the group's order. The other sessions follow, unindented, in tab order. A space without groups looks as before. Clicking a header folds the group; a folded header shows the most urgent state among its sessions, as a folded space does. Agent navigation (`agent.next`, `agent.prev`) follows the same order. The "Priority" sort and the folded rail show no groups |
| Groups of tabs | A group holds whole tabs: the agent sessions of one tab (panes split in it) are always in the same group, or all in none, and sit next to each other, one row each, joined by a thin line on their left. Moving one of them anywhere (menu, drag, tab bar, `herdr-group`) moves all of them: dragging one dims them all, and they land before or after another tab's rows, never between them. An agent started in a grouped tab joins its group at once. Sessions of one tab found in different groups are gathered into the group of the tab's first agent, and a notification names each one that left another group |
| Session menu | Right-clicking a session: Move to group › (hovering it opens a panel at the menu's right with the space's other groups, empty ones too; absent when there is none), New group… (asks a name), a divider, and Remove from group for a grouped session |
| Group menu | Right-clicking a group header: Rename…, Color › (hovering it opens a panel at the right with the six space colors and Custom…, a dialog with a saturation and brightness square, a hue bar and a hex field), a divider, and Delete group |
| Drag and drop | In the list sorted "Grouped by space", not in the rail or "Priority": a press that moves a few pixels drags the session or group header under it; a plain click still focuses or folds. The dragged row dims and a line shows where it lands: above a session when the pointer is in that row's upper half, below it in the lower half. A session dropped on a header joins that group at its end; between a group's sessions, it goes there; between the other sessions, it leaves its group and its tab goes there; in a space whose sessions are all in groups, a thin place below the last group takes it out of its group and puts its tab last. A dragged header lands before another group when the pointer is in the upper half of that group (its header and sessions together), after it in the lower half; dropped among the other sessions, it goes after all groups. A drop in another space does nothing |
| Tab bar | The tab bar follows the list in every space and under either sort: a group's tabs sit together, groups first in their order, each in its sessions' order, then the other tabs (tabs without an agent included) in their own order. A tab goes with its first agent, and a tab under a running parent sits right after the parent's. So joining or leaving a group, or dragging, renumbers tabs. The tab bar shows the groups, and a drag there changes them as a drag here does (`tabbar/TABBAR.md`); this list carries the drop out and shows it. A tab moved any other way (a new tab opened between a group's tabs, an agent's `tab.move`) is put back at once, except a reorder among one group's own tabs, which becomes the group's order. Tabs that do not move within 3 seconds are reported in a notification |
| Children | A terminal whose parent is running stays under its parent's row, offers no menu, does not drag and joins no group; once the parent has ended it is an ordinary session |

## The record

One shared Herdr value, `sheet-side-custom.groups` in the app home's
`shared.json`, holds every space's groups in order:
`{ "<space id>": [{ "name", "color", "members": ["<terminal>", ...] }] }`.
A color is a theme token (`ansi1` to `ansi6`, the space colors) or a hex
value. Only the sidebar writes it, through one set of rules (`groups.js`):

- A name is unique in its space and never blank; the same name in two spaces
  is two groups.
- A new group goes below the space's others and gets the first space color
  no other group there uses; past the six, a new color unlike the others. A
  color chosen by hand may repeat another group's.
- A session is in at most one group. Joining by menu or `herdr-group` puts
  it last in the group. Removing or moving every session leaves the group in
  place, empty; only Delete group deletes it.
- Rename keeps a group's color and place.
- A group holds whole tabs: joining, moving and leaving take every agent
  session of the tab, in the tab's order.
- Closing a space drops its groups from the record; another machine's
  groups stay while that machine is away.

A change the rules refuse changes nothing and says why, in the dialog or in a
notification. A record that is not of this shape shows "Groups not shown"
with the reason at the top of the agents list, and the tab bar shows no
groups.

Two more shared values connect the tab bar, which cannot load this mod's
code: the agents list writes `sheet-side-custom.tabs`, what the tab bar shows
of each space (its groups, and each tab's group and kind), whenever that
changes; the tab bar queues each drop the person makes there that changes a
group in `sheet-side-custom.drops`, and the agents list carries it out through
the same rules on its next render, or says in a notification why not. A drop
among the tabs in no group the tab bar makes itself. The tab bar
reports a drop nobody took within 3 seconds.

## herdr-group

Agents change groups with `herdr-group` (`herdr-group.py` on macOS,
`herdr-group.ps1` on Windows, installed into `mods/sheet-side-custom/`). It
writes a request into `<app home>/groups/requests/`, which the sidebar's
agents list watches; the sidebar applies it with the same rules and writes
the answer, the space as it now is, into `<app home>/groups/results/`. The
command prints that answer as JSON and removes both files, or exits 1 with
the reason. After a change the sidebar answers once the tabs have moved into
the groups' order, so the tab numbers it prints are the new ones. With no
answer in 10 seconds (Herdr closed, another layout, or the sidebar hidden) it
fails and says so. `--help` lists the commands; the
`herdr` skill says when agents use them. Its tests, `herdr-group.test.py`
and `herdr-group.test.ps1`, run it against a stand-in for the sidebar.

`install.sh` (macOS) or `install.ps1` (Windows) makes the two folders, copies
`sheet-side-custom/` and the command to `mods/sheet-side-custom/` in the app
home in its tabbar step, and the `Herdr-Custom` layout points its four
sidebar blocks at it. Only that layout uses it: in any other layout the
shipped sidebar comes back, without groups, and the command gets no answer.

The source is Herdr's own (github.com/herdrdev/herdr-app,
`defaults/mods/sheet-side/` at tag `v0.1.21`), under the Apache License 2.0
in `LICENSE-APACHE`; `main.js` names its changes at the top. `groups.js`
(the rules, the tab order, what the tab bar shows and what its drops ask
for), `live.js` (the record, keeping the tab bar in order, its drops, and the
requests) and `groupmenus.js` (the menus, panels and dialogs) are new. Beside this file, `groups.test.mjs` tests the rules and
`live.test.mjs` the tab keeping against a stand-in for Herdr
(`node --test sidebar/groups.test.mjs sidebar/live.test.mjs`). `agents.js`,
`main.js` and `mod.json` carry the other changes; `menus.js`, `sidebar.js`
and `spaces.js` are Herdr's unchanged.

## Verify

With the person, in a space with several agent tabs and the agents list
sorted "Grouped by space":

- Right-click a session, New group…, a name: the session moves under a
  header with that name and a color of its own, below any other group, and
  its tab moves after the other groups' tabs.
- Right-click another session and rest the pointer on Move to group ›,
  without clicking: a small panel opens at the menu's right with the other
  groups; moving to New group… closes it. Picking a group puts the session
  last in it, and its tab follows.
- Remove from group on a group's last session: the header stays, empty,
  with count 0, and the tab goes first among the other tabs.
- Right-click a header and rest on Color ›: a panel with the six colors and
  Custom… opens at the right. Custom… opens a picker: dragging in the
  square and along the bar changes the hex field and the preview, and a
  typed value such as `#4f8cff` moves the markers. Rename… keeps the
  group's color and place; a name the space already has is refused in the
  dialog. Delete group deletes the group at once, whatever its size, and
  its sessions stay open.
- Drag a session onto a header, to a group's first and last places from
  above and from below, and between the other sessions; drag a header above
  and below another group. Each time the list and the tab bar show the same
  order, nothing else in the list moves while dragging, and a plain click
  on a row still focuses it.
- The tab bar checks in `tabbar/TABBAR.md` "Verify": each drop there shows
  here the same way.
- Split a grouped tab and start a second agent in the new pane: it joins the
  group under the first, a line joins their two rows, and moving either of
  them moves both.
- Click a header: the group folds and shows its count; with a session
  working, the folded header shows it.
- An agent's `herdr-group list` prints the same groups and tab numbers.

Ask the person to try the pointer checks; never drive the pointer on their
display yourself.

## After a Herdr update

The installed copy does not follow the shipped mod. It keeps working as it
is until a new copy of this folder carries Herdr's changes; do not edit it
to follow Herdr.

## Undo

Point the `Herdr-Custom` layout's four blocks with
`"mod": "sheet-side-custom"` back at `"sheet-side"`, then delete
`mods/sheet-side-custom/` and `groups/` in the app home. Undo the tab bar too
(`tabbar/TABBAR.md` "Undo"): without this mod it keeps showing the groups it
was last told, and its drops go unanswered. The record and the two values
stay in `shared.json` and do nothing.
