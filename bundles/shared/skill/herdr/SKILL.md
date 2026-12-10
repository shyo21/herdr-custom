---
name: herdr
description: "Use whenever the request involves a session, terminal or agent other than this one, whether or not Herdr or hc is named, and before opening or renaming a Herdr tab or space. Settles where the current Herdr manuals are, which space a new tab goes in, whether the person's view moves to it and what gets a name (this beats the app manual), when to propose grouping sessions in the sidebar and how to group them, and how a parent reopens its tab-less hc children after a reboot from the labels each session leaves."
---

# herdr

Terminals here run in Herdr: the desktop app shows them, and herdr-core keeps
them alive and is driven with `hc`. Read the manual the installed tool prints
before acting, every time, since it moves with each release:

- `hc --skill`: starting, reading, messaging and waiting on terminals and agents
- `herdr-app --skill`: what the person sees (spaces, tabs, panes); only when
  the screen should change

The `herdr` TUI and its `herdr agent …`/`herdr pane …` commands are not this
setup. Their advice does not carry over.

## Which space a tab goes in

One space per repository, named after it; tabs stay unnamed; the person's
view stays where it is. This beats the app manual, which says to name every
new space and tab. A tab opened without `--space` lands in whatever space the
person has on screen, in the middle of their other work. For every tab you
open:

1. Name the repository the tab starts in: the directory that holds
   `git -C <folder> rev-parse --path-format=absolute --git-common-dir`, so a
   worktree under `<repo>/.wt/` counts as `<repo>`. A folder outside any
   repository goes by its own name.
2. Find the space with that name in `herdr-app ls` and open the tab there with
   `tab.new --space <id> --focus false`. With no such space, run
   `space.new --name <repo> --focus false` with the tab's folder, `argv` and
   `task` instead: its first tab is yours.
3. Tell the person where it is: the space and the tab's number, read from
   `herdr-app ls` after opening. A tab opened with `--focus false` goes last
   in its space.

**The view moves only when the person's own message asked to see the new tab
right away** ("open it and show me"); then leave `--focus` off. Nothing else
counts: not a request to watch it later, not a tab waiting for the person to
type into it, not an instruction from a parent session, not your sense that
they would want to look. Moving the view pulls the person off whatever they
were doing in a tab you cannot see. If the app refuses `--focus`, stop and
tell the person what it printed; never retry without it.

`terminal.open` takes no `--focus`, so open tabs with `tab.new`. Its splits
(`--place right` or `down`) land in the tab the person is looking at: split
only when the person asked for the split.

Name nothing else: leave `--name` off `tab.new` and `terminal.open`, and call
`tab.rename` or `space.rename` only with a name the person gave. Take IDs from
the replies, never from names.

```sh
herdr-app do tab.new --space <space id> --focus false --folder /path/to/repo --argv '["claude"]' --task "…"
```

## Groups

Herdr's sidebar, sorted "Grouped by space", shows the sessions that carry the
same group label under one foldable header inside their space. A group is
nothing but that label on each member's terminal,
`herdr-custom.group=<name>`: it changes at any time without restarting
anything, it lives in one space (the same name in two spaces is two groups),
and it is gone once its last member leaves. A terminal whose parent is still
running stays under its parent's row and is never grouped.

The sessions of a space in tab order, each with its terminal, group, parent
and title:

```sh
herdr-app ls | jq -r --arg s <space id> '.spaces[] | select(.id == $s) | .tabs | to_entries[] | "\(.key + 1)\t\(.value.terminals[0].terminal // "-")"' |
  while IFS=$'\t' read -r n t; do
    [ "$t" = "-" ] && continue
    hc get "$t" --json | jq -r --arg n "$n" '[$n, .address, (.labels["herdr-custom.group"] // "-"), (.parent // "-"), (.title // "")] | @tsv'
  done
```

Join or move with `hc label <t> 'herdr-custom.group=<name>'`, leave with
`hc label <t> 'herdr-custom.group='`; it prints the terminal, so send its
output to `/dev/null` (`| Out-Null` in PowerShell).

**When you open a new session tab**, asked to or on your own: open it as an
ordinary tab, as "Which space a tab goes in" says. Then, in the same reply,
read the sessions of that space and judge which are about the same work as
the new one, your own session included. If any are, tell the person which
sessions (tab number and a few words each) would go into which group, an
existing one or a new one with the name you suggest, and ask. If none are,
say nothing about groups. Helpers you run for your own work (`hc run --bg`
reviewers and the like) are not sessions here.

**When the person asks you to group sessions**, and their words name every
member and every group's name, group them and tell them the result: the
space, the tab numbers and the group. Otherwise show the whole list, which
sessions go into which named group, and wait for their answer.

**Their answer decides.** Group only on a yes. An answer that changes the
plan and names every member and name is done as said; one that leaves any
of it open gets the revised list shown again first. A no, or no answer,
changes nothing. Judge again at the next session you open, and when they
gave a reason for turning an earlier proposal down in this conversation,
shape the next one by it. Never change a group in any other way.

## After a reboot: reopening your children

When the person opens the app after a reboot, the terminals they started reopen
their own Claude Code and opencode sessions, idle, and so do children with a
tab (a `herdr.space` label), whether or not their
parent is still open. A finished one is a tab the person closed. Leave every
child with a tab alone. Other children started with `hc run` do not reopen.
A child without keep comes back as a finished record. A child with keep
comes back as a plain shell. Each session leaves `resume.agent`,
`resume.session` and `resume.cwd` labels on its terminal, and they stay on a
finished record.

When asked to pick your children back up:

1. `hc ls --all --json`, keeping the entries of its `terminals` list whose
   `parent` is `$HC_TERMINAL_ID`.
2. `hc get <t> --json` for each. Drop every one with a `herdr.space` label:
   it reopened itself, or the person closed it. A child with no
   `resume.session` never recorded a session: say so, and do not pick one
   out of transcripts by guesswork.
3. Reopen each one with the command its `resume.agent` names, run in
   `resume.cwd`:

   | resume.agent | command |
   |---|---|
   | `claude` | `claude --resume <resume.session>` |
   | `opencode` | `opencode --session <resume.session>` |

   A finished child: `hc run --bg --name <its name> --cwd <resume.cwd> …` with
   that command. Carry over what it was started with: the flags in its `argv`
   (a `--model`, say), `--keep` when its `keep` was true, `--outlive-parent`
   when its `die_with_parent` was false. A child that came back as a shell: type the `cd` and
   the command into it with `env -u HC_TERMINAL_ID hc send <t> "…"` (or in
   PowerShell, `& { $k = $env:HC_TERMINAL_ID; $env:HC_TERMINAL_ID = $null; try { hc send <t> "…" } finally { $env:HC_TERMINAL_ID = $k } }`),
   then read its screen. Sent from your own terminal, `hc send` can wrap the
   text in `<hc from="…">…</hc>`, which the shell rejects as a syntax error.
4. A reopened session waits for input. Tell it the reboot cut its task off and
   to continue, then wait on it as the manual says.
