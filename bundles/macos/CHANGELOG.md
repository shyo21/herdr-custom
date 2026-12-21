# Changes

One entry per bundle sent, newest first. A first install needs none of this:
`HANDOFF.md` installs the current state. For a person who installed an
earlier copy, the entries newer than their copy say what changed and why.
Tell them, then follow the "Updating an earlier install" section of
`HANDOFF.md`.

## 2026-12-21

- **Claude Code sessions opened with claude-go reopen through claude-go.**
  The SessionStart hook records `resume.agent=claude-go` when the hook's
  `ANTHROPIC_BASE_URL` is OpenCode Go's Anthropic gateway; auto-resume then
  runs `claude-go --resume <session id>` instead of `claude --resume`.
  Other Claude Code sessions keep `claude --resume`. A record made before
  this change still says `claude`; start checks the session transcript's
  `api-request-route` (`customEndpoint`) and uses `claude-go --resume` for
  it too, and backfill records such sessions as `claude-go`. Replace the
  installed `herdr-resume.py`; shells and hooks need no change.

## 2026-12-11

- **Auto-resume for agy, Antigravity CLI (new).** An agy conversation
  running in a Herdr terminal now reopens after a reboot with
  `agy -r <conversation ID>` in its folder, idle, like Claude Code and
  opencode. When `agy` is on PATH the installer adds
  `~/.claude/herdr-resume/herdr-resume-agy.sh` and the named hook set
  `herdr-resume` in `~/.gemini/config/hooks.json`: agy runs it before every
  model call, and it records the conversation only when it changed. agy
  reads that file again on each call, so one already running is covered from
  its next message. agy exits with 0 whether the person quits it or a
  shutdown ends it, so a record is cleared 10 s after its 0 rather than at
  the prompt; a reboot within those 10 s reopens it (`resume/DESIGN.md`,
  "agy"). Codex is not reopened: its shared app-server runs hooks with
  another terminal's environment. Tell the person which agents reopen now.
- **The herdr skill where Codex and agy read skills (changed).** The
  installer puts the herdr skill in `~/.agents/skills/herdr/` too, a real
  copy of the one in `<Claude config>/skills/`. A skill folder that is a link
  stops for `--yes skill-link` and becomes a folder of its own; the herdr
  TUI's skill, now looked for in both places, stops for `--yes tui-skill` as
  before. The skill now tells an agent how to find its own terminal when its
  harness runs commands elsewhere (opencode's server, Codex's shared
  app-server), has Codex under that shared app-server start no child and send
  no message, and says how Codex's sandbox blocks `hc` and `herdr-app`.
- **A conversation open in two terminals reopens after a reboot (fixed).**
  When two terminals held the same conversation and both started at once
  after a reboot, one could clear its record just as the other was choosing
  where to reopen it, and the conversation then reopened in neither. The
  terminal choosing now passes over a record cleared meanwhile.
- **An update skill, `herdr-custom-update` (new).** Asked to update
  herdr-custom, an agent runs this skill: `fetch.py` reads the install
  record, asks GitHub for the latest release, downloads this OS's zip into a
  temporary folder, checks it against the SHA-256 GitHub publishes, and
  compares its build id with the installed one. With nothing new it says so
  and the installer does not run; otherwise the agent follows that folder's
  "Updating an earlier install" without asking again, and asks only where
  the installer stops. The installer puts the skill in
  `<Claude config>/skills/` and in `~/.agents/skills/`, where Codex and
  Antigravity CLI read skills (the folder is created when missing), and
  records the bundle's build id (`install/build.json`, written by
  `build.py`) in `~/.local/state/herdr-custom/install.json`, so a same-day
  re-release counts as new. Tell the person this update is the last one by
  hand: from now on, asking an agent to update herdr-custom is enough. In
  Codex the skill needs the person's approval for network access and for
  writes outside the workspace.
