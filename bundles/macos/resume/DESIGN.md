# Auto-resume after a reboot: design

When a reboot or logout takes the Herdr terminals away and the person opens
the app again, the Claude Code, opencode and agy (Antigravity CLI)
conversations that were running in their terminals reopen by themselves.
Codex is not covered: see "Codex" below. The files in this folder are the
macOS build, with a shell side for zsh, bash and fish, already pointed at one
install folder, `~/.claude/herdr-resume/`; its test suite passes in this
layout on zsh, bash 3.2, bash 5 and fish 4. `install.sh` installs it.

## Herdr behaviour it relies on

Measured on macOS against an isolated core.

- A terminal with keep on comes back, when the core restarts, at the same
  address. From herdr-core 0.1.23 it comes back running the resume command
  its program last reported over OSC 7577, if it reported one, and as an
  empty shell otherwise. Claude Code (2.1.333) and opencode (2.4.3) report
  none, so their terminals come back as empty shells and this feature
  reopens them. If either starts reporting one, the terminal comes back
  running the agent with no shell start, and this design needs another look.
  Its original command does not run again. Tabs and panes opened in the app
  have keep on.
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
| Claude Code was opened with `claude-go` | Reopened with `claude-go --resume <session id>`. That launcher sets OpenCode Go's gateway for the session; other Claude Code sessions still reopen with `claude --resume` |
| The person had quit the agent (it exited with code 0) | Not reopened |
| The agent ended another way (a signal, a crash) and nothing ran in that terminal afterwards | Reopened. A shutdown that kills the agent while its shell lives on lands here |
| The same, but a command ran in that terminal afterwards, or the tab was closed | Not reopened |
| A child started with `hc run` without a tab (no `herdr.space` label) | Not reopened. Its labels stay, and its parent reopens it through the skill's procedure |
| A child started with `hc run` with a tab (a `herdr.space` label, started with keep) | Reopened like a terminal the person opened, whether or not its parent is still open. Closed by the person, it stays a finished record and nothing reopens it |
| The same conversation is recorded in two terminals | Opened only in the terminal that recorded it last; the other prints one line saying where it opened. When a conversation is recorded, an ended agent's record of it in another terminal is cleared |
| Reopening fails | The error stays on screen, the shell remains, and the record is cleared so it is not retried |
| The app was quit and reopened with nothing lost | Nothing to do; the terminals kept running |
| agy was running | Reopened with `agy -r <conversation ID>`. agy exits with 0 also when a signal ends it, so its 0 clears the record only 10 s later ("agy") |
| Codex was running | Not reopened |

Also decided:

- Open by session ID, never `--continue`: several sessions can share a folder.
- Launch options such as `--model` are not carried over.
- A reopened session waits for input; it does not resume its task on its own.
- No cancel delay and no switch to turn the feature off.

## Structure (macOS build)

`herdr-resume.py` makes every decision. The shell and the Claude
Code hook only call it.

### The record: terminal labels

Claude Code's SessionStart hook runs `herdr-resume.py mark claude`, which puts
six labels on its own terminal:

| Label | Value |
|---|---|
| `resume.agent` | `claude`, `claude-go`, `opencode` or `agy` |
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
- **claude-go sessions:** the hook inherits `ANTHROPIC_BASE_URL` from the
  Claude Code process. When it is OpenCode Go's Anthropic gateway
  (`https://opencode.ai/inference/go/anthropic`), the hook records
  `resume.agent=claude-go`; other sessions record `claude`. A record written
  before this distinction still says `claude`. At start, when claude-go's
  settings file exists, a `claude` record is looked up by session ID under
  `~/.claude/projects/` and reopened with `claude-go --resume` when its
  transcript has an `api-request-route` row with `provider: customEndpoint`;
  `backfill` makes the same check.
- **Was the terminal lost:** if the boot ID or the PID in `resume.shell`
  differs from now, the terminal was lost.

### The marker file

