# Changes

One entry per bundle sent, newest first. A first install needs none of this:
`HANDOFF.md` installs the current state. For a person who installed an
earlier copy, the entries newer than their copy say what changed and why.
Tell them, then follow the "Updating an earlier install" section of
`HANDOFF.md`.

## 2026-12-11

- **Auto-resume for agy, Antigravity CLI (new).** An agy conversation
  running in a Herdr terminal now reopens after a reboot with
  `agy -r <conversation ID>` in its folder, idle, like Claude Code and
  opencode. When `agy` is on PATH the installer adds the named hook set
  `herdr-resume` to `~/.gemini/config/hooks.json`, which runs
  `herdr-resume.exe mark agy` before every model call (agy runs hooks
  through `cmd.exe`, so about 65 ms a call); it records the conversation
  only when it changed. agy reads that file again on each call, so one
  already running is covered from its next message. A record whose agy
  exited with 0 is cleared 10 s later rather than at the prompt, as on
  macOS, where a shutdown also ends agy with 0 (`resume/DESIGN.md`, "agy").
  Codex is not reopened: its shared app-server runs hooks with another
  terminal's environment. Tell the person which agents reopen now.
- **The herdr skill where Codex and agy read skills (changed).** The
  installer puts the herdr skill in `~/.agents/skills/herdr/` too, a real
  copy of the one in `<Claude config>/skills/`. A skill folder that is a
  link (a symbolic link or a junction) stops for `-Yes skill-link` and
  becomes a folder of its own; the herdr TUI's skill, now looked for in both
  places, stops for `-Yes tui-skill` as before. The skill now tells an agent
  how to find its own terminal when its harness runs commands elsewhere
  (opencode's server, Codex's shared app-server), has Codex under that
  shared app-server start no child and send no message, and says how
  Codex's sandbox blocks `hc` and `herdr-app`.
- **A conversation open in two terminals reopens after a reboot (fixed).**
  When two terminals held the same conversation and both started at once
  after a reboot, one could clear its record just as the other was choosing
  where to reopen it, and the conversation then reopened in neither. The
  terminal choosing now passes over a record cleared meanwhile.
- **An update skill, `herdr-custom-update` (new).** Asked to update
  herdr-custom, an agent runs this skill: `fetch.ps1` reads the install
  record, asks GitHub for the latest release, downloads this OS's zip into a
  temporary folder, checks it against the SHA-256 GitHub publishes, and
  compares its build id with the installed one. With nothing new it says so
  and the installer does not run; otherwise the agent follows that folder's
  "Updating an earlier install" without asking again, and asks only where
  the installer stops. The installer puts the skill in
  `<Claude config>/skills/` and in `~/.agents/skills/`, where Codex and
  Antigravity CLI read skills (the folder is created when missing), and
  records the bundle's build id (`install/build.json`, written by
  `build.py`) in `%LOCALAPPDATA%\herdr-custom\install.json`, so a same-day
  re-release counts as new. Tell the person this update is the last one by
  hand: from now on, asking an agent to update herdr-custom is enough. In
  Codex the skill needs the person's approval for network access and for
  writes outside the workspace.
- **The auto-resume test no longer leaves a live test core behind.** When it
  ended its test core at the end, an `hc` call from a stub agent's hook could
  start that core again, and the new core brought every test terminal back as
  after a reboot. Their shells held the test folder, so the run failed with
  "테스트 폴더를 지우지 못했습니다", and since every run used the core name
  `hrt-test`, the next run attached to that core and failed a dozen checks.
  Each run now has a core name of its own; cleanup ends whatever comes back
  until nothing does, and fails naming what it could not end: the core with
  its live terminal count, then each process (check e1 makes such a call on
  purpose). It also ends a process whose current directory is in the test
  folder: a shell can start one (the profile's `cmd /c exit 0`, an `hc`
  call) just as cleanup ends it, and in 4 of 64 runs such a process escaped
  `taskkill /T`, never ended without its console, and kept the folder
  (check e2 leaves such a process on purpose). To find one it reads the
  current directory only of processes started during the run whose parent
  is gone, so it never opens a process such as `lsass.exe` (checks e3, e4).
  At start the test ends a core earlier copies left
  under `hrt-test` and removes their `hrt-hrt-test-*` folders, and says so.
  Replace the installed `herdr-resume.test.ps1`.