- **The auto-resume test no longer leaves a test core running unseen.** When
  it ended its test core at the end, an `hc` call from a stub agent's hook
  could start that core again in the test folder, with every test terminal
  back as after a reboot; cleanup then removed the folder and left that core
  and its shells running. Cleanup now ends every process holding a file under
  the test folder until nothing comes back, and fails naming what it could
  not end: the core with its live terminal count, then each process (check
  e1 makes such a call on purpose). It also no longer asks
  `hc server status`, which started a core when none answered. Later runs
  were never affected: each run has its own folder and core. Replace the
  installed `herdr-resume.test.sh`.

- **Session groups in the tab bar (new), and groups of whole tabs
  (changed).** The tab bar now shows the sidebar's groups: a line in the
  group's color along the top of its tabs, a short stub of that line for a
  group without tabs, and a colored dot in the hidden-tab list, with no
  group names (`tabbar/TABBAR.md`). Dragging there changes the groups as
  dragging in the sidebar does: a tab dropped among a group's tabs joins
  that group there, one dropped among the other tabs or right of the last
  tab leaves its group, and pressing a group's line and dragging moves the
  whole group; a line shows where each drop lands. Until now a tab dragged
  out of its group's run went back. Tab moves nobody dragged (an agent's
  `tab.move`, a new tab opened inside a group's run) are still put back. A
  group now holds whole tabs: the agent sessions of one tab (split panes)
  join, move and leave together and sit next to each other in the sidebar,
  joined by a line on their left; sessions of one tab found in different
  groups are gathered into the group of the tab's first agent, with a
  notification naming them. The installer replaces the two mods in its
  tabbar step; nothing restarts, and `herdr-group` and the layout stay as
  they were.

## 2026-12-10

- **Session groups in the sidebar (new).** The `Herdr-Custom` layout now
  uses `sheet-side-custom`, Herdr 0.1.21's sidebar with one addition
  (`sidebar/SIDEBAR.md`). In the agents list sorted "Grouped by space", a
  space's groups come first, each under a foldable header with its own
  color; the other sessions follow. Right-click a session to move it into a
  group (Move to group, a panel that opens on hover), into a new one or
  out; right-click a header to rename it, pick its color (six presets, or a
  picker with a hex field) or delete it. Drag sessions into, out of and
  within groups, and drag a header to move a whole group. A group stays,
  even empty, until deleted. Nothing restarts. The tab bar follows the list:
  a group's tabs sit together, groups first, so tab numbers change as
  sessions join, leave or move, and a tab dragged out of its group's run in
  the tab bar goes back. Agents do the same with
  `herdr-group` (`herdr-group.py`, installed with the mod), which asks the sidebar:
  the skill has an agent that opens a new session tab propose a group with
  related sessions of that space, its own included, and group sessions when
  asked, showing the list first unless the person named every member and
  name; it groups nothing without the person's yes. The installer adds the
  mod and the command in its tabbar step; `--yes sidebar` replaces an
  edited copy. The layout's four sidebar blocks change, so an update stops
  once at the layout: an earlier layout nobody edited differs from the
  shipped one only in those four `"mod"` lines, and `--yes layout` is then
  safe.
- **Children with a tab reopen after a reboot (changed).** Auto-resume left
  every `hc run` child to its parent, so a child came back as an empty
  shell. A child with a tab (a `herdr.space` label) now reopens its own
  conversation like a tab you opened, also when its parent closed first;
  children without a tab stay their parent's, and the skill's reboot
  procedure covers only those.
