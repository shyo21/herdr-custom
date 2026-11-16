# Herdr app migration on macOS: agent brief

You are setting up the Herdr desktop app on this Mac for the person you work
with. They have been running coding agents (Claude Code, maybe opencode)
inside the herdr TUI and want to move to the app, with the setup in this
folder. The folder comes from someone who made the same move on an Apple
Silicon Mac with zsh and Herdr 0.1.15; it was built and tested there. Check
each step on this machine anyway, and tell the person what you could not
verify.

## Ground rules

- Ask the person before anything that is hard to undo: ending running TUI
  sessions, uninstalling the TUI or its integrations, deleting files or
  folders, changing macOS privacy permissions. Look at a target before
  deleting it.
- Merge into existing files (`~/.claude/settings.json`, `~/.zshrc`,
  `~/.config/opencode/cli.json`, the app's `settings.json`); never overwrite
  them. Keep a copy of each before the first edit.
- Once the app is installed, read the manuals it prints, `hc --skill` and
  `herdr-app --skill`, and prefer them where this folder disagrees. The one
  exception is the space and tab-naming rule in the skill (step 7), a deliberate
  override of the manual.
- Do not stop or restart the person's Herdr app or core while they work in it
  without asking. Test on an isolated core instead (step 8).
- Talk to the person in their language. This brief is in English only because
  you are its reader.

## Updating an earlier install

If the person set this up from an earlier copy of this folder, do this
instead of the steps below. `CHANGELOG.md` lists what changed, by date.

1. For each file steps 5, 7, 8 and 9 install or merge, compare the installed
   copy with this folder's. Tell the person which files differ and why, from
   `CHANGELOG.md`. Keep a copy of each before replacing it, and carry over
   any edit someone made to the installed copy instead of dropping it.
2. Run the auto-resume suite before and after, as step 8 says.
3. Shells started before the update keep the old shell code until they
   restart. Tell the person what `CHANGELOG.md` says happens in them, and
   that `exec zsh -l` in an idle tab, or one reboot, ends it.
4. Report what you replaced and how you verified it.

## Steps

1. **Install the app.** `brew install --cask herdr-app` (or the `.dmg` from
   https://herdr.dev/download/). Ask the person to open it; the app installs
   herdr-core itself and links `hc` and `herdr-core` into `~/.local/bin`.
   Confirm with `herdr-app status` and `hc server status`.

2. **Move running work.** The app and the TUI do not share agents, and there
   is no session transfer. Conversations stay on disk: the person ends a TUI
   session, opens an app tab in the same folder, and runs
   `claude --resume <session id>` (or `opencode --session <id>`). Walk them
   through it; do not end their sessions yourself.

3. **Clean up the TUI.** Ask first. The app does not use the TUI's socket or
   config.
   - `herdr integration status`, then `herdr integration uninstall claude`
     (and `opencode` if installed) while the `herdr` binary still exists.
     Afterwards check `~/.claude/settings.json`: no hook may point at a
     deleted script, or every session start reports a hook error.
   - If the TUI's `herdr` skill was installed with the skills CLI, remove
     `~/.claude/skills/herdr` and its `herdr` entry in
     `~/.agents/.skill-lock.json`. This must happen before step 7, which puts
     the new skill at the same path.
   - When the person no longer needs the TUI: `brew uninstall herdr` and
     delete `~/.config/herdr` and `~/.local/state/herdr`.

4. **Font.** `brew install --cask font-d2coding-nerd-font`. It holds Latin,
   Hangul and the Nerd Font icons, and its Hangul is drawn two cells wide, so
   Korean text shows no gaps. The app reads the font list only at start: ask
   the person to restart the app afterwards.

5. **App settings.** Merge `settings/settings-snippet.json` into
   `~/.config/herdr-app/settings.json` and copy
   `settings/themes/vira-graphene.json` into `~/.config/herdr-app/themes/`.
   The app applies `settings.json` on save. Tell the person what each value
   does:
   - `telemetry: false`: the default sends usage counts (version, OS, agent
     kinds, tab counts) once a day.
   - `theme`, `font`: the theme file and the step 4 font.
   - `font_ligatures: true`: draws `->` and the like as ligatures; the
     default is off.

   Optional, ask first: `defaults write dev.herdr.app AppleFontSmoothing -int 0`
   and restart the app. With macOS font smoothing on, strokes are thickened
   and text looks bold; undo with `defaults delete dev.herdr.app AppleFontSmoothing`.

6. **Permissions.** Programs in Herdr terminals run under Herdr Core, so
   macOS privacy permissions (Accessibility, Screen Recording, Full Disk
   Access, as the person needs them) go to
   `~/.local/share/herdr-core/active/Herdr Core.app`, not to `Herdr.app`. The
   person grants them in System Settings; you cannot.

7. **Skill.** Copy `skill/herdr/` to `~/.claude/skills/herdr/`. It fires
   whenever a request involves another session, terminal or agent, and points
   the agent at the two manuals. Tell the person about its two extra rules:
   - One space per repository, named after it. An agent opens a tab in the
     space of the repository the tab starts in (a worktree counts as its
     repository), creating that space when it is missing, then puts the
     person's view back on the tab they were on and says where the new tab
     is. Tabs stay unnamed and show their number. The app manual says to
     name every space and tab; this rule overrides it. If the person wants
     it otherwise, edit or delete the "Which space a tab goes in" section.
   - After a reboot, a parent reopens its `hc run` children from the
     `resume.*` labels that step 8 writes.

8. **Auto-resume.** Read `resume/DESIGN.md` first, then install as its
   "Install layout" section says (script, data folder, shell line, the
   `settings.json` hook, the opencode plugin only if they use opencode 2.x).
   - Run the suite before and after installing:
     `bash resume/herdr-resume.test.sh ~/.claude/herdr-resume/herdr-resume.py`.
     It starts its own core (`HC_SESSION`) and never touches the person's.
     It needs zsh, python3 and `hc`, and ends with "전부 통과".
   - If the person's shell is not zsh (`echo $SHELL`), port the shell
     side and the suite first, as `DESIGN.md` "Porting the shell side"
     says, and run the ported suite.
   - Run the backfill command from `DESIGN.md` once, and tell the person that
     shells and Claude Code sessions opened before the install need a restart
     to be covered.
   - Ask the person for one real reboot when convenient.

9. **Notifications.** Follow `notify/NOTIFY.md`: `terminal-notifier`, the
   `system-toast` mod, and a clone of the main layout that names it. Verify
   with the fake agent it describes; the person watches the screen and checks
   that clicking a banner lands on that agent's tab.

10. **Report.** Tell the person what you did, what you verified and how, and
    what only they can check:
    - Ctrl+C reaches the program while the Korean IME is on, and Ctrl+V
      pastes a clipboard image into Claude Code. Both worked as is on the
      source Mac.
    - The theme and font look right.
    - After a reboot, the sessions they had open come back.

## Done when

- The app runs with the theme and font, and the person has seen it.
- The skill is in place, and a fresh Claude Code session asked to open a tab
  in some repository opens it, unnamed, in that repository's space and puts
  the person's view back (if the person kept the rule).
- The auto-resume suite passes, the backfill recorded the running sessions,
  and one real reboot reopened them.
- Notifications behave as `notify/NOTIFY.md` describes, checked with the fake
  agent and by the person.
- The TUI's integrations are gone, and no hook in `settings.json` points at a
  missing script.

## Notes from the source Mac

- Closing the window leaves the terminals running; herdr-core holds them.
- Closing a tab sends the program a hangup and kills it if it stays. Claude
  Code cleans up and exits on the hangup, stopping its background tasks.
  Ctrl+C instead offers to keep background tasks running.
- Closing a tab also skips the shell's clean-up step, so a few-byte marker
  file stays in `~/.claude/herdr-resume/data/herdr-resume/`. A closed terminal
  never reopens, so it does no harm.
- A macOS software-update restart logs out first and shuts down about a
  minute later. The shutdown kills the agents while their shells live on and
  show a prompt. The first version cleared every record then, and nothing
  reopened; the keep-or-clear rule in `resume/DESIGN.md` is the fix.
- The layout clone made for notifications does not follow later changes to
  the shipped `main` layout; re-clone and redo the two edits when Herdr
  changes it.
