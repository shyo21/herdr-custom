# Auto-resume after a reboot: design

When a reboot or logout takes the Herdr terminals away and the person opens
the app again, the Claude Code conversations that were running in their
terminals reopen by themselves. This describes the behaviour, the PowerShell
build in this folder (`resume/`), which ran on a Windows 11 machine and is the
one to install, and its wiring and test suite.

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

## How it works

`herdr-resume.ps1` makes every decision (following the same design as the
macOS build in `bundles/macos/resume/` of the repository). The PowerShell
profile (`profile.ps1`) and the Claude Code hook only call it.

### The record: terminal labels

Claude Code's SessionStart hook runs `herdr-resume.exe mark claude`, and the
opencode TUI plugin runs `herdr-resume.exe mark opencode <session> <folder> <pid>`.
Each puts six labels on its own terminal:

| Label | Value |
|---|---|
| `resume.agent` | `claude` or `opencode` |
| `resume.session` | session ID |
| `resume.cwd` | folder |
| `resume.pid` | `<PID>@<procStart FILETIME>` of the agent |
| `resume.shell` | `<PID>@<start time FILETIME>` of the terminal's top program |
| `resume.at` | when it was recorded (ms) |

- **Finding the Claude that ran the hook:** walk up the hook's parent
  processes (`ParentProcessId` from `Win32_Process`, stopping at a parent
  created later than its child) to the first one with
  `~/.claude/sessions/<pid>.json`; that file holds the session ID, folder, and
  `procStart`.
- **Only the foreground session records:** the record is written only when
  Claude started under the terminal's top program with no other Claude Code
  process in between (nested shells in between are allowed), so a `claude -p`
  started from a Bash tool cannot overwrite the main session's record.
- **Was the terminal lost:** if the identity in `resume.shell` differs from
  the terminal's current top program, the terminal was lost.

### The marker file

