# Sidebar: session groups

Herdr's `main` layout uses `sheet-side` for its sidebar. Its agents list
shows each agent session once, grouped by space or sorted by priority; the
only nesting is an `hc run` child under its running parent, fixed when the
child starts.

`sheet-side-custom/` is Herdr 0.1.21's `sheet-side` with one addition:
groups the person can change at any time.

| Change | Effect |
|---|---|
| Groups | In the agents list sorted "Grouped by space", sessions whose terminals carry the same `herdr-custom.group` label sit under a header inside their space: groups first, in the order of their first tab, members in tab order, and the other sessions after them under "Ungrouped". A space without groups looks as before. Clicking a header folds the group; a folded header shows the most urgent state among its sessions, as a folded space does. Agent navigation (`agent.next`, `agent.prev`) follows the same order. The "Priority" sort and the folded rail are unchanged |
| Session menu | Right-clicking a session in a space offers Move to *group* for each of the space's other groups, New group… (asks a name) and, for a grouped session, Remove from group |
| Group menu | Right-clicking a group header offers Rename… and Ungroup |
| Children | A terminal whose parent is running stays under its parent's row, offers no menu and joins no group; once the parent has ended it is an ordinary session |

A group is only the label. It lives in one space (the same name in two
spaces is two groups), changing it restarts nothing and moves no tab, it
stays across an app restart and a reboot like every terminal label, and it
is gone once its last session leaves. A label write that fails shows its
error, in a notification or in the name dialog. The `herdr` skill tells
agents when to propose a group and how to set one
(`hc label <t> 'herdr-custom.group=<name>'`).

`install.sh` (macOS) or `install.ps1` (Windows) copies the folder to
`mods/sheet-side-custom/` in the app home, in its tabbar step, and the
`Herdr-Custom` layout points its four sidebar blocks at it. Only that layout
uses it: in any other layout the shipped sidebar comes back, without groups.

The source is Herdr's own (github.com/herdrdev/herdr-app,
`defaults/mods/sheet-side/` at tag `v0.1.21`), under the Apache License 2.0
in `LICENSE-APACHE`; `main.js` names its changes at the top. `groups.js` is
new and holds the group rules, which `groups.test.mjs` beside this file
tests (`node --test sidebar/groups.test.mjs`). `agents.js`, `menus.js`,
`main.js` and `mod.json` carry the changes; `sidebar.js` and `spaces.js` are
Herdr's unchanged.

## Verify

With the person, in a space with several agent tabs and the agents list
sorted "Grouped by space":

- Right-click a session, New group…, a name: the session moves under a
  header with that name, above the other sessions, which now sit under
  "Ungrouped". Its tab keeps its place and number.
- Right-click another session: Move to *that group* puts it under the same
  header, in tab order.
- Click the header: the group folds and shows its count; with a member
  working, the folded header shows it.
- Right-click the header: Rename… changes the name for every member;
  Ungroup puts them back among the others, and the header and "Ungrouped"
  disappear.
- Remove from group on the last member makes the group disappear.

Ask the person to try the pointer checks; never drive the pointer on their
display yourself.

## After a Herdr update

The installed copy does not follow the shipped mod. It keeps working as it
is until a new copy of this folder carries Herdr's changes; do not edit it
to follow Herdr.

## Undo

Point the `Herdr-Custom` layout's four blocks with
`"mod": "sheet-side-custom"` back at `"sheet-side"`, then delete
`mods/sheet-side-custom/`. The group labels stay on the terminals and do
nothing; `hc label <t> 'herdr-custom.group='` removes one.