- **The auto-resume test no longer fails now and then on a Ctrl+C.** Checks
  that quit a stub agent send Ctrl+C as soon as its record shows, but the
  stubs took Ctrl+C as a key only after recording themselves. A Ctrl+C that
  arrived just before that switch came as a signal, which PowerShell acted on
  only once the stub was already waiting for a key, so the stub never ended,
  no prompt ran, and the record stayed: n1 with r13, or b1 with r3, failed
  together in rare runs. The stubs now take Ctrl+C as a key before recording
  themselves, as the macOS stub traps it first. Replace the installed
  `herdr-resume.test.ps1`.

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
  `herdr-group` (`herdr-group.ps1`, installed with the mod), which asks the sidebar:
  the skill has an agent that opens a new session tab propose a group with
  related sessions of that space, its own included, and group sessions when
  asked, showing the list first unless the person named every member and
  name; it groups nothing without the person's yes. The installer adds the
  mod and the command in its tabbar step; `-Yes sidebar` replaces an
  edited copy. The layout's four sidebar blocks change, so an update stops
  once at the layout: an earlier layout nobody edited differs from the
  shipped one only in those four `"mod"` lines, and `-Yes layout` is then
  safe.
- **Children with a tab reopen after a reboot (changed).** Auto-resume left
  every `hc run` child to its parent, so a child came back as an empty
  shell. A child with a tab (a `herdr.space` label) now reopens its own
  conversation like a tab you opened, also when its parent closed first;
  children without a tab stay their parent's, and the skill's reboot
  procedure covers only those.

## 2026-12-09

- **Scrolling over the tab bar fixed; these zips replaced the first
  2026-12-09 zips the same day.** Scrolling made the hidden-tab count at the
  edge of the bar flicker, also with no tabs to scroll, and with more tabs
  than fit the strip kept jumping back to the active tab. A copy whose
  `CHANGELOG.md` lacks this line is the earlier one: run the installer from
  this copy to replace it.
- **A link where a file goes is replaced (fixed the same day).** Where a file
  this bundle installs was a link to another file, the installer, once the
  person agreed, wrote the bundle's content into that other file and left the
  link; a link to a file holding a shipped version was written through
  without asking. It now stops on any link, and with `-Yes <key>` replaces
  the link with the file, keeping a copy in the backup, and leaves the file
  the link pointed to alone. The layout and the theme go the same way. A
  copy whose `CHANGELOG.md` lacks this line has the fault.
- **`install.ps1` does the whole setup (new).** It installs or updates
  everything this folder holds: PowerShell 7 (with winget, when the person
  agrees), the app and font, the settings, the skill, auto-resume with its
  suite and backfill, the notification program, registry values and mod, the
  Ctrl+V mod when chosen, the tab bar and the layout. Your part is asking the
  two choices, running it, and handling what it stops on (`HANDOFF.md`). It
  recognizes the files earlier copies installed and replaces them; it stops
  on a file someone edited, on the registry writes and on every deletion,
  until the person agrees. Nothing is cloned or edited by hand any more.
- **Herdr 0.1.21 or newer.** The tab bar is now 0.1.21's `sheet-tabs` with
  this setup's three changes, shipped finished in `tabbar/sheet-tabs-custom/`
  (it was a clone of 0.1.19's that the agent edited). With more tabs than
  fit, the bar shows how many are hidden on each side instead of a
  scrollbar; clicking a count lists them, by number like the bar. The
  `Herdr-Custom` layout ships finished too, with and without the Ctrl+V
  block (`layout/`). `install.ps1` updates Herdr first, with the person's
  agreement.
- **Installed scripts run under the default execution policy.** A folder
  that came through a browser marks every file as downloaded, and
  PowerShell's default `RemoteSigned` policy refuses such scripts; the mark
  survives a copy. `install.ps1` clears it on each file it installs, so the
  earlier step of checking and unblocking files by hand is gone.
- **The notification icon comes from the installed app.** `install.ps1`
  saves Herdr's own icon as `herdr.png` beside the notification program; the
  bundle carried no icon before.
- **Herdr's license.** Files taken from Herdr and changed (the tab bar, the
  layout) are under the Apache License 2.0 in `LICENSE-APACHE`.

