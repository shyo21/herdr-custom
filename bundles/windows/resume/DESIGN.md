# Auto-resume after a reboot: design

When a reboot or logout takes the Herdr terminals away and the person opens
the app again, the Claude Code, opencode and agy (Antigravity CLI)
conversations that were running in their terminals reopen by themselves.
Codex is not covered: see "Codex" below. This describes the behaviour, the PowerShell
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
| Claude Code or opencode was running in a terminal the person opened | Reopened in its folder with `claude --resume <session id>` or `opencode --session <session id>`, waiting for input. One line `[재개] …` is printed first |
| The person had quit the agent (it exited with code 0) | Not reopened |
| The agent ended another way (a signal, a crash) and nothing ran in that terminal afterwards | Reopened. A shutdown that kills the agent while its shell lives on lands here |
| The same, but a command ran in that terminal afterwards, or the tab was closed | Not reopened |
| A child started with `hc run` without a tab (no `herdr.space` label) | Not reopened. Its labels stay, and its parent reopens it through the skill's procedure |
| A child started with `hc run` with a tab (a `herdr.space` label, started with keep) | Reopened like a terminal the person opened, whether or not its parent is still open. Closed by the person, it stays a finished record and nothing reopens it |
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
macOS build, `bundles/macos/resume/` in
https://github.com/shyo21/herdr-custom). The PowerShell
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

Closing a tab while its agent runs ends its shell too, so nothing in that
terminal deletes its marker. Each time `herdr-resume.exe mark` records an
agent, it also deletes the markers of this core whose terminal
`hc ls --all` no longer lists. A finished terminal is still listed and keeps
its marker; markers of other cores are left, since only their own core can
say which of their terminals exist. This runs after the rest of the record,
so a marker that cannot be deleted does not stop it: `mark` then fails with
a message naming the file, also written to `data\log.txt`.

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
4. A child without a tab (the terminal has a `parent` and no `herdr.space`
   label): delete the marker and stop. A child with a tab goes on like any
   terminal: its parent may be gone.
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

### agy

agy (1.5.28) runs the PreInvocation hooks of `~\.gemini\config\hooks.json`
before every model call, through `cmd.exe /c <command>`, and reads that file
again each time. The macOS design's "agy" section holds what agy does and why
its 0 is cleared later; on Windows:

- **The hook** is `call "<...>\herdr-resume.exe" mark agy`: `call` keeps the
  quotes `cmd.exe` would strip from a command that starts with one. The
  program reads the input, finds agy by walking up its parents to the first
  `agy.exe` (the hook's parent is `cmd.exe`), and compares
  `<agy pid@start> <rootConversationId>` with `<marker>.agy`; when they match
  it exits. That costs about 65 ms a model call (17 ms of it the `cmd.exe`
  agy starts, the rest the .NET program's start) on the Windows 11 Pro
  machine, where model calls came 6 to 13 s apart. Otherwise it records the
  root conversation of an agy no other agent sits above (as for Claude: an
  `agy -p` another agent runs is not recorded).
- **Exit codes.** `/exit` and Ctrl+C twice give 0, `taskkill /F` 1. A closed
  console ends the shell with agy, so no prompt runs. The 0 is cleared 10 s
  later all the same, by the rule both systems share: `herdr-resume.ps1`
  starts `herdr-resume.exe later <terminal> <at> <shell>`, which clears the
  record if it still has that `resume.at` and `resume.shell`. A stopped or
  crashed core does not end that process on Windows, so it first asks
  `WaitNamedPipe` whether the core's pipe (`HC_TERMINAL_SOCKET`,
  `\\.\pipe\herdr-core-<user>-<session>.sock`) exists, and leaves when it
  does not: an `hc` command would start the core again. A core that crashed
  and came straight back has reopened the conversation under a new
  `resume.shell`, which the job leaves alone too. Its failures go to
  `data\log.txt`, since nobody reads its stderr; agy keeps a hook's stderr in
  its own log only.

### Codex

Codex runs its hooks and the commands it starts in a shared app-server by
default, which keeps the environment of the terminal that started it first,
so a hook cannot tell which terminal its conversation is in
(openai/codex#48500). Codex is left out until Codex passes that terminal on.

## The Windows build

The PowerShell files in this folder (`resume/`) ran on a Windows 11 machine
(Windows 11 Enterprise build 22631, Fast Startup on, PowerShell 7.6 running
the profile, Herdr 0.1.16, hc 0.1.21, Claude Code 2.1.326) and came back in
feedback. `install.ps1` installs them as "Install & wiring" below says; do
not write your own from this design. Only comments were translated for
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
| `resume/herdr-resume.cs` | `mark claude` (the SessionStart hook), `mark opencode` (the TUI plugin), `mark agy` (agy's PreInvocation hook) and `later` (the delayed clear of an agy record); compiled into `herdr-resume.exe` |
| `resume/herdr-resume.ps1` | the shell's decisions (`start`, `prompt`, `command`, `backfill`) |
| `resume/profile.ps1` | the shell side: `prompt` wrapper, Enter key wrapper, the start step |
| `resume/opencode/herdr-resume/tui.js` | the opencode 2.x TUI plugin that records the conversation it shows |
| `resume/herdr-resume.test.ps1` | the suite, on an isolated core with stub `claude`, `opencode` and `agy` (an `agy.exe` it compiles) |

## Install & wiring

`install.ps1` does what this section describes, then runs the suite on the
installed copies and `herdr-resume.ps1 backfill` once.

It puts `herdr-resume.cs`, `herdr-resume.ps1`, `profile.ps1`, and
`herdr-resume.test.ps1` in `~/.claude/herdr-resume/` (or
`<CLAUDE_CONFIG_DIR>/herdr-resume/` when `$env:CLAUDE_CONFIG_DIR` is set;
marker data lives in `data\` beside them), and compiles the program there:

```powershell
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize /out:herdr-resume.exe herdr-resume.cs
```

For a person who uses opencode 2.x it puts `opencode/herdr-resume/tui.js` in a
`herdr-resume` folder beside opencode's `cli.json` and adds `"./herdr-resume"`
to `plugins` in that `cli.json`, merging, never replacing it.

### Last lines of the PowerShell 7 profile (`$PROFILE.CurrentUserCurrentHost`)

```powershell
$__herdrResumeProfile = Join-Path $(if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $HOME '.claude' }) 'herdr-resume\profile.ps1'
if (Test-Path -LiteralPath $__herdrResumeProfile) { . $__herdrResumeProfile }
Remove-Variable __herdrResumeProfile
```

### `hooks.SessionStart` entry in `~/.claude/settings.json`

`<home>` is written with forward slashes (`C:/Users/<name>`). Claude Code runs
the command through Git Bash when Git for Windows is installed and through
PowerShell otherwise; an unquoted path works in both. For a home folder with a
space, `install.ps1` quotes it for the shell that will run it: `"<path>"` when
`bash` is on PATH, `& '<path>'` otherwise.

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

### The named set `herdr-resume` in `~\.gemini\config\hooks.json`

Only when `agy` is on PATH; other named sets in the file stay.

```json
{
  "herdr-resume": {
    "PreInvocation": [
      { "type": "command", "command": "call \"<home>\\.claude\\herdr-resume\\herdr-resume.exe\" mark agy", "timeout": 10 }
    ]
  }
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

A Windows restart (`shutdown /r`, 2026-12-09) ended the shells together
with their agents: a prompt logger in a tab running Claude Code wrote nothing
after Claude Code started, so no prompt ran and no exit code reached the
keep-or-clear rule. Both recorded conversations reopened once Herdr was
opened. Each reopened in the home folder and stopped at Claude Code's folder
trust question first, since Claude Code trusts a home folder for one session
only. An update restart was not reproduced (unverified).

Not in the Windows code yet: none. A later macOS change the Windows code
needs too is made and checked on that Windows machine before a release.

## Tests

`resume/herdr-resume.test.ps1` starts its own core with `HC_SESSION`, under a
new name each run, and its own `CLAUDE_CONFIG_DIR` with stub `claude` and `opencode` so the person's
core is never touched, and simulates a lost terminal by killing that core and starting it
again. It covers the scenarios listed by label in its code:

- Outside Herdr it does nothing (h1).
- A Claude session is recorded on its terminal, with the agent kind and the
  shell as `pid@start time` (a1-a3); so is an `hc run` child (c1) and a
  session started in a nested shell (n0). A child with a tab outlives a
  parent that ends first (c2), and its record clears when the person quits
  it (c3).
- If the Claude that ran the hook cannot be found, it fails with an error that
  says what was missing and leaves the record alone (i1-i3).
- `prompt` called without an exit code fails and keeps the record (q1, q2).
- After the person quits (code 0) the prompt clears the record (b1), also in a
  nested shell (n1) and in an agent tab the app opened (f1, f2).
- A force-ended agent keeps its record through the prompt and an empty Enter;
  the next command clears it (x1-x3).
- A claude started inside an agent does not overwrite the record (g1, g2).
- When a conversation is recorded in a second terminal, the first one's
  record is cleared if its agent is gone (z1), kept if it is alive (z2), and
  left alone in a lost terminal (z3).
- An opencode session is recorded with its session ID (o1, o2).
- The install's backfill records running claude sessions, names each
  terminal it filled, and leaves recorded terminals alone (k1-k3).
- A nested shell does not reopen from a record its top shell did not make
  (p1), and running the profile again in a terminal that was not lost
  reopens nothing (p2). Of two lost terminals with the same conversation,
  one whose record changed to another conversation after start listed them
  is not chosen to open it (p3).
- A tab closed while its agent runs keeps its marker (j1, j2) until the next
  agent is recorded in the same core, which deletes it (j3); markers of
  terminals that still exist, finished ones included, and of other cores
  stay (j4-j7). A marker that cannot be deleted leaves the record made and
  makes `mark` fail with a message (j8).
- A closed console does not clear the record (r0).
- After a loss, the core starts again only once every killed process is gone
  (l1, l2), and:
  - a running Claude reopens in its folder by session ID, printing one line
    first (r1, r2); opencode reopens with `opencode --session` (r19);
  - sessions the person quit, `hc run` children without a tab (whose record
    stays for the parent), sessions quit in a nested shell or an app-opened
    tab, and sessions after which a command ran are not reopened (r3-r5,
    r11, r13, r14);
  - a child with a tab reopens, also when its parent ended first, unless the
    person had quit it (r4b-r4d);
  - a force-ended session with no command after it reopens (r15), and so does
    a backfilled one (r17);
  - the same conversation in two terminals opens in the later one only, with
    a note in the other (r6-r8, r16), and the main session opens, not one
    started inside an agent (r12, r12b);
  - a reopen that fails leaves its error on screen and its record cleared
    (r9, r10);
  - the reopened agent records itself again (r18); force-ended it keeps its
    record past an empty Enter, quit it is cleared (y1, y2).
- A second loss brings the terminals back as shells, not as finished records
  (l3), reopens running sessions and force-ended reopened ones but not quit
  ones, does not retry a cleared record, records without a failure, and
  passes the reopen arguments separately (s1-s6).
- agy (a stub `agy.exe` that runs the hook through `cmd.exe` as agy does):
  outside Herdr, or in a terminal that does not know its core's socket, the
  hook does nothing (h2, h3), and a Claude Code quit is never delayed (b2);
  it records the root
  conversation, agent and `pid@start` (ag1-ag3), rewrites nothing on a
  second call of the same conversation (ag4), records a switch at the next
  call (ag5), fails with a message and keeps the record when the input has
  no root or an empty one (ag8-ag10) or no `agy.exe` sits above it
  (av1-av3), and does not
  record an agy another agent ran (ap1) or an `agy -p` an agy ran (aq1). A 0
  exit keeps the record at the prompt and clears it a few seconds later,
  with its files, by one job however many prompts are drawn (ah1-ah4); a
  command clears it at once with its files
  (ac1, ac2); a non-zero exit keeps it (ae1); a record made again meanwhile
  stays, and a leftover wait file does not stop the next clear (aj1, aj2); a
  closed tab leaves no error (ax1); the same conversation recorded in
  another terminal clears the earlier record whose agy ended, and that
  record removes the files of the closed tab (az1, az2); the job leaves the
  record when the pipe
  is missing, and fails on a socket that is not a pipe, in the log as well
  (kc1-kc3). Wrong
  arguments are refused (u4). After the first loss, kept down past ak's
  delay: a running agy reopens with `agy -r` and records its own pid again
  (rg1, rg2), quit ones do not (rg3, rg4), and ak's record outlived its job,
  which woke no core and logged nothing (ak1-ak3). A reopened agy with no
  model call yet keeps a placeholder record and, quit with 0, keeps it at
  the prompt (ai1, ai2); the second loss reopens it (s7, s8), a clear
  naming the shell from before the loss leaves the record taken over (s9),
  and quit with 0 again it is cleared a few seconds later (s10).
- Cleanup also ends a core that an `hc` call started again after it ended
  the first, with every terminal that core brought back, and leaves nothing
  (e1), and a process whose current directory is in the test folder, as a
  shell's child is left when it misses `taskkill /T` and then never ends
  without its console (e2). To find it, it reads the current directory only
  of processes started during the run whose parent is gone: never one from
  before the run (e3), such as `lsass.exe`, whose opening security software
  takes for credential theft, nor one whose parent still runs (e4). At start
  the suite ends what earlier copies left under the old fixed core name
  `hrt-test`.

The macOS suite was checked against itself: each decision in `start`, `prompt` and
`mark` was removed in turn, and the scenario covering it failed. The same was
done for each guard of the keep-or-clear rule. It was then
confirmed with real Claude Code sessions, and finally with one real reboot.
The Windows suite was checked the same way on a Windows 11 Pro 26H2 machine:
each of 16 guards was removed in turn and its scenario failed, once the
scenario for `start`'s "not lost" guard was added; so did five decisions of
`herdr-resume.cs` after `mark` moved there. The marker clean-up was checked
the same way: removing its call, moving it ahead of the rest of the record,
dropping each of its three guards and hiding its failure each failed a
scenario. The agy change was then swept on that machine: 62 mutants of
`herdr-resume.cs` and `herdr-resume.ps1`, each condition it added forced
both ways and each operand dropped, run against the whole suite. Every one
failed a scenario but two the code cannot tell from the original: dropping
`TryGetValue` from the root check, since a missing root reads as an empty
one, and dropping `Test-Alive` from the prompt's agy branch, since the
profile calls the prompt only once the agent in its marker is gone. h3,
b2, aq1, ah4, az1, az2, s9, s10, ag10 and p3 were added for mutants that
lived in earlier sweeps.

## Known limits

- A shell opened before the feature was installed has no prompt hook, so an
  agent exited there keeps its record. Opening a new shell fixes it.
- The keep-or-clear rule rests on how the agents exit: 0 when the person
  quits them, not 0 when they are ended (`taskkill /F` leaves 1, as in the
  suite). Measure it again after a major update of either: in a terminal of
  an isolated core, log `$LASTEXITCODE` from `prompt`, then end the agent
  each way (`/exit`, Ctrl+C, Ctrl+D, `taskkill /F /PID <pid>`), idle and
  while a tool runs. Closing the console ends the shell too, so no prompt
  runs: check there that the record's labels stay (r0). If a person's quit
  stops being 0, quit conversations reopen after a reboot; if a forced end
  starts giving 0, a shutdown clears every record again.
- In a command line that runs something after the agent (`claude; echo done`),
  the prompt sees the last command's code. Rare, and accepted.

## Adding another agent

Two things are needed: a way for that agent to leave its session ID and
folder in the same labels when a session starts (its hooks or plugins), and
its resume command in the script's `$Commands` table. opencode was added
this way through a TUI plugin (`opencode/herdr-resume/tui.js`, reopened with
`opencode --session <ID>`), and agy through its PreInvocation hook
(`agy -r <ID>`).