For each recorded terminal a small file named
`<socket path with \ / : * ? " < > | turned into %>-<terminal address>` sits
in `data\` beside `herdr-resume.ps1` and holds the agent's identity. The
profile checks only whether that file exists on every prompt, so a terminal
with no record never calls the script and the prompt stays fast.

### Shell start: reopen

`profile.ps1` (dot-sourced at the end of the PowerShell 7 profile) runs
`herdr-resume.ps1 start <shell pid>` when the marker exists and runs the
returned `{ Session, Cwd, Command }` object (`$argv = ...; & $cmd @argv`).
`start` decides in this order:

1. No record: delete the marker.
2. This shell is not the terminal's top program (a nested shell): do nothing.
3. The record belongs to this top program, so nothing was lost: leave it.
   Whether an agent that ended here is cleared is decided as in "After the
   agent ends: keep or clear".
4. A child (the terminal has a `parent`): delete the marker and stop.
5. Another terminal recorded the same session ID later (`resume.at`): clear
   this record and print one line saying where it opens.
6. Before reopening, rewrite the record as this shell's (`resume.pid=0`,
   `resume.shell=<this shell>`). If the reopen fails and the shell returns,
   the next prompt clears the record, so the failure is not repeated.
7. Print `[재개] claude --resume <ID>`, change to the folder and run it.

Dot-source `profile.ps1` at the very end of the PowerShell 7 profile, after
everything that sets up the environment, so reopened agents inherit the full
shell environment.

### After the agent ends: keep or clear

An agent that ended under the same shell was not necessarily quit by the
person: a shutdown kills it and leaves the shell. The exit code tells the two
apart (`0` when the person quits; non-zero on a forced end).

- **On every prompt**, when the marker exists and its agent is gone, run
  `herdr-resume.ps1 prompt <exit code>`. Code 0 clears the record and the
  marker; any other code keeps them. A record with `resume.pid=0` (a reopen
  whose agent never recorded itself) is cleared whatever the code.
- **On Enter** (`Set-PSReadLineKeyHandler`), when the marker exists and its
  agent is gone, run `herdr-resume.ps1 command`: it clears the record. A
  command sent with `hc send` passes through it too; an empty Enter runs
  nothing and does not.
- **Other terminals.** `mark` clears records of the same session in other
  terminals whose agent is gone under the current top program; otherwise a
  conversation ended in one terminal could reopen in another after a reboot.

### Once at install: backfill

`herdr-resume.ps1 backfill` records sessions that were already running before
the feature was installed.

## The Windows build

The PowerShell files in this folder (`resume/`) ran on a Windows 11 machine
(Windows 11 Enterprise build 22631, Fast Startup on, PowerShell 7.6 running
the profile, Herdr 0.1.16, hc 0.1.21, Claude Code 2.1.326) and came back in
feedback. Install them as `HANDOFF.md` step 7 and "Install & wiring" below
say; do not write your own from this design. Only comments were translated for
this folder; every other line is what ran there. This PowerShell build assumes
native Windows mode (not Herdr 0.1.19's WSL local mode under Settings >
Machines, where local terminals and `hc` run inside Linux WSL).

The agents' side was moved out of PowerShell later, on a Windows 11 Pro 26H2
machine with Herdr 0.1.19: `mark` became the C# program `herdr-resume.cs`,
compiled at install with the `csc.exe` that ships with Windows, so a Claude
Code session start runs no PowerShell (starting `pwsh` took about 0.6 s
there), and opencode got the same record through a TUI plugin. The suite ran
there against both.

| File | Role |
|---|---|
| `resume/herdr-resume.cs` | `mark claude` (the SessionStart hook) and `mark opencode` (the TUI plugin); compiled into `herdr-resume.exe` |
| `resume/herdr-resume.ps1` | the shell's decisions (`start`, `prompt`, `command`, `backfill`) |
| `resume/profile.ps1` | the shell side: `prompt` wrapper, Enter key wrapper, the start step |
| `resume/opencode/herdr-resume/tui.js` | the opencode 2.x TUI plugin that records the conversation it shows |
| `resume/herdr-resume.test.ps1` | the suite, on an isolated core with stub `claude` and `opencode` |

## Install & wiring

Put `herdr-resume.cs`, `herdr-resume.ps1`, `profile.ps1`, and
`herdr-resume.test.ps1` in `~/.claude/herdr-resume/` (or
`<CLAUDE_CONFIG_DIR>/herdr-resume/` when `$env:CLAUDE_CONFIG_DIR` is set;
marker data lives in `data\` beside them), and compile the program there:

```powershell
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize /out:herdr-resume.exe herdr-resume.cs
```

For a person who uses opencode 2.x, put `opencode/herdr-resume/tui.js` in a
`herdr-resume` folder beside opencode's `cli.json` and add `"./herdr-resume"`
to `plugins` in that `cli.json`; merge, never replace it.

### Last lines of the PowerShell 7 profile (`$PROFILE.CurrentUserCurrentHost`)

```powershell
$__herdrResumeProfile = Join-Path $(if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }) 'herdr-resume\profile.ps1'
if (Test-Path -LiteralPath $__herdrResumeProfile) { . $__herdrResumeProfile }
Remove-Variable __herdrResumeProfile
```

### `hooks.SessionStart` entry in `~/.claude/settings.json`

Write `<home>` with forward slashes (`C:/Users/<name>`). Claude Code runs the
command through Git Bash when Git for Windows is installed and through
PowerShell otherwise; an unquoted path works in both, so a home folder with a
space needs quoting fitted to the shell that runs it:

```json
{
  "matcher": "*",
  "hooks": [
    {
      "type": "command",
      "command": "<home>/.claude/herdr-resume/herdr-resume.exe mark claude",
      "timeout": 10
    }
  ]
}
```

### Windows-specific details

How the Windows build handles differences from macOS/POSIX:

| Area | Windows implementation |
|---|---|
| Shell prompt hook | `prompt` wrapped by `profile.ps1`, dot-sourced by the last lines of the PowerShell 7 profile. Returns at once outside a Herdr terminal or when input or output is redirected |
| Exit code | `$LASTEXITCODE` read first in `prompt`, saved and restored around every `hc` call. A forced end leaves 1 on Windows; the rule only needs "0 or not 0" (tests b1, x1) |
| Command hook | Enter key wrapped with `Set-PSReadLineKeyHandler`; empty lines skipped; `hc send` passes through it too (tests x2, x3) |
| App-opened agent tab | No `exec` on Windows; the prompt of that tab's shell clears the record (tests f1, f2, r11) |
| Reopen invocation | `start` returns an object (`Session`, `Cwd`, `Command`) and `profile.ps1` splats `$argv = ...; & $cmd @argv` (no `Invoke-Expression`). Writing `& $cmd @(...)` inline passed the whole array as one argument to `claude.ps1` and failed after a reboot |
| Process identity | **No boot ID.** `LastBootUpTime` does not change across a shutdown with Fast Startup. Every process is identified as `pid@start time (FILETIME)` (matching `procStart` in `sessions\<pid>.json`), which also rejects a reused pid |
| Foreground & liveness | Walks the parent chain (stopping at parents created later than their child): `herdr-resume.exe` reads a Toolhelp process snapshot and each process's creation time, the backfill in `herdr-resume.ps1` reads `Win32_Process`. Liveness compares a process's start time with the recorded one, in both |
| UTF-8 output | `hc` writes UTF-8; `[Console]::OutputEncoding` is set to UTF-8 around every `hc` call so Korean folder names in `resume.cwd` do not break |
| Marker file & hook JSON | `\ / : * ? " < > \|` become `%` in marker file names; `data\` sits beside `herdr-resume.ps1` and `herdr-resume.exe`; `herdr-resume.exe` reads the hook JSON from stdin as UTF-8 |

