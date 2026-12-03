# Auto-resume after a reboot: design

When a reboot or logout takes the Herdr terminals away and the person opens
the app again, the Claude Code conversations that were running in their
terminals reopen by themselves. This describes the behaviour, the macOS (zsh)
build it was designed on, and the Windows (PowerShell) build in `windows/`,
which ran on a Windows machine and is the one to install (see "The Windows
build").

## Herdr behaviour it relies on

Measured on macOS against an isolated core. The Windows suite's loss
scenarios rest on the same behaviour and pass there.

- A terminal with keep on comes back, when the core restarts, at the same
  address. From herdr-core 0.1.23 it comes back running the resume command
  its program last reported over OSC 7577, if it reported one, and as an
  empty shell otherwise; on Windows that needs PowerShell and an unelevated
  core. Claude Code (2.1.333) and opencode (2.4.3) report none (checked in
  their macOS builds), so their terminals come back as empty shells and this
  feature reopens them. If either starts reporting one, the terminal comes
  back running the agent with no shell start, and this design needs another
  look. Its original command does not run again. Tabs and panes opened in
  the app have keep on.
- Labels on a terminal (`hc label <t> key=value`, `key=` removes one) survive
  a core restart.
- A child started with `hc run` comes back as a finished record without keep,
  or as an empty shell with keep. Its command does not run again either way.
- Programs in a terminal get `HC_TERMINAL_ID` (their terminal's address) and
  `HC_TERMINAL_SOCKET`.
- A shutdown can kill the agents while each interactive zsh, which ignores
  SIGTERM, lives on and shows a prompt, and the core still answers then. Seen
  on a macOS software-update restart: the earlier version of this feature took
  that for the person quitting every agent and cleared every record.

## Behaviour decided

| Case | Result |
|---|---|
| Claude Code was running in a terminal the person opened | Reopened in its folder with `claude --resume <session id>`, waiting for input. One line `[재개] …` is printed first |
| The person had quit the agent (it exited with code 0) | Not reopened |
| The agent ended another way (a signal, a crash) and nothing ran in that terminal afterwards | Reopened. A shutdown that kills the agent while its shell lives on lands here |
| The same, but a command ran in that terminal afterwards, or the tab was closed | Not reopened |
| A child started with `hc run` | Not reopened. Its labels stay, and its parent reopens it through the skill's procedure |
| The same conversation is recorded in two terminals | Opened only in the terminal that recorded it last; the other prints one line saying where it opened. When a conversation is recorded, an ended agent's record of it in another terminal is cleared |
| Reopening fails | The error stays on screen, the shell remains, and the record is cleared so it is not retried |
| The app was quit and reopened with nothing lost | Nothing to do; the terminals kept running |

Also decided:

- Open by session ID, never `--continue`: several sessions can share a folder.
- Launch options such as `--model` are not carried over.
- A reopened session waits for input; it does not resume its task on its own.
- No cancel delay and no switch to turn the feature off.

## Structure (macOS build)

`reference/herdr-resume.py` makes every decision. The shell and the Claude
Code hook only call it.

### The record: terminal labels

Claude Code's SessionStart hook runs `herdr-resume.py mark claude`, which puts
six labels on its own terminal:

| Label | Value |
|---|---|
| `resume.agent` | `claude` |
| `resume.session` | session ID |
| `resume.cwd` | folder |
| `resume.pid` | the agent's process ID |
| `resume.shell` | `<boot id>:<PID of the terminal's top program>` |
| `resume.at` | when it was recorded (ms) |

- **Finding the Claude that ran the hook:** walk up the hook's parent
  processes to the first one with `~/.claude/sessions/<pid>.json`; that file
  holds the session ID and folder.
- **Only the foreground program records:** the record is written only when
  that Claude leads the terminal's foreground process group, so a `claude -p`
  that the session starts through its Bash tool cannot overwrite the main
  session's record. Herdr's own foreground field lags a new program by about
  0.2 s, so the kernel's values (`pgid`, `tpgid`) are read directly.
- **Was the terminal lost:** if the boot ID or the PID in `resume.shell`
  differs from now, the terminal was lost.

### The marker file

For each recorded terminal a small file named
`<socket path with / turned into %>-<terminal address>` sits in a data folder
and holds the agent's PID. The shell checks only whether that file exists on
every prompt, so a terminal with no record never calls the script and the
prompt stays fast.

### Shell start: reopen

The shell's startup (`reference/herdr-resume.zsh`, sourced at the end of `.zshrc`)
runs `herdr-resume.py start <shell pid>` when the marker exists, and
evaluates the shell code it prints. `start` decides in this order:

1. No record: delete the marker.
2. This shell is not the terminal's top program (a nested shell): do nothing.
3. The record belongs to this boot and this program, so nothing was lost:
   leave it. Whether an agent that ended here is cleared is decided as in
   "After the agent ends: keep or clear".
4. A child (the terminal has a `parent`): delete the marker and stop.
5. Another terminal recorded the same session ID later (`resume.at`): clear
   this record and print one line saying where it opens.
6. Before reopening, rewrite the record as this shell's (`resume.pid=0`,
   `resume.shell=<this boot>:<this shell>`). If the reopen fails and the
   shell returns, the next prompt clears the record, so the failure is not
   repeated.
7. Print `[재개] claude --resume <ID>`, change to the folder and run it,
   then keep its exit code in `_herdr_resume_exit`: the rest of the rc runs
   before the first prompt and overwrites `$?`.

Source it at the end of `.zshrc`, after everything that sets up the
environment; only a syntax highlighter, which must stay last, may follow.
The agent it reopens inherits the shell's environment at that line, so
anything set up later is missing from it. On the source Mac, a `chpwd`
hook further down that picks the GitHub CLI account by folder left
reopened sessions on the wrong account until the line moved to the end.

### After the agent ends: keep or clear

An agent that ended under the same shell was not necessarily quit by the
person: a shutdown kills it and leaves the shell. The exit code tells the two
apart. Claude Code 2.1.322 and opencode 2.2.6 exit with 0 whenever the person
quits them (`/exit`, Ctrl+C, Ctrl+D; idle or while a tool runs) and with
128 or more on a signal (SIGTERM 143, SIGHUP 129 or 143, SIGKILL 137).

- **On every prompt**, when the marker exists and its PID is gone, run
  `herdr-resume.py prompt <exit code>`. Code 0 clears the record and the
  marker; any other code keeps them. A record with `resume.pid=0` (a reopen
  whose agent never recorded itself) is cleared whatever the code.
- **Just before every command runs** (zsh `preexec`), in any shell of the
  terminal, when the marker exists and its PID is gone, run
  `herdr-resume.py command`: it clears the record. A command sent with
  `hc send` counts; an empty Enter runs nothing and does not.
- **Where the exit code comes from.** An agent started at the prompt: `$?`.
  An agent `start` reopened: the value kept in step 7. An agent tab the app
  or an agent opened with a program runs as
  `zsh -lic '"$@"; exec "$0" -li'`, and `exec` loses `$?`: a DEBUG trap,
  set only in a shell started with a command string, exports the code as
  `HERDR_RESUME_EXIT` just before `exec`, and the new shell takes it and
  unsets it (exporting only then keeps it out of the agent's environment).
  A kept code stays until the next command, so a prompt redrawn by an empty
  Enter decides the same way.
- **Other terminals.** `mark` clears this boot's records of the same session
  in other terminals whose agent is gone; otherwise a conversation ended in
  one terminal could reopen in another after a reboot. Records from an
  earlier boot are left to `start`.

### Once at install: backfill

`herdr-resume.py backfill` records sessions that were already running before
the feature was installed.

## The Windows build

`windows/` is the PowerShell build that ran on a Windows 11 machine
(Windows 11 Enterprise build 22631, Fast Startup on, PowerShell 7.6 running
the profile, Herdr 0.1.16, hc 0.1.21, Claude Code 2.1.326) and came back in
that person's feedback. Install it as `HANDOFF.md` step 7 says; do not write
your own from this design. Only its comments were translated for this
folder; every other line is what ran there. This PowerShell build assumes
native Windows mode (not Herdr 0.1.19's WSL local mode under Settings >
Machines, where local terminals and `hc` run inside Linux WSL).

| File | Role |
|---|---|
| `windows/herdr-resume.ps1` | every decision, as `herdr-resume.py` on macOS |
| `windows/profile.ps1` | the shell side: `prompt` wrapper, Enter key wrapper, the start step |
| `windows/herdr-resume.test.ps1` | the suite, on an isolated core with a stub `claude` |
| `windows/WIRING.md` | the three profile lines and the `hooks.SessionStart` entry, as installed |

How each macOS-only piece was carried over, and what showed it:

| macOS build | Windows build |
|---|---|
| zsh `precmd` hook, sourced at the end of `.zshrc` | `prompt` wrapped by `profile.ps1`, dot-sourced by the last lines of the PowerShell 7 profile. It returns at once outside a Herdr terminal or when input or output is redirected |
| `$?` read first in `precmd` | `$LASTEXITCODE` read first in `prompt`. The script runs inside the shell and its `hc` calls change `$LASTEXITCODE`, so the value is saved and put back around every call. A forced end leaves 1 on Windows, not 128 or more; the rule only needs "0 or not 0" (tests b1, x1) |
| zsh `preexec` | the Enter key wrapped with `Set-PSReadLineKeyHandler`; empty lines skipped; a command sent with `hc send` passes through it too (tests x2, x3) |
| app-opened agent tab, code carried across `exec` | no `exec` on Windows; the prompt of that tab's shell clears the record (tests f1, f2, r11) |
| `start` prints shell code to evaluate | `start` returns an object (`Session`, `Cwd`, `Command`) and the profile runs it; no `Invoke-Expression` |
| boot ID `kern.bootsessionuuid`, in `resume.shell` | **no boot ID.** `LastBootUpTime` does not change across a shutdown with Fast Startup, which is the Windows default. Every process is identified as `pid@start time (FILETIME)`, the value Claude Code writes as `procStart` in `sessions\<pid>.json`; `resume.shell` holds that identity of the terminal's top program, and a different identity means the terminal was lost. It also rejects a reused pid |
| foreground check `pgid`/`tpgid` | "started under the terminal's top program with no other Claude Code process in between"; nested shells in between are allowed (tests g1, r12, n0) |
| parents from `ps` | `ParentProcessId` from `Win32_Process`; the walk stops at a "parent" created later than its child, since Windows hands a dead parent's pid to new processes |
| `kill -0` | `Get-Process -Id`, with the start time compared for pid reuse |
| `python3` | rewritten in PowerShell; the hook runs `pwsh -NoProfile -NonInteractive -File …` |
| marker name from `HC_TERMINAL_SOCKET` | the variable holds a path; `\ / : * ? " < > \|` become `%` in the file name |
| hook entry, `CLAUDE_PLUGIN_DATA` passed by hand | not passed; `data\` sits beside the script. The hook JSON is read from stdin as UTF-8 bytes |

Found only on Windows:

- `hc` writes UTF-8. Read through the console code page, Korean folder names
  in `resume.cwd` broke, so `[Console]::OutputEncoding` is set to UTF-8
  around every `hc` call.
- The reopen command has to be splatted from a variable
  (`$argv = …; & $cmd @argv`). `& $cmd @(...)` written in place passed the
  whole array as one argument: `claude.ps1` got `--resume <id>` as a single
  string, and the reopen failed after the first real reboot.
- The test stub for `claude` must be a script started the way npm's
  `claude.ps1` is. A PowerShell function receives arguments differently and
  hides the bug above.
- A Windows shutdown with Fast Startup left the records in place: after the
  power-on, three terminals tried to reopen their conversations.

Not verified on Windows yet, so check these with the person (`HANDOFF.md`
step 7) and say what you saw in the feedback:

- A real reboot since the splatting fix. The one real reboot so far happened
  before it, and its reopen failed with that bug.
- The exit code an agent killed by a shutdown or an update restart leaves,
  and whether its shell lives on to show a prompt.
- Removing each guard to watch its scenario fail; the suite has not been
  checked that way on Windows.
- opencode: the Windows build covers Claude Code only.

Not in the Windows code yet. A later macOS change the Windows code needs
too is listed here rather than made in `windows/`, which holds only code
that ran on Windows; after installing, make each listed change, test it,
and report it in the feedback.

- `herdr-resume.test.ps1`, `Lose` (2026-12-02). On herdr-core 0.1.23 the
  macOS suite's restart, run right after killing the core, hung about 10 s
  and failed. The next hc command then started a core without the suite's
  environment, so every check after the loss failed (17 to 19 of 62). The
  macOS suite now waits until every killed process is gone before
  `hc server start`, and stops with a FATAL line and exit code 1 when they
  do not go or the core does not start (`lose()` in
  `reference/herdr-resume.test.sh`). `Lose` starts right after `taskkill`
  and goes on after its FATAL line. Whether the Windows core hangs the same
  way is not known: run the suite on herdr-core 0.1.23 or newer, then make
  both changes either way.

`reference/` is the macOS build. It does not run on Windows; it stays here
as the source a later macOS change is carried over from.

## Tests

`reference/herdr-resume.test.sh` is the macOS bash suite. It starts its own
core with `HC_SESSION` so the person's core is never touched, and simulates a
lost terminal by killing that core and starting it again.
`windows/herdr-resume.test.ps1` does the same on Windows, with its own
`CLAUDE_CONFIG_DIR` and a stub `claude`; it carries the scenarios below,
adapted to PowerShell, and lists them by label in its own code. The
scenarios of the macOS suite:

- Outside Herdr it does nothing.
- A Claude session is recorded on its terminal; so is an `hc run` child.
- If the Claude that ran the hook cannot be found, it fails with an error.
- A claude started inside an agent does not overwrite the record, and the
  reopen picks the main session.
- After the person quits (code 0) the prompt clears the record, including
  when the agent ran in a nested shell or in an app-opened tab.
- An agent killed by a signal keeps its record through the prompt and an
  empty Enter; the next command clears it. Killing the shell and the agent
  together with SIGTERM keeps it too, and that session reopens after a loss.
- In an app-opened tab killed by a signal the record stays, and the variable
  carrying the code never reaches the agent.
- A reopened agent killed by a signal keeps its record across an empty Enter;
  one quit with code 0 is cleared and not reopened at the next loss.
- When a conversation is recorded in a second terminal, the first one's
  record is cleared if its agent is gone, kept if it is alive, and left alone
  if it is from an earlier boot.
- `prompt` without an exit code (an older shell) fails and keeps the record.
- A suspended agent keeps its record when a command runs.
- Opening a nested shell in a recorded terminal does not reopen anything.
- After a loss, a running Claude reopens in its folder by session ID, and the
  reopened agent records itself again.
- Sessions exited earlier and `hc run` children are not reopened.
- The same conversation in two terminals opens in one only.
- A reopen that fails (conversation gone) leaves its error on screen, and the
  cleared record is not retried.
- A second loss reopens the running session again.
- A backfilled session reopens too.

The macOS suite was checked against itself: each decision in `start`, `prompt` and
`mark` was removed in turn, and the scenario covering it failed. The same was
done for each guard of the keep-or-clear rule. It was then
confirmed with real Claude Code sessions, and finally with one real reboot.

## Known limits

- Closing a tab ends its shell too, so the clean-up step never runs and the
  marker file stays. A closed terminal never reopens, so it does no harm;
  only a few bytes pile up.
- A shell opened before the feature was installed has no prompt hook, so an
  agent exited there keeps its record. Opening a new shell fixes it.
- The keep-or-clear rule rests on how the agents exit: 0 when the person
  quits them, 128 or more on a signal. Measure it again after a major update
  of either: in a terminal of an isolated core, log `$?` from `precmd`, then
  quit the agent each way (`/exit`, Ctrl+C, Ctrl+D, `kill -TERM`,
  `kill -HUP`), idle and while a tool runs. If a person's quit stops being 0,
  quit conversations reopen after a reboot; if a signal starts giving 0, a
  shutdown clears every record again.
- In a command line that runs something after the agent (`claude; echo done`),
  the prompt sees the last command's code. Rare, and accepted.

## Adding another agent

Two things are needed: a way for that agent to leave its session ID and
folder in the same labels when a session starts (its hooks or plugins), and
its resume command in the script's `COMMANDS` table. On macOS opencode was
added this way through a TUI plugin (`opencode --session <ID>`); that part is
not in this folder.
