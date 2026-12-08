# Herdr app migration: agent brief

You are setting up the Herdr desktop app on this Windows machine for the
person you work with. They have been running coding agents (Claude Code,
maybe opencode) inside the herdr TUI and want to move to the app, with the
setup in this folder. The folder comes from someone who made the same move on
macOS. Its Windows code (`resume/`, `notify/toast-custom/`, `paste/`) and the
tab bar ran on Windows 11 machines: install that code as it is, change only
what this machine needs, and report what you changed. Each design lists what
has not been verified on Windows yet; check those with the person.
The rest was built and tested on macOS: verify each step on this machine, and
tell the person what you could not verify.

## Ground rules

- Ask the person before anything that is hard to undo: ending running TUI
  sessions, uninstalling the TUI or its integrations, deleting files or
  folders. Look at a target before deleting it.
- Merge into existing files (`~/.claude/settings.json`, the PowerShell 7
  profile, opencode's `cli.json`, the app's `settings.json` and `keys.json`);
  never overwrite them. Keep a copy of each before the first edit, in one
  dated folder outside `~/.claude/skills`, such as
  `~/herdr-backup-<YYYY-MM-DD>/`.
- Once the app is installed, read the manuals it prints, `hc --skill` and
  `herdr-app --skill`, and prefer them where this folder disagrees. The one
  exception is the skill's rule for spaces, tab names and the person's view
  (step 5), which is a deliberate override of the manual.
- Do not stop or restart the person's Herdr app or core while they work in it
  without asking. Test on an isolated core instead (step 7).
- Scripts in this folder may carry Windows' Mark of the Web when the folder
  came through a browser or a messenger, and PowerShell 7's default
  `RemoteSigned` policy refuses to run such a script unsigned. Check each
  script you install or run from here, `notify/fake-agent.ps1` included
  (`Get-Item <file> -Stream Zone.Identifier`); if it
  carries the mark, tell the person and run `Unblock-File` on it. Not seen
  on Windows yet: earlier installs wrote their own scripts.
- Talk to the person in their language. This brief is in English only because
  you are its reader.
- If the install or an update fails, or the person stops it partway, still
  offer step 12 (`FEEDBACK.md`) at that point: a report of what broke helps
  improve the repository most.

## Updating an earlier install

If the person set this up from an earlier copy of this folder, do this
instead of the steps below. `CHANGELOG.md` lists what changed, by date.

1. **Herdr first.** If `herdr-app --version` is older than 0.1.19, update it
   before anything else: the rebuilt `Herdr-Custom` layout (`sheet-tabs`,
   `sheet-side`, `sheet-pane`) and unnamed `+` menu agent tabs need 0.1.19.
   An update restarts the app; ask the person first, as the ground rules say.
   Afterwards compare the `Herdr-Custom` layout (`Herdr-Notification` in a
   copy older than 2026-11-16) and the tab bar clone with the shipped ones
   (see "Notes from macOS").
2. **Back up.** Copy every installed file you will replace or delete into
   one dated folder outside `~/.claude/skills`, such as
   `~/herdr-backup-<YYYY-MM-DD>/`, and export the HKCU registry keys a
   notification build registered (`reg export`). A copy left under
   `~/.claude/skills/` loads as a second skill.
3. **Skill:** replace `~/.claude/skills/herdr/` with `skill/herdr/`,
   carrying over any edit someone made to the installed copy. Tell the person
   what changed, from `CHANGELOG.md`.