## 2026-12-08

- **Leftover marker files are deleted (fixed).** Closing a tab while its agent
  ran left that terminal's marker file in `data\` beside `herdr-resume.ps1`,
  one per such tab, since no shell was left to delete it. Now each time a
  Claude Code session starts or opencode shows a conversation, the markers of
  terminals Herdr no longer has are deleted, including those earlier copies
  left. Replace the installed `herdr-resume.cs` and `herdr-resume.test.ps1`
  and compile `herdr-resume.exe` again as step 7 says. The 2026-12-08 zips
  were replaced the same day with ones that carry this entry; a copy without
  it is the earlier one.
- **Ctrl+V image paste in Claude Code (new, optional).** Claude Code on
  Windows pastes a clipboard image with Alt+V; Herdr hands it Ctrl+V, which
  it ignores. `paste/paste-custom/`, a Herdr mod bound to Ctrl+V in the
  `Herdr-Custom` layout only, sends Alt+V in a Claude Code tab when the
  clipboard holds no text, and otherwise does what Ctrl+V did before. Other
  layouts and everything outside Herdr keep their Ctrl+V. Installing it edits
  `keys.json`, which stops Herdr from updating that file, so the mod rebuilds
  it after each Herdr update from the new default plus the edited lines. It
  is the person's choice: explain it and ask, as `HANDOFF.md` step 10 and
  `paste/DESIGN.md` say, then install it only if they want it. Checked with
  real key presses on a Windows 11 machine, the update reproduced there.
  An earlier install is offered it as "Updating an earlier install" item 8
  says. The 2026-12-07 zips were replaced that day with ones that already
  carried this mod; a copy whose `CHANGELOG.md` lists it under 2026-12-07
  is one of those.
- **The auto-resume test leaves nothing in `%TEMP%`.** It removed its folder
  half a second after ending its test core, while shells under it were still
  ending, and left their empty folders behind, one set per run. It now waits
  for them, and a folder it cannot remove fails the run. Replace the
  installed `herdr-resume.test.ps1`; the `hrt-*` folders earlier runs left in
  `%TEMP%` can be deleted.
- **Smaller fixes to the instructions.** Step 6 shows the theme value (a
  preset's name or a theme file's name without `.json`: `"theme":
  "vira-graphene"` for the example); the ground rules name the backup folder;
  steps 2 and 3 cover opencode; the notification step no longer points at a
  list that does not exist; step 7 says to use `CLAUDE_CONFIG_DIR`'s folder
  in its commands and hook when that variable is set; update items say
  "update item N" where they mean the update list; the auto-resume design
  lists the Windows suite's own scenarios. An earlier install by a person
  who used opencode in the TUI: if the `herdr` program is still there, run
  `herdr integration status` and remove its `opencode` integration as step
  3 says. Nothing else to change in an existing install.

## 2026-12-07

- **Start menu shortcut renamed (changed).** The shortcut that carries the
  notifications' app id is now `Herdr Notifier.lnk` (was `Herdr 알림.lnk`),
  the name the macOS notifier app has. Banners and Settings > Notifications
  still show Herdr, from the app id's `DisplayName`. To update an earlier
  install, copy `notify/toast-custom/install-shortcut.ps1` over the
  installed one and run it: it makes the new shortcut and deletes the old
  one. The notification settings stay, since they belong to the app id.

## 2026-12-06