A Windows shutdown with Fast Startup left the records in place: after
power-on, three terminals tried to reopen their conversations. The test stub
for `claude` must be a script started the way npm's `claude.ps1` is (a
PowerShell function receives arguments differently and hides splatting bugs).

A real reboot after that, with two Claude Code tabs and one opencode tab
open: the three terminals came back as shells, not as finished records, and
each reopened its conversation (`claude --resume`, `opencode --session`).
Three shells reopening at once lost a line of `log.txt`, since Windows
refuses a second writer; both programs now retry the write for up to half a
second and print to stderr if it still fails.

Not verified on Windows yet, so check these with the person (`HANDOFF.md`
step 7) and report what you saw:

- The exit code an agent killed by a shutdown or an update restart leaves,
  and whether its shell lives on to show a prompt.

Not in the Windows code yet: none. A later macOS change the Windows code
needs too is listed here rather than made blindly from macOS; after
installing, make each listed change, test it, and report it.

## Tests

`resume/herdr-resume.test.ps1` starts its own core with `HC_SESSION` and its
own `CLAUDE_CONFIG_DIR` with stub `claude` and `opencode` so the person's
core is never touched, and simulates a lost terminal by killing that core and starting it
again. It covers the scenarios listed by label in its code:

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
- An opencode session is recorded and reopens with `opencode --session` in
  its folder.
- Running the profile again in a terminal that was not lost reopens nothing.
- A loss starts the core again only once every killed process is gone, and
  a loss that cannot start it stops the suite with a FATAL line.

The macOS suite was checked against itself: each decision in `start`, `prompt` and
`mark` was removed in turn, and the scenario covering it failed. The same was
done for each guard of the keep-or-clear rule. It was then
confirmed with real Claude Code sessions, and finally with one real reboot.
The Windows suite was checked the same way on a Windows 11 Pro 26H2 machine:
each of 16 guards was removed in turn and its scenario failed, once the
scenario for `start`'s "not lost" guard was added; so did five decisions of
`herdr-resume.cs` after `mark` moved there.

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
its resume command in the script's `$Commands` table. opencode was added
this way through a TUI plugin (`opencode/herdr-resume/tui.js`, reopened with
`opencode --session <ID>`).