For each recorded terminal a small file named
`<socket path with / turned into %>-<terminal address>` sits in a data folder
and holds the agent's PID. The shell checks only whether that file exists on
every prompt, so a terminal with no record never calls the script and the
prompt stays fast.

Closing a tab while its agent runs ends its shell too, so nothing in that
terminal deletes its marker. Each time `mark` records an agent (and each time
the backfill does), the script also deletes the markers of this core whose
terminal `hc ls --all` no longer lists. A finished terminal is still listed
and keeps its marker; markers of other cores are left, since only their own
core can say which of their terminals exist. This runs after the rest of the
record, so a marker that cannot be deleted does not stop it: `mark` then
fails with a message naming the file.

### Shell start: reopen

The shell's startup (`herdr-resume.zsh`, sourced at the end of `.zshrc`)
runs `herdr-resume.py start <shell pid>` when the marker exists, and
evaluates the shell code it prints. `start` decides in this order:

1. No record: delete the marker.
2. This shell is not the terminal's top program (a nested shell): do nothing.
3. The record belongs to this boot and this program, so nothing was lost:
   leave it. Whether an agent that ended here is cleared is decided as in
   "After the agent ends: keep or clear".
4. A child without a tab (the terminal has a `parent` and no `herdr.space`
   label): delete the marker and stop. A child with a tab goes on like any
   terminal: its parent may be gone.
5. Another terminal recorded the same session ID later (`resume.at`): clear
   this record and print one line saying where it opens.
6. Before reopening, rewrite the record as this shell's (`resume.pid=0`,
   `resume.shell=<this boot>:<this shell>`). If the reopen fails and the
   shell returns, the next prompt clears the record, so the failure is not
   repeated.
7. Print `[재개] <command> <session id>`, change to the folder and run it,
   then keep its exit code in `_herdr_resume_exit`: the rest of the rc runs
   before the first prompt and overwrites `$?`. `<command>` is
   `claude --resume`, `claude-go --resume`, `opencode --session` or `agy -r`.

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

### agy

