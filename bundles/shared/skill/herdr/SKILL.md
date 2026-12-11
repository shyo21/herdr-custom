---
name: herdr
description: "Use whenever the request involves a session, terminal or agent other than this one, whether or not Herdr or hc is named, and before opening or renaming a Herdr tab or space. Settles where the current Herdr manuals are, which terminal is your own when your harness runs commands elsewhere (opencode, Codex), which space a new tab goes in, whether the person's view moves to it and what gets a name (this beats the app manual), when to propose grouping sessions in the sidebar and how to group them, and how a parent reopens its tab-less hc children after a reboot from the labels each session leaves."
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

## Your own terminal

`$HC_TERMINAL_ID` names the terminal your commands run in, and that is not
always yours: opencode runs them in its server, and Codex in its shared
app-server, each started from some other terminal. Find yours before
anything that uses it: `hc run` makes it the parent, `hc send` signs with it
and the answer comes back to it, children are listed by `parent`, and
`herdr-group` without `--space` takes its space.

1. Your session ID: Claude Code `$CLAUDE_CODE_SESSION_ID`, opencode
   `$OPENCODE_SESSION_ID`, agy the `rootConversationId` in the JSON of
   `$ANTIGRAVITY_SOURCE_METADATA`. Codex: step 4.
2. Auto-resume records each session on the terminal it runs in:
   `hc ls --all --json --label resume.session=<ID>`. A live terminal there is
   yours; with two (the same conversation open twice), the one that is
   `$HC_TERMINAL_ID`, else ask the person. Set `HC_TERMINAL_ID=<it>` on every
   `hc` and `herdr-group` command (PowerShell: `$env:HC_TERMINAL_ID = '<it>'`
   first).
3. None found: Claude Code and agy run your commands in your own terminal, so
   `$HC_TERMINAL_ID` is yours. In opencode, a sub-agent's session is not
   recorded: `opencode session export <ID>` prints its `info.parentID`; look
   that up the same way, up to the root. Still none: you cannot tell your
   terminal. Say so, and start no child and send nothing that expects an
   answer.
4. Codex records nothing. When `codex app-server` is among your command's
   parent processes, Codex runs it in its shared server and
   `$HC_TERMINAL_ID` belongs to whichever terminal started that server:

   ```sh
   p=$$; while [ "$p" -gt 1 ]; do [ "$(basename "$(ps -o comm= -p "$p")")" = codex ] && ps -o args= -p "$p" | grep -q ' app-server' && echo shared; p=$(ps -o ppid= -p "$p" | tr -d ' '); done
   ```

   ```powershell
   $p = $PID; while ($p) { $w = Get-CimInstance Win32_Process -Filter "ProcessId=$p"; if (-not $w) { break }; if ($w.Name -eq 'codex.exe' -and $w.CommandLine -match ' app-server') { 'shared'; break }; $p = $w.ParentProcessId }
   ```

   Both match only a process named codex: your own shell's command line
   holds the words too.

   Shared: do not `hc run` or `hc send`. Tell the person why, and that
   starting Codex in this tab with `codex --no-daemon` (`codex resume
   --no-daemon <thread>` to keep this conversation) gives Herdr its
   terminal. Reading terminals and opening tabs need no terminal of yours and
   go on. Not shared: `$HC_TERMINAL_ID` is yours.

In Codex, the default sandbox blocks `hc` ("cannot open core start lock:
Operation not permitted") and `herdr-app` ("Operation not permitted"), since
both reach a socket. In a folder Codex trusts it asks the person to run them
outside the sandbox: ask for that up front. In one it does not trust it
cannot ask: tell the person why the command failed and that `/permissions`
in Codex lets it run.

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

Herdr's sidebar, sorted "Grouped by space", shows a space's session groups
first, each under a foldable header with its color, and the other sessions
after them. The sidebar keeps the groups, their order, colors and members.
Change them only with `herdr-group`, which asks the sidebar and prints the
space as it now is (JSON), or exits 1 with the sidebar's reason:

```sh
python3 ~/.config/herdr-app/mods/sheet-side-custom/herdr-group.py <command> ...   # macOS
pwsh -NoProfile -File "$HOME\.config\herdr-app\mods\sheet-side-custom\herdr-group.ps1" <command> ...   # Windows
```

| command | does |
|---|---|
| `list [--all]` | the space's groups with their sessions (terminal, tab number, title), then the sessions in none |
| `new NAME [TERMINAL ...]` | a group below the space's other groups, with those sessions |
| `move GROUP TERMINAL ...` | sessions into another group of their own space |
| `remove TERMINAL ...` | sessions out of their group; the group stays |
| `rename NAME NEW_NAME` | the group keeps its color and place |
| `color NAME COLOR` | `ansi1` to `ansi6` (the space colors) or a hex value |
| `delete NAME` | deletes the group; its sessions become ungrouped |

`--space` takes a space's id or name; without it, the command uses the space
of the terminals given, else your own. A group lives in one space, and a new
one gets a color no other group there uses. A group stays, even empty, until
it is deleted. A terminal whose parent is running stays under its parent
and cannot be grouped. A group holds whole tabs: sessions that share a tab
(split panes) join, move and leave together, so `move` or `remove` of one
takes the others along, and the answer lists them. The tab bar follows the
groups: a group's tabs sit together, groups first, so grouping renumbers
tabs. The command answers once the tabs have moved; take tab numbers from
its answer. The person also drags tabs and groups in the tab bar, which
shows each group as a line in its color. The sidebar answers only while Herdr is open with the
Herdr-Custom layout; when the command says it got no answer, tell the
person.

**When you open a new session tab**, asked to or on your own: open it as an
ordinary tab, as "Which space a tab goes in" says. Then, in the same reply,
read that space with `herdr-group list` and judge which sessions are about
the same work as the new one, your own session included. If any are, tell
the person which sessions (tab number and a few words each) would go into
which group, an existing one (empty ones too) or a new one with the name you
suggest, and ask. If none are, say nothing about groups. A session can join
a group once its agent shows in the sidebar. Helpers you run for your own
work (`hc run --bg` reviewers and the like) are not sessions here.

**When the person asks you to group sessions**, and their words name every
member and every group's name, group them and tell them the result: the
space, the tab numbers and the group. Otherwise show the whole list, which
sessions go into which named group, and wait for their answer.

**Their answer decides.** Group only on a yes. An answer that changes the
plan and names every member and name is done as said; one that leaves any
of it open gets the revised list shown again first. A no, or no answer,
changes nothing. Judge again at the next session you open, and when they
gave a reason for turning an earlier proposal down in this conversation,
shape the next one by it. When the person asks you to rename, recolor or
delete a group, do as they say. Never change a group in any other way.

## After a reboot: reopening your children

When the person opens the app after a reboot, the terminals they started reopen
their own Claude Code, opencode and agy sessions, idle, and so do children
with a tab (a `herdr.space` label), whether or not their
parent is still open. Codex sessions are not reopened. A finished one is a tab the person closed. Leave every
child with a tab alone. Other children started with `hc run` do not reopen.
A child without keep comes back as a finished record. A child with keep
comes back as a plain shell. Each session leaves `resume.agent`,
`resume.session` and `resume.cwd` labels on its terminal, and they stay on a
finished record.

When asked to pick your children back up:

1. `hc ls --all --json`, keeping the entries of its `terminals` list whose
   `parent` is your own terminal ("Your own terminal").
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
   | `agy` | `agy -r <resume.session>` |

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