- **A login shell other than zsh, bash or fish (fixed).** `install.sh`
  stopped at the app step, and stopped there again when run the way its
  `NEXT:` said; that run also left out auto-resume's script, Claude Code
  hook and opencode plugin. It now stops once, before changing anything,
  and offers two ways, each with the person's agreement. The agent ports
  the shell side of auto-resume (`resume/DESIGN.md` "Porting to another
  shell") and runs again with `--yes ported-shell`, which installs
  everything else, the shell-independent part of auto-resume included. For
  a shell that cannot carry auto-resume, `--yes no-resume` installs
  everything but auto-resume. In both, the agent puts `~/.local/bin` on
  that shell's PATH. The choice is kept in
  `~/.local/state/herdr-custom/install.json`; a port is asked about again
  only when what it was made from changes (the bash or fish build, or
  `SHELL_API` in `herdr-resume.py`).

## 2026-12-09

- **Scrolling over the tab bar fixed; these zips replaced the first
  2026-12-09 zips the same day.** Scrolling made the hidden-tab count at the
  edge of the bar flicker, also with no tabs to scroll, and with more tabs
  than fit the strip kept jumping back to the active tab. A copy whose
  `CHANGELOG.md` lacks this line is the earlier one: run the installer from
  this copy to replace it.
- **A link where a file goes is replaced (fixed the same day).** Where a file
  this bundle installs was a link to another file, the installer stopped to
  ask, and stopped again on every run after the person agreed. With
  `--yes <key>` it now replaces the link with the file, keeping a copy in the
  backup, and leaves the file the link pointed to alone. A layout link was
  left in place when the layout matched, and written through when only its
  formatting differed; it now stops and is replaced the same way. A copy
  whose `CHANGELOG.md` lacks this line has the fault.
- **`install.sh` does the whole setup (new).** It installs or updates
  everything this folder holds: the app and font, the settings, the skill,
  auto-resume with its suite and backfill, the notifier and its mod, the tab
  bar and the layout. Your part is asking the theme, running it, and handling
  what it stops on (`HANDOFF.md`). It recognizes the files earlier copies
  installed and replaces them; it stops on a file someone edited, and on every
  deletion, until the person agrees. Nothing is cloned or edited by hand any
  more.
- **Herdr 0.1.21 or newer.** The tab bar is now 0.1.21's `sheet-tabs` with
  this setup's three changes, shipped finished in `tabbar/sheet-tabs-custom/`
  (it was a clone of 0.1.19's that the agent edited). With more tabs than
  fit, the bar shows how many are hidden on each side instead of a
  scrollbar; clicking a count lists them, by number like the bar. The
  `Herdr-Custom` layout ships finished too (`layout/Herdr-Custom.json`).
  `install.sh` updates Herdr first, with the person's agreement.
- **Auto-resume for bash and fish (new).** `resume/herdr-resume.bash` and
  `resume/herdr-resume.fish`, tested on bash 3.2, bash 5 and fish 4 with the
  same suite (`--shell`). They behave as the zsh build does, agent tabs
  the app opens included.
- **Herdr's license.** Files taken from Herdr and changed (the tab bar, the
  layout) are under the Apache License 2.0 in `LICENSE-APACHE`.
- **The auto-resume suite leaves no processes behind.** Its stub agents left
  a `sleep` running each time one was ended by a signal.

## 2026-12-08

- **Leftover marker files are deleted (fixed).** Closing a tab while its agent
  ran left that terminal's marker file in
  `~/.claude/herdr-resume/data/herdr-resume/`, one per such tab, since no
  shell was left to delete it. Now each time a Claude Code session starts or
  opencode shows a conversation, the markers of terminals Herdr no longer has
  are deleted, including those earlier copies left. Replace the installed
  `herdr-resume.py`, and run the suite from this folder as "Updating an
  earlier install" item 7 says. The 2026-12-08 zips were replaced the same day
  with ones that carry this entry; a copy without it is the earlier one.
- **The auto-resume suite tests what was installed.** It takes the shell file
  as an optional second argument, as it takes the script, and no longer
  falls back to another copy. Before installing, run it with no arguments on
  the bundle's copies; after installing, pass the installed script and shell
  file (`HANDOFF.md` step 8). Before, it always read the bundle's shell file,
  and the step had a first install run it on an installed script that did
  not exist yet.
- **Smaller fixes to the instructions.** The notification check asks the
  person to bring Herdr back to the front instead of running `open -a
  Herdr`; step 5 shows the theme value (`"theme": "vira-graphene"` for the
  example); the bundle notes Herdr 0.1.20, which it also runs on; the
  auto-resume design gives the shell file's place and its `.zshrc` line; the
  ground rules name the folder for backups; the notifier's `list` command,
  which the checks use, is described; update items say "update item N"
  where they mean the update list; the checks no longer need `jq`, which
  macOS ships only from 15 on.
- **The opencode plugin's id is now `herdr-custom.herdr-resume`**, as on
  Windows (it was `my.herdr-resume`), and the shell file and plugin are
  commented in English. Replacing `tui.js` is all an earlier install needs.

## 2026-12-07

- **Herdr Notifier in place of terminal-notifier (changed).** Banners are now
  posted and removed by `Herdr Notifier`, a small Swift app built at install
  from `notify/herdr-notifier/` into `~/Applications`, instead of
  `terminal-notifier` from Homebrew. It compiles with `swiftc` from the
  Command Line Tools, which `python3` already needs, so nothing more is
  installed. Banners carry Herdr's icon, and a click runs the same Herdr
  command as before. On an Apple Silicon Mac a post took 13 ms (about 90 ms
  with `terminal-notifier`) and a removal 19 ms (about 60 ms). The person
  allows its notifications once: System Settings > Notifications lists
  them under Herdr, and the app list shows Herdr Notifier. To update an earlier
  install, follow step 6 of "Updating an earlier install" in `HANDOFF.md`.

## 2026-12-04

- **Herdr 0.1.19 sheet layout and `sheet-tabs-custom` (changed).** Herdr
  0.1.19 replaced the default `main` layout with the new sheet design
  (`sheet-side`, `sheet-tabs`, `sheet-pane`, git branch in pane headers,
  no status row, and layout options in Settings > Look) and made the shipped
  `+` menu (`new-menu`) open agent tabs unnamed (#1447). `Herdr-Custom` is
  now rebuilt from the 0.1.19 `main` layout, the tab bar clone is renamed
  from `tabs-custom` to `sheet-tabs-custom` (cloned from `sheet-tabs`), and
  `new-menu-custom` is dropped. On `sheet-tabs-custom`, the active tab's new
  hover tooltip is removed alongside showing tab numbers and disabling
  scroll-wheel tab switching. Minimum Herdr version is now 0.1.19
  (`HANDOFF.md`, `tabbar/TABBAR.md`).
- **Public repository and GitHub Issues / PR feedback (new).** Updated bundle
  wording for `https://github.com/shyo21/herdr-custom` and added a shared
  `FEEDBACK.md` guiding agents to open GitHub Issues (and optional linked
  PRs) freely after scrubbing personal values and getting explicit user
  permission, with manual fallback (`README.md`, `HANDOFF.md`, `FEEDBACK.md`).
- **Unified bundle layout (changed).** Renamed `notify/NOTIFY.md` to
  `notify/DESIGN.md` to match the Windows bundle's 1:1 folder layout, and
  added the PowerShell `hc send` form directly in `skill/herdr/SKILL.md`.

## 2026-12-02

- **Test suite restart (fix).** On herdr-core 0.1.23,
  `resume/herdr-resume.test.sh` failed 17 to 19 of its 62 checks on every
  run. Its simulated reboot started the core right after killing it; that
  start hung about 10 s and failed, and the next hc command started a core
  without the suite's environment, so every check after the loss failed.
  The suite now waits until the killed processes are gone before starting
  the core, and stops at once with a FATAL line and exit code 1 when the
  core cannot be restarted. The suite runs from this bundle and the
  auto-resume code is unchanged, so nothing installed needs updating; run
  the suite from this copy (`resume/DESIGN.md`, "Tests").
- **OSC 7577 (note).** From herdr-core 0.1.23 a lost terminal comes back
  running the resume command its program reported over OSC 7577, if it
  reported one. Claude Code and opencode report none, so their terminals
  still come back as empty shells and auto-resume works as before
  (`resume/DESIGN.md`, "Herdr behaviour it relies on").

## 2026-11-16

- **Agents open tabs without moving the view.** The earlier skill opened a
  tab and then put the person's view back on the tab they were on. Now it
  opens the tab with `--focus false`, so the view never leaves, and says
  which space and tab number it is. The view moves only when the person, in
  their own message asking for the new session, asked to see it right away.
  `--focus` exists from Herdr 0.1.16, so the app must be 0.1.16 or newer
  (`skill/herdr/SKILL.md`).
- **Notification mod and layout renamed.** The mod `system-toast` is now
  `toast-custom`, its shared state key `toast-custom.posted`, and the layout
  `Herdr-Notification` is now `Herdr-Custom`: the layout became the home for
  every local change, not only notifications. After the rename, banners the
  old mod was tracking are no longer removed when the person comes back to
  Herdr; remove them once (`notify/`).
- **Checking the notification mod.** `herdr-app check` on the mod sometimes
  left an empty "Herdr" banner (about one run in ten on the source Mac). The
  mod now returns at once while `checking()` is true
  (`notify/toast-custom/main.js`).
- **Tab bar (new).** From Herdr 0.1.16 the tab bar shows an agent's
  session title instead of the number on an unnamed tab and on the tabs the +
  menu opens, and scrolling over it switches tabs. `tabbar/` makes three
  changes, all applied without asking: numbers, + menu agent tabs that open
  unnamed, and no tab switching by scrolling (`tabbar/TABBAR.md`).
- **Font smoothing is part of the install.** Step 5 now turns macOS font
  smoothing off for the app instead of offering it; an update turns it off
  too when it is still on (`HANDOFF.md`).
- **The theme is the person's choice.** Tastes differ, so the settings
  snippet no longer sets `theme`. Ask the person which theme they want: an
  app preset, the theme of the terminal they use now, or the included Vira
  Graphene, which is now only an example. Leave an already installed theme as
  it is (`settings/`). The theme is the one thing the bundle asks the person
  to choose; everything else is applied as written.
- **Install and update steps.** An update now starts with Herdr itself,
  keeps backups outside `~/.claude/skills` (a copy there loads as a second
  skill), merges settings instead of replacing them, and writes the renamed
  layout as a copy before switching to it. Step 2 moves this conversation
  out of the TUI too, and tests ask the person to bring another app forward
  instead of switching apps yourself (`HANDOFF.md`, `notify/NOTIFY.md`,
  `tabbar/TABBAR.md`).
- **Audience.** The whole bundle is for the agent the person hands it to;
  `README.md` and this file are now in English like the rest.

## 2026-11-12

- **Auto-resume after a reboot.** After a macOS software-update restart no
  conversation reopened. Shutdown ends the agents first and leaves their
  shells, which then show a prompt; the earlier copy could not tell this from
  the person ending the agent and cleared every resume record. Now a record
  is cleared at the prompt only when the agent exited with code 0; after any
  other exit it is cleared when the next command runs in that tab. Claude
  Code and opencode exit with 0 when the person ends them with `/exit`,
  Ctrl+C or Ctrl+D.
- **The same conversation in another tab.** When a conversation that has a
  record is reopened in another tab, the record of the earlier tab, whose
  agent has ended, is cleared. Otherwise ending the conversation in the new
  tab would still reopen it in the earlier tab after a reboot.
- These two changed `resume/herdr-resume.py`, `resume/herdr-resume.zsh`,
  `resume/herdr-resume.test.sh` and `resume/DESIGN.md`.
- **Shells started before the update** keep the old shell code. When an agent
  in one ends, every prompt prints `herdr-resume: 알 수 없는 사용법입니다: prompt`
  and the record stays, so that conversation reopens at the next reboot.
  `exec zsh -l` in that tab, or one reboot, switches it to the new code.
- **Skill.** A command an agent sent with `hc send` to a child that came back
  as a shell was wrapped in `<hc from="…">`, which the shell rejected as a
  syntax error. It now sends with `env -u HC_TERMINAL_ID hc send`
  (`skill/herdr/SKILL.md`).

## 2026-11-11

First bundle.