4. **Settings:** merge, never replace. Keep the installed theme (the theme
   is the person's choice, step 6; tell them they can switch it) and the font
   name Windows registered; take only keys the snippet adds.
5. **Auto-resume and notifications.** Find out which copy the person had: if
   they still have the earlier folder, its `CHANGELOG.md`; otherwise the
   installed builds tell. A `system-toast` mod folder in the app home marks a
   copy older than 2026-11-16, an auto-resume build that clears records at
   the prompt whatever the exit code marks one older than 2026-11-12, and
   installed files that match this bundle's `resume/` and
   `notify/toast-custom/` code apart from comments and the person's own
   changes mark a copy from 2026-11-17 on.
   - **Installed from the verified Windows build (2026-11-17 or later):**
     apply the changes `CHANGELOG.md` lists for dates newer than their copy.
   - **Written by an agent from the designs (older copies):** replace both
     builds with this folder's `resume/` and `notify/toast-custom/` code,
     which ran on a Windows machine, instead of patching them. For a copy
     older than 2026-11-16,
     first remove the notifications the old build still tracks: the ids
     under `system-toast.posted` in the app home's `shared.json`, with the
     old build's own removal, while it is still installed; the new build
     does not know them, and Herdr owns `shared.json`, so leave the stale
     key there. Then install as steps 7 and 8 say, over the same places,
     with update item 2's backup kept. Ask the person which of the old builds'
     behaviours they changed by choice, re-apply only those, and report each
     as "changed by the user's choice". Run the suite and the notification
     checks as steps 7 and 8 say.
6. **From a copy older than 2026-11-16**, finish the move to the new names
   once update item 5 has installed the notification build in
   `mods/toast-custom/`:
   - Write `layouts/Herdr-Custom.json` as a copy of the old layout file
     (`Herdr-Notification.json`) with both `system-toast` references changed
     to `toast-custom`. Switch with
     `herdr-app do layout.switch '{"name":"Herdr-Custom"}'` and confirm with
     `herdr-app status`.
   - Only then delete the old layout file and the `system-toast` mod folder,
     and check that no registry value still points into that folder (the
     protocol command and `IconUri`, "The Windows build" in
     `notify/DESIGN.md`).
   - Do step 9.
7. **From a copy older than 2026-12-04** (or when `mods\tabs-custom\` or
   `mods\new-menu-custom\` exist), move `Herdr-Custom` onto the 0.1.19
   sheet layout:
   - Make `sheet-tabs-custom` as step 9 (`tabbar/TABBAR.md`) says.
   - Replace `<app home>\layouts\Herdr-Custom.json` with a fresh clone of
     0.1.19's `main.json` (having backed up the old copy in update item 2; add
     `"cloned_from": {"name": "main", "version": "0.1.19"}`), then apply
     `"toast": "toast-custom"` at the root, append the zero-size
     `notify-watch` block to `work`, and point block `"id": "tabs"` at
     `"sheet-tabs-custom"`.
   - Switch with `herdr-app do layout.switch '{"name":"Herdr-Custom"}'` and
     confirm `herdr-app status` shows `"layout": "Herdr-Custom"` with no
     errors; only then delete old `mods\tabs-custom\` and
     `mods\new-menu-custom\`.
8. **From a copy older than 2026-12-08**, the optional Ctrl+V image paste
   mod is new: offer it as step 10 says, and install it only if the person
   chooses it. Skip this when the app home already has `mods\paste-custom\`:
   the 2026-12-07 zips were replaced that day with ones that carried the mod,
   and the person may have installed it from there.
9. Shells started before the update run the old code until they restart. Ask
   the person to reopen those tabs or reboot once.
10. Report what you changed and how you verified it, then do step 12, as at
   the end of a first install.

## Steps

1. **Install the app.** Run the installer from https://herdr.dev/download/ in
   PowerShell:

   ```powershell
   powershell -c "irm https://releases.herdr.dev/app/install.ps1 | iex"
   ```

   It adds a Start menu entry and sets up herdr-core (`hc`) itself. Ask the
   person to open the app, then confirm with `herdr-app status` and
   `hc server status`. On Windows `hc server status` never starts a core, so
   a missing core means the app is not open yet. This setup needs
   Herdr 0.1.19 or newer; `herdr-app --version` shows it.

2. **Move running work.** The app and the TUI do not share agents, and there
   is no session transfer. Conversations stay on disk: the person ends a TUI
   session, opens an app tab in the same folder, and runs
   `claude --resume <session id>` (or picks it from `claude --resume`;
   `opencode --session <id>` for opencode). Walk
   them through it; do not end their sessions yourself. This conversation
   too: if it runs inside the TUI, ask the person to end it and resume it in
   an app tab, in this folder, before step 3 removes the TUI. Only in an app
   tab does auto-resume (step 7) bring it back after a reboot.

3. **Clean up the TUI.** Ask first.
   - `herdr integration status`, then `herdr integration uninstall claude`
     (and `opencode` if installed). Do this while the `herdr` binary still
     exists; afterwards the command is
     gone. Check `~/.claude/settings.json` afterwards: no hook may point at a
     deleted script, or every session start reports a hook error.
   - If the TUI's `herdr` skill was installed with the skills CLI, remove
     `~/.claude/skills/herdr` and its `herdr` entry in
     `~/.agents/.skill-lock.json`. This must happen before step 5, which puts
     the new skill at the same path.
   - Uninstall the TUI program and its config folder only when the person
     says they no longer need it. The app does not use either.

4. **Font.** Install D2Coding Nerd Font from the Nerd Fonts releases (the
   D2Coding set; a per-user install is enough). It holds Latin, Hangul and the
   Nerd Font icons, and its Hangul is drawn two cells wide, so Korean text
   shows no gaps. The app reads the font list only at start: ask the person to
   restart the app afterwards. On macOS the family name was
   `D2KodingLigature Nerd Font Mono`; check the name Windows registers.

5. **Skill.** Put `skill/herdr/` at `~/.claude/skills/herdr/`; if something
   is still there (a TUI skill installed some other way), back it up outside
   `~/.claude/skills` and empty the folder first. It fires
   whenever a request involves another session, terminal or agent, and points
   the agent at the two manuals. Tell the person about its two extra rules:
   - One space per repository, named after it. An agent opens a tab in the
     space of the repository the tab starts in (a worktree counts as its
     repository), creating that space when it is missing. It opens the tab
     without moving the person's view (`--focus false`) and says which space
     and tab number it is. The view moves only when the person, in their own
     message, asked to see the new tab right away. Tabs stay unnamed: they
     show their number with step 9's tab bar, and the agent's session title
     with the one Herdr ships. The app manual says to name every space
     and tab; this rule overrides it.
   - After a reboot, a parent reopens its `hc run` children from the
     `resume.*` labels. Those labels exist only once step 7 is done.
   - The skill lists both the POSIX (`env -u HC_TERMINAL_ID hc send …`) and
     PowerShell (`& { $k = $env:HC_TERMINAL_ID; … }`) forms for unwrapped
     `hc send`. The PowerShell form has not run on Windows yet: confirm the
     text arrives without an `<hc from="…">` wrapper, and share what you used
     in feedback.
   - The skill also lists opencode among what reopens. That holds here once
     step 7 installs the opencode plugin, for a person who uses opencode 2.x.

6. **App settings.** Merge `settings/settings-snippet.json` into the app's
   `settings.json`. The app manual gives the settings folder
   (`~/.config/herdr-app` on macOS). The app applies `settings.json` on save.
   Tell the person what each value does:
   - `telemetry: false`: the default sends usage counts (version, OS, agent
     kinds, tab counts) once a day.
   - `font`: the step 4 font, under the family name Windows registered, which
     may differ from the snippet's macOS name.
   - `font_ligatures: true`: draws `->` and the like as ligatures; the
     default is off.

   The theme is the person's choice; tastes differ, so this folder sets
   none. Ask which they want: one of the app's presets (`graphite`, `ink`,
   `moss` are dark, `paper` is light), the shipped `atom-one-dark`, the theme
   they use in their terminal today (Windows Terminal, for one), or
   `settings/themes/vira-graphene.json`, the one the source Mac uses.
   Settings has a theme picker that applies at once, so they can try them. A
   theme brought over from their terminal becomes `themes/<name>.json` beside
   `settings.json`, in the format the app's installed guide (`AGENTS.md` in
   the app home) gives (background, foreground, selection, cursor and 16 ANSI
   colors); `vira-graphene.json` is an example of that format. Put the choice
   in `settings.json` as `theme`, copying a theme file into `themes/` first
   when it is one. The value is a preset's name or a theme file's name
   without `.json`: `"theme": "vira-graphene"` for the example.

   On macOS this setup also turns off font smoothing for the app; that is a
   macOS setting with no Windows counterpart.

7. **Auto-resume.** Install the Windows build in `resume/`. Read
   `resume/DESIGN.md` first: what it does, "Install & wiring", and what is not
   verified yet.
   - It needs PowerShell 7 (`pwsh`) as the shell of Herdr's terminals: the
     profile lines, the shell's decisions and the suite run there. The
     SessionStart hook is a compiled program and starts no PowerShell.
     Windows ships only
     Windows PowerShell 5.1. Check that `pwsh` exists and that a new Herdr
     tab shows 7.x in `$PSVersionTable.PSVersion`. If not, tell the person
     and stop this step: installing PowerShell 7 or changing Herdr's shell is
     their call, and the build has not run on 5.1.
   - Put `herdr-resume.cs`, `herdr-resume.ps1`, `profile.ps1` and
     `herdr-resume.test.ps1` from `resume/` in `~/.claude/herdr-resume/`, or
     under `$env:CLAUDE_CONFIG_DIR` instead of `~/.claude` when that variable
     is set; the profile lines look there. Then use that folder in place of
     `~/.claude` in the commands below and in the hook. Compile
     `herdr-resume.exe` there with the `csc.exe` that ships with Windows, as
     "Install & wiring" shows.
   - If the person uses opencode 2.x, install `resume/opencode/herdr-resume/`
     as "Install & wiring" says.
   - Add the profile lines and `hooks.SessionStart` entry given in
     `resume/DESIGN.md` ("Install & wiring"): the lines at the very end of
     the PowerShell 7 profile (`$PROFILE.CurrentUserCurrentHost`), and the
     hook entry in that folder's `settings.json`, with `<home>` written with
     forward slashes (`C:/Users/<name>`; a backslash breaks the JSON string).
   - In a Herdr terminal, run
     `pwsh -NoProfile -File "$HOME/.claude/herdr-resume/herdr-resume.ps1" backfill`
     once: it records the Claude Code sessions already running.
   - Run the suite,
     `pwsh -NoProfile -File "$HOME/.claude/herdr-resume/herdr-resume.test.ps1"`.
     It needs the profile lines in place, and runs on its own core
     (`HC_SESSION`) and its own `CLAUDE_CONFIG_DIR`. If you ever kill a core
     by hand, find its PID with `hc server status --json` under that
     `HC_SESSION`; never kill by process name, which takes the person's core
     and this conversation with it.
   - If you change the code, add a scenario for the change to the suite and
     check that it fails without the change.
   - Shells opened before this step, this conversation's included, have no
     prompt hook: an agent quit there keeps its record and would reopen
     after the reboot. Ask the person to reopen those tabs first.
   - Make the changes that design lists under "Not in the Windows code yet",
     with a scenario each in the suite.
   - Work through the "Not verified on Windows yet" list of that design with
     the person, the real reboot included: the reopen has not been through a
     real reboot since its last fix.

8. **Notifications.** Install `notify/toast-custom/` as the "Install" section
   of `notify/DESIGN.md` says: a mod that sends Herdr's notices to Windows
   notifications instead of the in-window toast, stays quiet while Herdr is
   in front, and clears what piled up when the person comes back. It writes
   the registry, so ask the person first. Its program is compiled with the
   `csc.exe` that ships with Windows; only the shortcut script needs
   PowerShell 7, as step 7 does. Verify with `notify/fake-agent.ps1` while the
   person watches the screen ("Verify" in that document), then work through
   its "Not verified on Windows yet" list with the person, if it names any.

9. **Tab bar.** Follow `tabbar/TABBAR.md` to create `sheet-tabs-custom`
   with all three of its changes: numbers instead of session titles on
   unnamed tabs, no hover tooltip on the active tab, and no tab switching by
   scrolling over the tab bar. They are part of this setup, not choices to
   ask about. Since Herdr 0.1.19 the shipped `+` menu already opens agent
   tabs unnamed, so no `+` menu clone is needed. The mod uses only the Herdr
   mod API. On a Windows 11 machine a person saw the numbers, no hover
   tooltip and no tab switching by scrolling; check them with the person
   too, and the `+` menu's agent tabs, which were not looked at there.

10. **Ctrl+V image paste (optional, ask).** Claude Code on Windows pastes a
   clipboard image with Alt+V, not Ctrl+V. `paste/DESIGN.md` describes an
   optional mod that makes Ctrl+V do it inside Herdr, leaving Claude Code
   outside Herdr as it is. Explain it to the person as its "Ask the person"
   section says, with its behaviour and side effects, and install it only if
   they choose it.

11. **Report.** Tell the person what you did, what you verified and how, and
   what only they can check:
   - In Claude Code inside the app, Alt+V pastes a clipboard image, and so
     does Ctrl+V if they chose step 10's mod.
   - Ctrl+C reaches the program while the Korean IME is on. It did on macOS.
   - The theme they chose and the font look right.
   - After a reboot, the sessions they had open come back.
   - With Herdr in front a finished agent only makes a sound; with another
     app in front a notification appears, and it is gone after coming back to
     Herdr; clicking one lands on that agent's tab.

12. **Feedback via GitHub Issues and optional PR (ask first).** Follow
    `FEEDBACK.md`: ask the person whether to share what held or needed
    adaptation on this Windows machine on GitHub Issues
    (`https://github.com/shyo21/herdr-custom/issues`). Scrub personal values,
    show the prepared content first, and get explicit permission before
    opening the issue or an optional linked PR (or guide manual posting when
    direct posting is unavailable).

## Done when

- The app runs with the theme the person chose and the font, and the person
  has seen it.
- The skill is in place, and a fresh Claude Code session asked to open a tab
  in some repository opens it, unnamed, in that repository's space without
  moving the person's view.
- Auto-resume passes its tests on an isolated core, and one real reboot
  reopened the person's sessions.
- Notifications behave as `notify/DESIGN.md` describes, checked with the fake
  agent and by the person.
- The tab bar behaves as `tabbar/TABBAR.md` describes, checked by the
  person.
- The person was asked about the Ctrl+V image paste mod (step 10); if they
  chose it, its "Verify" checks passed with them.
- The TUI's integrations are gone, and no hook in `settings.json` points
  at a missing script.
- The person was asked about sharing feedback via `FEEDBACK.md` (step 12); if
  they agreed, the sanitized issue was posted with their approval or handed
  over with manual posting instructions.

## Notes from macOS

- Closing the window leaves the terminals running; herdr-core holds them.
- Closing a tab sent the program a hangup and then killed it if it stayed.
  Claude Code cleaned up and exited on the hangup, stopping its background
  tasks. Ctrl+C instead offers to keep background tasks running. Windows
  signals differ, so check this there.
- A macOS software-update restart killed the agents while their shells lived
  on and showed a prompt; the first version took that for the person quitting
  and cleared every record. Check what a Windows shutdown or update restart
  does to an agent and its shell, and what exit code the agent leaves, before
  relying on the keep-or-clear rule in `resume/DESIGN.md`. On Windows so
  far, a forced end left exit code 1, and a shutdown with Fast Startup left
  the records in place; a shutdown's effect on a running agent has not been
  measured there.
- Out of the box, app notifications are a sound and an in-window toast only,
  and the toast cannot be turned off; step 8 replaces the toast.
- The layout clone (`Herdr-Custom`) and the tab bar clone
  (`sheet-tabs-custom`) do not follow later changes to the shipped `main`
  layout and `sheet-tabs` mod. After a Herdr update, compare them with the
  shipped ones and carry the changes over (`tabbar/TABBAR.md` says how for
  the mod).
- From Herdr 0.1.19, Windows Settings > Machines can run "This computer"
  directly inside a WSL distribution, in addition to attaching WSL as a
  separate machine (`hc machine add --via 'wsl.exe -d Ubuntu -e sh -c' --name wsl`).
  When WSL local mode is enabled, local terminals, `hc`, and local mod
  `exec()` commands run inside Linux WSL rather than Windows PowerShell, so
  this bundle's Windows PowerShell auto-resume (`resume/`) and WinRT
  notifications (`notify/toast-custom/`) do not apply in WSL mode.
