---
name: herdr
description: "Use whenever the request involves a session, terminal or agent other than this one, whether or not Herdr or hc is named, and before opening or renaming a Herdr tab or space. Settles where the current Herdr manuals are, which space a new tab goes in, whether the person's view moves to it and what gets a name (this beats the app manual), when and how to open a sub-session (a child with its own tab that outlives you), and how a parent reopens its tab-less hc children after a reboot from the labels each session leaves."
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

A sub-session is opened another way: see "Sub-sessions".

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

## Sub-sessions

A sub-session is a session you open as your child for work the person will
do in it like in any tab: it gets its own tab, outlives you, and reopens its
own conversation after a reboot. While you run, Herdr's sidebar shows it
under you.

**When.** Open one only when the person's request means a session that
belongs to this one, in any wording or language ("open it as a
sub-session", "make it a child of this session"). When they ask for the
work in another session without saying so, and that work split off from
what this session is doing, ask once whether it should be a sub-session and
do what they answer. Anything else, and a no, gets an independent tab as in
"Which space a tab goes in". Never make one unasked. Helpers you start for
your own work (`hc run --bg` reviewers and the like) are not sub-sessions.

**Where.** The space of the repository the work starts in, found as in
"Which space a tab goes in". With no such space, make it with
`space.new --name <repo> --focus false --folder <folder>` and no program;
once the sub-session's tab is there, close that space's first tab, the
plain shell `space.new` opened, with `tab.close --id <its tab id>`.

**Open it** with the block below, run whole, with `<space id>`, `<folder>`
and the task filled in. It first checks that you are in a tab of the window
(your terminal carries a `herdr.space` label) and stops otherwise: then tell
the person, and open nothing. The task goes in through a quoted here-document
or here-string, written as is, so no quote, `$` or backtick in it is read by
your shell. The child starts in the shape the app gives its agent tabs, so
the person's shell setup (accounts, tool paths) is loaded and the tab stays
as a shell when the agent quits. No `--name`; `--no-notify` keeps its stops
and exit out of your input.

```sh
[ -n "${HC_TERMINAL_ID:-}" ] && hc get "$HC_TERMINAL_ID" --json | jq -e '.labels["herdr.space"]' > /dev/null \
  || { echo "STOP: this session is not in a Herdr tab"; exit 1; }
IFS= read -r -d '' task << 'TASK_END' || true
<task>
TASK_END
task=${task%$'\n'}
case $(basename "$SHELL") in
  fish) shape='command $argv[2..]; exec $argv[1] -li' ;;
  *) shape='"$@"; exec "$0" -li' ;;
esac
hc run --bg --keep --outlive-parent --no-notify --parent "$HC_TERMINAL_ID" \
  --label herdr.space=<space id> --cwd <folder> -- "$SHELL" -lic "$shape" "$SHELL" claude "$task"
```

```powershell
if (-not $env:HC_TERMINAL_ID -or -not (hc get $env:HC_TERMINAL_ID --json | ConvertFrom-Json).labels.'herdr.space') {
    throw 'STOP: this session is not in a Herdr tab'
}
$task = @'
<task>
'@
$quoted = [Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($task)
$enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes("& 'claude' '$quoted'"))
hc run --bg --keep --outlive-parent --no-notify --parent $env:HC_TERMINAL_ID `
    --label herdr.space=<space id> --cwd <folder> -- pwsh.exe -NoExit -EncodedCommand $enc
```

`claude "$task"` starts Claude Code with the task as its first message.
Another agent takes the same place with its own way of taking a first
message (its `--help` says how).

**Place its tab.** Herdr gives the terminal a tab a moment after `hc run`
returns: read `herdr-app ls` until the address `hc run` printed shows in a
tab, for up to 10 seconds, and stop and tell the person if it does not. In
your own space (your terminal's `herdr.space` label), move it behind you and
your earlier sub-sessions:
`herdr-app do tab.move --id <its tab id> --index <n>`, where `n` is one more
than the highest position (counting from 1 in `herdr-app ls` order) among
your own tab and the tabs in that space holding your other children (the
entries of `hc ls --json`'s `terminals` list whose `parent` is your
address). In another space it stays last. Then tell the person the space
and the tab's number, read from `herdr-app ls` after the move.

**Reports.** It sends you nothing. Only when the person asked for its result
to come back to you, end the task with "Report with
`hc send <your address>` when done or stuck."

If any step fails, stop and tell the person what it printed. Never fall back
to an independent tab.

## After a reboot: reopening your children

When the person opens the app after a reboot, the terminals they started reopen
their own Claude Code and opencode sessions, idle, and so do children with a
tab (a `herdr.space` label, such as sub-sessions), whether or not their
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
