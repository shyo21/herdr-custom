# Herdr app migration: agent brief

You are setting up the Herdr desktop app on this Windows machine for the
person you work with. They have been running Claude Code inside the herdr TUI
and want to move to the app, with the setup in this folder. The folder comes
from someone who made the same move on macOS. Everything in it was built and
tested on macOS with zsh; none of it has run on Windows. Treat it as a
reference to adapt, verify each step on this machine, and tell the person what
you could not verify.

## Ground rules

- Ask the person before anything that is hard to undo: ending running TUI
  sessions, uninstalling the TUI or its integrations, deleting files or
  folders. Look at a target before deleting it.
- Once the app is installed, read the manuals it prints, `hc --skill` and
  `herdr-app --skill`, and prefer them where this folder disagrees. The one
  exception is the space and tab-naming rule in the skill (step 5), which is a
  deliberate override of the manual.
- Do not stop or restart the person's Herdr app or core while they work in it
  without asking. Test on an isolated core instead (step 7).
- Talk to the person in their language. This brief is in English only because
  you are its reader.

## Updating an earlier install

If the person set this up from an earlier copy of this folder, do this
instead of the steps below. `CHANGELOG.md` lists what changed, by date.

1. Skill and settings: compare the installed copies with this folder's (steps
   5 and 6), tell the person which differ and why, keep a copy of each before
   replacing it, and carry over any edit someone made to the installed copy.
2. Auto-resume and notifications are the person's own Windows builds. Apply
   the changes `CHANGELOG.md` lists to them. If the person still has the
   earlier folder, a diff of the two folders shows the exact lines. Add the
   new scenarios to the Windows tests and show that each new guard matters
   by removing it, as step 7 says.
3. Shells started before the update run the old code until they restart. Ask
   the person to reopen those tabs or reboot once.
4. Report what you changed and how you verified it.

## Steps

1. **Install the app.** Run the installer from https://herdr.dev/download/ in
   PowerShell:

   ```powershell
   powershell -c "irm https://releases.herdr.dev/app/install.ps1 | iex"
   ```

   It adds a Start menu entry and sets up herdr-core (`hc`) itself. Ask the
   person to open the app, then confirm with `herdr-app status` and
   `hc server status`. On Windows `hc server status` never starts a core, so
   a missing core means the app is not open yet.

2. **Move running work.** The app and the TUI do not share agents, and there
   is no session transfer. Conversations stay on disk: the person ends a TUI
   session, opens an app tab in the same folder, and runs
   `claude --resume <session id>` (or picks it from `claude --resume`). Walk
   them through it; do not end their sessions yourself.

3. **Clean up the TUI's Claude Code pieces.** Ask first.
   - `herdr integration status`, then `herdr integration uninstall claude`.
     Do this while the `herdr` binary still exists; afterwards the command is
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

5. **Skill.** Copy `skill/herdr/` to `~/.claude/skills/herdr/`. It fires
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
     `resume.*` labels. Those labels exist only once step 7 is done.

6. **App settings.** Merge `settings/settings-snippet.json` into the app's
   `settings.json` and copy `settings/themes/vira-graphene.json` into the
   `themes/` folder beside it. The app manual gives the settings folder
   (`~/.config/herdr-app` on macOS). The app applies `settings.json` on save.
   Tell the person what each value does:
   - `telemetry: false`: the default sends usage counts (version, OS, agent
     kinds, tab counts) once a day.
   - `theme`, `font`: the theme file and the step 4 font.
   - `font_ligatures: true`: draws `->` and the like as ligatures; the
     default is off.

   On macOS the sender also turned off font smoothing for the app; that is a
   macOS setting with no Windows counterpart.

7. **Auto-resume.** Build it as `auto-resume/DESIGN.md` describes, adapted to
   PowerShell. Read the whole document first; its "Windows changes" table
   lists every macOS-only piece. Test on an isolated core (`HC_SESSION`),
   simulating a lost terminal by killing that core, and show that each guard
   matters by removing it and watching its scenario fail. Then ask the person
   for one real reboot.

8. **Notifications.** Build them as `notify/DESIGN.md` describes: a mod that
   sends Herdr's notices to Windows notifications instead of the in-window
   toast, stays quiet while Herdr is in front, and clears what piled up when
   the person comes back. The decision logic in `notify/reference/main.js`
   uses only the Herdr mod API; replace the macOS notifier calls. Verify with
   `notify/fake-agent.ps1` while the person watches the screen.

9. **Report.** Tell the person what you did, what you verified and how, and
   what only they can check:
   - In Claude Code inside the app, Ctrl+V pastes a clipboard image. The app
     manual says Ctrl+V on Windows pastes clipboard text, so this may differ
     from macOS, where it worked as is.
   - Ctrl+C reaches the program while the Korean IME is on. It did on macOS.
   - The tab and font look right.
   - After a reboot, the sessions they had open come back.
   - With Herdr in front a finished agent only makes a sound; with another
     app in front a notification appears, and it is gone after coming back to
     Herdr; clicking one lands on that agent's tab.

## Done when

- The app runs with the theme and font, and the person has seen it.
- The skill is in place, and a fresh Claude Code session asked to open a tab
  in some repository opens it, unnamed, in that repository's space and puts
  the person's view back (if the person kept the rule).
- Auto-resume passes its tests on an isolated core, and one real reboot
  reopened the person's sessions.
- Notifications behave as `notify/DESIGN.md` describes, checked with the fake
  agent and by the person.
- The TUI's Claude Code integration is gone, and no hook in
  `settings.json` points at a missing script.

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
  relying on the keep-or-clear rule in `auto-resume/DESIGN.md`.
- Out of the box, app notifications are a sound and an in-window toast only,
  and the toast cannot be turned off; step 8 replaces the toast.
- WSL can be attached as a separate machine:
  `hc machine add --via 'wsl.exe -d Ubuntu -e sh -c' --name wsl`.