agy (1.5.28) runs the PreInvocation hooks of `~/.gemini/config/hooks.json`
before every model call, as its own children, and reads that file again each
time, so an agy already running is covered from its next message. It has a
SessionStart hook too, but that one does not run when `agy -r` or `/resume`
opens another conversation, and a UserPromptSubmit entry there is not run at
all. Hook input carries `conversationId` and `rootConversationId` (a
sub-agent's calls have their own `conversationId`) and `cwd`.

- **The hook, `herdr-resume-agy.sh`.** It runs before every model call, so
  it reads its input with bash builtins only and compares
  `<its parent pid> <rootConversationId>` with `<marker>.agy`, which `mark
  agy` writes. When they match it exits, about 4 ms and 3 ms of CPU on an M5
  Pro; otherwise it starts `herdr-resume.py mark agy <its parent pid>` with
  the input.
- **`mark agy`.** The hook's parent must be named `agy` (`ps -o comm=`),
  else it fails: agy started running its hooks some other way. It records
  only an agy that leads the terminal's foreground group, as for Claude, and
  records `rootConversationId`.
- **Exit codes.** agy exits with 0 when the person quits it (`/exit`,
  Ctrl+C, Ctrl+D) and also on SIGTERM, SIGHUP and SIGINT; SIGKILL gives 137.
  A shutdown and a quit look the same at the prompt. So on code 0 the prompt
  does not clear an agy record: it starts `herdr-resume.py later <terminal>
  <at> <shell>` in its own session and leaves. That job sleeps 10 s
  (`HERDR_RESUME_LATER_S`, which the suite shortens), then clears the record
  if it still has that `resume.at` and `resume.shell`: a core that crashed
  and came straight back has reopened the conversation under a new
  `resume.shell`, and the job leaves that alone. A shutdown ends the job with
  everything else, so the record stays and the conversation reopens. The job
  first connects to the core's socket (`HC_TERMINAL_SOCKET`) itself and
  leaves when nothing answers: any `hc` command starts a stopped core, which
  brings its kept terminals back and reopens them. `<marker>.ending` holds
  the record a job was started for, so the prompts drawn meanwhile start no
  second one. What the job fails on goes to
  `~/.claude/herdr-resume/data/herdr-resume.log`.
- **Failures.** agy shows nothing on screen when a hook fails; it writes the
  hook's stderr to its own log, `~/.gemini/antigravity-cli/log/cli-*.log`.

### Codex

Codex (0.175) runs its hooks and the commands it starts in a shared
app-server by default, which keeps the environment of the terminal that
started it first, so a hook cannot tell which terminal its conversation is
in (openai/codex#48500). Only Codex started with `--no-daemon` runs them in
its own terminal. Codex is left out until Codex passes that terminal on.

### Once at install: backfill

`herdr-resume.py backfill` records sessions that were already running before
the feature was installed.

## Install layout

`install.sh` puts the files in place and wires them up; this is what it does.

| File here | Installed to | Note |
|---|---|---|
| `herdr-resume.py` | `~/.claude/herdr-resume/herdr-resume.py` | Python 3.9 or later |
| (data folder) | `~/.claude/herdr-resume/data/` | the script keeps its marker files in `data/herdr-resume/` |
| `herdr-resume.zsh` | `~/.config/zsh/herdr-resume.zsh`, sourced at the end of `~/.zshrc`, above a syntax highlighter if one is sourced there | for a zsh login shell; an earlier install's place is kept |
| `herdr-resume.bash` | `~/.config/bash/herdr-resume.bash`, sourced at the end of `~/.bashrc`, and with the argument `login` at the end of the login file bash reads (`~/.bash_profile`, `~/.bash_login` or `~/.profile`, whichever exists first; `~/.bash_profile` when none does) | for a bash login shell |
| `herdr-resume.fish` | `~/.config/fish/herdr-resume.fish`, sourced at the end of `config.fish` | for a fish login shell |
| SessionStart hook | `hooks.SessionStart` in `~/.claude/settings.json` | command: `CLAUDE_PLUGIN_DATA="$HOME/.claude/herdr-resume/data" python3 "$HOME/.claude/herdr-resume/herdr-resume.py" mark claude`, timeout 10 |
| `opencode/herdr-resume/tui.js` | `~/.config/opencode/herdr-resume/tui.js`, and `"./herdr-resume"` in `plugins` of `~/.config/opencode/cli.json` | only for opencode 2.x |
| `herdr-resume-agy.sh` | `~/.claude/herdr-resume/herdr-resume-agy.sh`, and the named set `herdr-resume` in `~/.gemini/config/hooks.json`: `{"PreInvocation": [{"type": "command", "command": "/bin/bash <that file>", "timeout": 10}]}` | only when `agy` is on PATH |

`CLAUDE_PLUGIN_DATA` is the variable a Claude Code plugin hook receives; the
script was written as a plugin hook, so a plain `settings.json` hook passes it
by hand. Then `install.sh` runs this suite on the installed copies, and
`herdr-resume.py backfill` once, which records the sessions already running.

- Shells opened before the install have no prompt hook; agents exited in them
  keep their record until a new shell is opened.
- A Claude Code session started before the hook was added does not record
  itself until it restarts.

### bash and fish

The two builds keep the behaviour in "Shell start: reopen" and "After the
agent ends: keep or clear"; `herdr-resume.py start <pid> bash|fish` prints
code for that shell. Where they differ from zsh:

- **Process groups.** Neither shell gives a command its own process group
  while it reads its startup files, and fish gives none to a `-c` string
  either, whatever job control otherwise says. An agent started there does
  not lead the terminal's foreground group, so `mark` does not take it for
  the terminal's agent and the record stays the reopen's placeholder. bash
  turns `set -m` on before the reopen; fish sets `status job-control full`
  around it, and for the whole of a shell started with `-c` (an agent tab,
  which `exec` ends).
- **bash hooks.** A login shell reads only its login file and a nested
  `bash` only `~/.bashrc`, hence two source lines; the second source in one
  shell adds nothing, and a login shell reopens from the login file's line
  only. The prompt hook goes first in `PROMPT_COMMAND` and hands on the code
  it got. bash has no pre-command hook: a `DEBUG` trap armed at the end of
  `PROMPT_COMMAND` takes the first command the person runs, and an empty
  Enter, which runs only `PROMPT_COMMAND`, does not count. With bash-preexec
  loaded, its `precmd_functions` and `preexec_functions` are used instead.
  Another `DEBUG` trap is left alone, with a warning at shell start: without
  the pre-command hook, a record kept after a signal stays until the next
  reboot reopens it. In an agent tab (`bash -lic '"$@"; exec "$0" -li'`) the
  `DEBUG` trap hands the code on before `exec`, as zsh's does.
- **fish hooks.** `fish_prompt` and `fish_preexec` events. In an agent tab
  (`fish -lic 'command $argv[2..]; exec $argv[1] -li'`) fish runs no hook
  between the agent and `exec`, but an `--on-process-exit 0` handler does
  fire there, and the agent is the last process to exit before `exec`. The
  handler, registered at the end of the file and only in a `-c` shell, puts
  `<pid> <code>` in the exported `HERDR_RESUME_FISH_EXIT`; the shell `exec`
  starts keeps the pid and takes the code, and a fish started under the agent
  has another pid and drops it.

### Porting to another shell

For a login shell other than zsh, bash and fish, `install.sh` stops before
changing anything. With the person's agreement, port the shell side, or go
without auto-resume where the shell cannot carry it (the last paragraph of
this section). Nothing of a port goes into a file `install.sh` installs, so
updates leave it alone:

1. **The shell file**, ported from the bash or fish build, kept where that
   shell keeps its configuration (for example
   `~/.config/<shell>/herdr-resume.<shell>`) and sourced at the end of the
   startup file a Herdr terminal's login shell reads. It keeps the same guard
   (stdin and stdout a terminal, `HC_TERMINAL_ID` and `HC_TERMINAL_SOCKET`
   set), a prompt hook that reads the exit code first, a pre-command hook
   that an empty Enter does not fire, the exit code carried across `exec` in
   an agent tab (`ps -o command= -p $$` in one shows its shape), and the
   start step at the very end of the startup file, with the reopened agent in
   its own process group. Its start step runs
   `herdr-resume.py start <pid> <shell>`.
2. **`~/.claude/herdr-resume/shells/<shell>.py`**, beside the installed
   script, where `<shell>` is the login shell's name (the last part of
   `$SHELL`). It sets `API = 1`, the `SHELL_API` of `herdr-resume.py`, and
   `SHELL`, a tuple shaped like an entry of `SHELLS` in `herdr-resume.py`:
   a function that quotes one word for that shell, then the code that prints
   a line, the code that changes folder and runs the reopen, and the code
   that keeps its exit code, with `{}` where the values go. `start` reads it
   for a shell it has no entry for.
3. **`~/.local/bin` on that shell's PATH**, in the startup file its login
   shell reads, so `hc` and `herdr-app` resolve in a Herdr terminal.
4. **The tests.** Add the shell to a copy of `herdr-resume.test.sh`
   (`--shell`, the test startup file, how Herdr starts an agent tab in it)
   and run it on the installed copies until it passes.

Then run `install.sh --yes ported-shell`. It installs everything else,
the shell-independent part of auto-resume included, says it skipped the
shell side, PATH line and tests as the port's, and keeps in
`~/.local/state/herdr-custom/install.json` that the port was made from this
copy's bash and fish builds and `SHELL_API`, with copies of them in
`~/.local/state/herdr-custom/port-base/`. Later runs go on without asking
until one of those changes; then `install.sh` stops, and the port follows the
change (compare `port-base/` with the new `resume/`) before the next
`--yes ported-shell`. A change to `start`, `prompt` or `command` that a
shell side has to follow bumps `SHELL_API`.

Do not port a shell that cannot give the shell file every hook item 1 names.
Without the pre-command hook, the record of an agent a signal ended is not
cleared at the next command, so the next reboot reopens a conversation the
person had moved on from. Tell the person auto-resume will not run in that
shell, put `~/.local/bin` on its PATH as item 3 says, and with their
agreement run `install.sh --yes no-resume`. It installs everything but
auto-resume and keeps the choice in `install.json`, so later runs go on
without asking.

## Tests

`herdr-resume.test.sh` is the bash suite:
`bash herdr-resume.test.sh [--shell zsh|bash|fish] [path to herdr-resume.py [path to the shell file]]`
(default: zsh and the files beside it; `HRT_SHELL_BIN` picks the shell
binary). It starts its own
core with `HC_SESSION` so the person's core is never touched, and simulates a
lost terminal by killing that core, waiting until its processes are gone,
and starting it again. It ends with "전부 통과" when every scenario passes,
and stops at once with a FATAL line and exit code 1 when the core cannot be
restarted. The same scenarios run for each shell, the test rc being that
shell's; the agent stubs are zsh scripts, which macOS ships. The scenarios:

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
- A tab closed while its agent runs keeps its marker until the next agent is
  recorded in the same core, which deletes it; markers of terminals that
  still exist (finished ones included) and of other cores stay. A marker that
  cannot be deleted leaves the record made and makes `mark` fail with a
  message.
- After a loss, a running Claude reopens in its folder by session ID, and the
  reopened agent records itself again.
- Sessions exited earlier and `hc run` children without a tab are not
  reopened. A child with a tab reopens, also when its parent ended first,
  unless the person had quit it.
- The same conversation in two terminals opens in one only.
- A reopen that fails (conversation gone) leaves its error on screen, and the
  cleared record is not retried.
- A second loss reopens the running session again.
- A backfilled session reopens too.
- agy: the hook does nothing and starts no python outside Herdr; it records
  the root conversation of the foreground agy, not one in the background,
  and fails when its parent is not agy or the input has no root. A second
  model call of the same conversation rewrites nothing; a switch is recorded
  at the next one. A 0 exit leaves the record at the prompt and clears it a
  few seconds later with one job, however many prompts are drawn; a non-zero
  exit keeps it; a command clears it at once. The job leaves the record when
  the core's socket is missing or not listening, when the tab is gone, and
  when agy recorded again meanwhile, and starts no core. After a loss a
  running agy reopens with `agy -r` and records its own pid; one reopened
  and ended with 0 before its first model call reopens again when a core
  crash comes before the job, which then leaves the record the reopen took
  over.
- Cleanup also ends a core that an `hc` call started again after it ended
  the first, with every terminal that core brought back, and leaves nothing.

The suite was checked against itself: each decision in `start`, `prompt` and
`mark` was removed in turn, and the scenario covering it failed. The same was
done for each guard of the keep-or-clear rule, and for the marker clean-up:
removing its call, moving it ahead of the rest of the record, dropping each
of its three guards and hiding its failure each failed a scenario. It was then
confirmed with real Claude Code sessions, and finally with one real reboot.

## Known limits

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
- agy: a person's quit followed by a reboot within 10 s reopens the
  conversation, and a shutdown that takes more than 10 s after agy has ended
  (an app holding it up) lets the job clear the record first.

## Adding another agent

Two things are needed: a way for that agent to leave its session ID and
folder in the same labels when a session starts (its hooks or plugins), and
its resume command in the script's `COMMANDS` table. opencode is added this way
through its TUI plugin (`opencode --session <ID>`), and agy through its
PreInvocation hook (`agy -r <ID>`).