- **No PowerShell per event (changed).** Claude Code's SessionStart hook is
  now `herdr-resume.exe mark claude`, a program compiled at install from
  `resume/herdr-resume.cs` with the `csc.exe` that ships with Windows,
  instead of `pwsh -File herdr-resume.ps1 mark claude`. The notification mod
  posts and removes through `herdr-toast.exe`, now built against Windows' own
  WinRT metadata, instead of `toast.ps1` under Windows PowerShell 5.1, which
  this bundle no longer needs. On a Windows 11 machine the hook went from
  about 450 ms to 30 ms per session start, and a notification call from
  about 220 ms to 25 ms. To update an earlier install:
  - Copy `resume/herdr-resume.cs`, `herdr-resume.ps1` and
    `herdr-resume.test.ps1` over the installed ones (`mark` moved out of the
    script), compile `herdr-resume.exe` beside them, and change the
    `SessionStart` hook command, both as `resume/DESIGN.md` "Install &
    wiring" shows.
  - In the mod folder, replace `main.js` and `herdr-toast.cs`, rebuild
    `herdr-toast.exe` with the command in `notify/DESIGN.md` "Install" step
    2 (the click handler is the same program, so the registry stays as it
    is), and delete `toast.ps1`.
  - Run the suite and `notify/DESIGN.md` "Install" step 4.
- **opencode auto-resume (new).** opencode 2.x conversations reopen after a
  reboot too: `resume/opencode/herdr-resume/tui.js` records the conversation
  the TUI shows with `herdr-resume.exe mark opencode`, and the shell reopens
  it with `opencode --session <ID>`. For a person who uses opencode 2.x,
  install it as `resume/DESIGN.md` "Install & wiring" says. Checked with a
  real opencode 2.4.5 TUI and one real reboot, where two Claude Code tabs and
  one opencode tab came back as shells and reopened their conversations.
- **Suite (changed).** `Lose` now waits until every killed process is gone
  before starting the core again, and a loss that cannot start it stops the
  suite with a FATAL line and exit code 1 (the change `resume/DESIGN.md`
  listed under "Not in the Windows code yet"). New scenarios: running the
  profile again in a terminal that was not lost reopens nothing (`p2`), the
  core restarts only after the killed processes are gone (`l1`, `l2`), and
  opencode is recorded and reopened (`o1`, `o2`, `r19`). The second
  simulated loss (`Lose -Tree`) now ends the core before the holders' trees:
  ending the whole tree at once let the core outlive the shells on hc 0.1.23
  and record them as exited rather than lost, so they did not come back and
  `s1`/`s3` failed now and then; `l3` checks that they come back as shells.
- **Lost log lines (fixed).** Shells that reopen together after a reboot
  write `log.txt` at the same moment, and Windows refuses the second writer,
  so a line went missing without a word. `herdr-resume.ps1` and
  `herdr-resume.cs` now retry for up to half a second and print to stderr if
  the write still fails.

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
  scroll-wheel tab switching. Minimum Herdr version is now 0.1.19; the new
  `sheet-tabs-custom` edit was tested on macOS and has not been verified on
  Windows yet (`HANDOFF.md`, `tabbar/TABBAR.md`).
- **WSL local mode in 0.1.19 (note).** Herdr 0.1.19 lets Windows run "This
  computer" directly inside a WSL distribution under Settings > Machines
  (#872), in addition to attaching WSL as a separate machine. When WSL local
  mode is enabled, local terminals, `hc`, and local mod `exec()` run inside
  Linux WSL rather than Windows PowerShell, so this bundle's Windows
  PowerShell auto-resume and WinRT notifications do not apply in WSL mode
  (`HANDOFF.md`, `resume/DESIGN.md`, `notify/DESIGN.md`).
- **Public repository and GitHub Issues / PR feedback (changed).** Updated
  bundle wording for `https://github.com/shyo21/herdr-custom`, and replaced
  the old Windows feedback zip workflow with a shared `FEEDBACK.md` (included
  in both macOS and Windows bundles). It leaves issue/PR format flexible
  (with a short optional template) while requiring personal-data scrubbing
  and explicit user permission before opening a GitHub Issue or optional
  linked PR, with manual fallback (`README.md`, `HANDOFF.md`, `FEEDBACK.md`).
- **Unified bundle layout (changed).** Aligned the Windows bundle layout 1:1
  with macOS: renamed `auto-resume/` to `resume/`, flattened the nested
  `windows/` folders (`resume/` and `notify/toast-custom/`), folded both
  `WIRING.md` files into `resume/DESIGN.md` and `notify/DESIGN.md`, dropped
  the 7 macOS `reference/` files from the Windows zip, and added the
  PowerShell `hc send` form directly in `skill/herdr/SKILL.md` (all Windows
  code files moved unchanged).

## 2026-12-02

- **Windows test to-do (new).** On herdr-core 0.1.23 the macOS suite's
  simulated reboot started the core right after killing it; that start hung
  about 10 s and failed, and every check after the loss failed. The macOS
  suite was fixed (`auto-resume/reference/herdr-resume.test.sh`). The same
  change to `herdr-resume.test.ps1` is now listed under "Not in the Windows
  code yet" in `auto-resume/DESIGN.md`: make it, run the suite on Windows,
  and report it in the feedback. Whether the Windows core hangs the same
  way is not known.
- **OSC 7577 (note).** From herdr-core 0.1.23 a lost terminal comes back
  running the resume command its program reported over OSC 7577, if it
  reported one; on Windows that needs PowerShell and an unelevated core.
  Claude Code and opencode report none, so their terminals still come back
  as empty shells and auto-resume works as before (`auto-resume/DESIGN.md`,
  "Herdr behaviour it relies on").

## 2026-11-17

- **Windows code that ran on Windows (new).** A Windows 11 install sent back
  its auto-resume and notification builds with a report. They are now in
  this folder as `auto-resume/windows/` and `notify/windows/`, and a first
  install installs them instead of writing code from the designs
  (`HANDOFF.md` steps 7 and 8). Their comments were translated, the mod's
  header comment now names the click handler it really uses, and one line
  of the mod puts back the bundle's behaviour for finished agents, which
  that person had changed by choice; that line has not run as written. The
  tab bar edits ran there unchanged. What has not been verified on Windows
  yet is listed in "The Windows build" of each design; check those with the
  person. A later macOS change the Windows code needs too will be listed
  there under "Not in the Windows code yet", for you to make and test on
  Windows, rather than written into `windows/` untested.
- **An earlier Windows build is replaced.** A build an agent wrote from the
  designs is replaced by the code in `windows/`, keeping only what the
  person changed by choice (`HANDOFF.md`, "Updating an earlier install",
  step 5). What it got wrong, found on that machine:
  - With Fast Startup, the Windows default, `LastBootUpTime` does not change
    across a shutdown, so it cannot tell a reboot. Identify each process by
    its pid and start time instead, the `procStart` value in
    `sessions\<pid>.json` (`auto-resume/DESIGN.md`).
  - `hc` writes UTF-8: set `[Console]::OutputEncoding` to UTF-8 around every
    `hc` call, or Korean folder names break.
  - Splat the reopen command's arguments from a variable. `& $cmd @(...)`
    passes them as one string, and the reopen fails after a real reboot. A
    test stub for `claude` must be a script started like npm's `claude.ps1`
    to catch this.
  - A forced end leaves exit code 1 on Windows; the keep-or-clear rule needs
    only "0 or not 0".
  - Notifications need an app id with a Start menu shortcut, and a click
    needs protocol activation with a compiled handler (a script host was
    refused) that works around the foreground lock. The WinRT code runs on
    Windows PowerShell 5.1, started with `-File` and separate arguments
    (`notify/DESIGN.md`).
- **Update steps.** Moving the notification mod to a new folder now
  includes the registry values and the line in `main.js` that hold its path,
  and `notify/DESIGN.md` says what to look for when checking the
  `checking()` guard.
- **The skill under PowerShell.** `HANDOFF.md` step 5 gives a PowerShell form
  of the skill's `env -u HC_TERMINAL_ID hc send` line, for a command tool
  that runs PowerShell; that form has not run on Windows yet.
- **Mark of the Web.** Scripts copied out of this folder may be refused by
  PowerShell's `RemoteSigned` policy; the ground rules of `HANDOFF.md` say
  how to check and unblock them.
- **Feedback.** Ask the person their checks before writing the report;
  Windows interface ids written into code may stay through the personal
  value search; put a `.diff` against this folder's copy beside each code
  file (`FEEDBACK.md`).

## 2026-11-16

- **Agents open tabs without moving the view.** The earlier skill opened a
  tab and then put the person's view back on the tab they were on. Now it
  opens the tab with `--focus false`, so the view never leaves, and says
  which space and tab number it is. The view moves only when the person, in
  their own message asking for the new session, asked to see it right away.
  `--focus` exists from Herdr 0.1.16, so the app must be 0.1.16 or newer
  (`skill/herdr/SKILL.md`).
- **Notification build and layout renamed.** On the source Mac the mod
  `system-toast` is now `toast-custom`, its shared state key
  `toast-custom.posted`, and the layout `Herdr-Notification` is now
  `Herdr-Custom`: the layout became the home for every local change, not only
  notifications. Carry the same names into the person's Windows build
  (`notify/DESIGN.md`, `notify/reference/`).
- **Checking the notification mod.** On the source Mac, `herdr-app check` on
  the mod sometimes left an empty notification (about one run in ten). The
  mod now returns at once while `checking()` is true; add the same guard to
  the Windows build (`notify/DESIGN.md`).
- **Tab bar (new).** From Herdr 0.1.16 the tab bar shows an agent's
  session title instead of the number on an unnamed tab and on the tabs the +
  menu opens, and scrolling over it switches tabs. `tabbar/` makes three
  changes, all applied without asking: numbers, + menu agent tabs that open
  unnamed, and no tab switching by scrolling (`tabbar/TABBAR.md`). Tested on macOS only.
- **The theme is the person's choice.** Tastes differ, so the settings
  snippet no longer sets `theme`. Ask the person which theme they want: an
  app preset, the theme of the terminal they use now, or the included Vira
  Graphene, which is now only an example. Leave an already installed theme as
  it is (`settings/`). The theme is the one thing the bundle asks the person
  to choose; everything else is applied as written.
- **Feedback for the sender (new).** At the end of an install or an update,
  ask the person whether you may make a report for the sender: how each
  feature was built on Windows, which of the bundle's guesses held, tests,
  and the final code, with personal values removed and their own additions
  left out. Make it only on a yes; they send it themselves (`FEEDBACK.md`,
  `HANDOFF.md` step 11).
- **Install and update steps.** An update now starts with Herdr itself,
  keeps backups outside `~/.claude/skills` (a copy there loads as a second
  skill), merges settings instead of replacing them, removes the old
  notification build's leftovers before deleting it, and writes the renamed
  layout as a copy before switching to it. Step 2 moves this conversation out
  of the TUI too; step 7 kills only the test core, by PID. A notification
  click may only focus an agent's tab, and notice text never goes into a
  command string (`HANDOFF.md`, `notify/DESIGN.md`, `tabbar/TABBAR.md`).
- **Audience.** The whole bundle is for the agent the person hands it to;
  `README.md` and this file are now in English like the rest.

## 2026-11-12

- **Auto-resume after a reboot.** On the source Mac a software-update restart
  reopened no conversation. Shutdown ends the agents first and leaves their
  shells, which then show a prompt; the earlier design could not tell this
  from the person ending the agent and cleared every resume record. Now a
  record is cleared at the prompt only when the agent exited with code 0;
  after any other exit it is cleared when the next command runs in that tab.
  How a Windows shutdown or update restart ends an agent and its shell has
  not been checked.
- **The same conversation in another tab.** When a conversation that has a
  record is reopened in another tab, the record of the earlier tab, whose
  agent has ended, is cleared. Otherwise ending the conversation in the new
  tab would still reopen it in the earlier tab after a reboot.
- These two changed the "After the agent ends: keep or clear" section, the
  Windows table (now in "The Windows build") and the "Tests" section of
  `auto-resume/DESIGN.md`,
  and the macOS code and tests in `auto-resume/reference/`. Carry the
  difference into the person's Windows build.
- **Shells started before the update** run the old shell code until that tab
  is reopened or the machine reboots once.
- **Skill.** A command an agent sent with `hc send` to a child that came back
  as a shell was wrapped in `<hc from="…">`, which the shell rejected as a
  syntax error. It now sends it unwrapped (`skill/herdr/SKILL.md`).

## 2026-11-11

First bundle.
