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
  exception is the skill's rule for spaces, tab names and the person's view
  (step 5), which is a deliberate override of the manual.
- Do not stop or restart the person's Herdr app or core while they work in it
  without asking. Test on an isolated core instead (step 7).
- Talk to the person in their language. This brief is in English only because
  you are its reader.
- If the install or an update fails, or the person stops it partway, still
  offer step 11 (`FEEDBACK.md`) at that point: a report of what broke helps
  the sender most.

## Updating an earlier install

If the person set this up from an earlier copy of this folder, do this
instead of the steps below. `CHANGELOG.md` lists what changed, by date.

1. **Herdr first.** If `herdr-app --version` is older than 0.1.16, update it
   before anything else: the new skill passes `--focus false`, which older
   versions refuse. An update restarts the app; ask the person first, as the
   ground rules say. Afterwards compare the `Herdr-Custom` layout and any tab
   bar clones with the shipped ones (see "Notes from macOS").
2. **Back up.** Copy every installed file you will replace into one dated
   folder outside `~/.claude/skills`, such as `~/herdr-backup-<YYYY-MM-DD>/`.
   A copy left under `~/.claude/skills/` loads as a second skill.
3. **Skill:** replace `~/.claude/skills/herdr/` with `skill/herdr/`,
   carrying over any edit someone made to the installed copy. Tell the person
   what changed, from `CHANGELOG.md`.
4. **Settings:** merge, never replace. Keep the installed theme (the theme
   is the person's choice, step 6; tell them they can switch it) and the font
   name Windows registered; take only keys the snippet adds.
5. **Auto-resume and notifications** are the person's own Windows builds.
   Apply the changes `CHANGELOG.md` lists for dates newer than their copy. If
   the person still has the earlier folder, a diff of the two folders shows
   the exact lines. Without it, read the installed builds: a `system-toast`
   mod folder in the app home marks a copy older than 2026-11-16, and an
   auto-resume build that clears records at the prompt whatever the exit
   code marks one older than 2026-11-12. Add the new scenarios to the Windows
   tests and show that each new guard matters by removing it, as step 7 says.
6. **From a copy older than 2026-11-16**, rename the notification build, in
   this order:
   - Remove the notifications the old build still tracks (the ids under
     `system-toast.posted` in the app home's `shared.json`) with the old
     build's removal, while it is still installed. The new build does not
     know them. Herdr owns `shared.json`: leave the stale key there.
   - Put the build in `mods/toast-custom/` with its shared state key changed
     to `toast-custom.posted`, and add the `checking()` guard
     `notify/DESIGN.md` describes.
   - Write `layouts/Herdr-Custom.json` as a copy of the old layout file with
     both `system-toast` references changed to `toast-custom`. Switch with
     `herdr-app do layout.switch '{"name":"Herdr-Custom"}'` and confirm with
     `herdr-app status`; only then delete the old layout file and the
     `system-toast` mod folder.
   - Offer step 9.
7. Shells started before the update run the old code until they restart. Ask
   the person to reopen those tabs or reboot once.
8. Report what you changed and how you verified it, then do step 11, as at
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
   a missing core means the app is not open yet. The skill (step 5) needs
   Herdr 0.1.16 or newer; `herdr-app --version` shows it.

2. **Move running work.** The app and the TUI do not share agents, and there
   is no session transfer. Conversations stay on disk: the person ends a TUI
   session, opens an app tab in the same folder, and runs
   `claude --resume <session id>` (or picks it from `claude --resume`). Walk
   them through it; do not end their sessions yourself. This conversation
   too: if it runs inside the TUI, ask the person to end it and resume it in
   an app tab, in this folder, before step 3 removes the TUI. Only in an app
   tab does auto-resume (step 7) bring it back after a reboot.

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
     with the one Herdr 0.1.16 ships. The app manual says to name every space
     and tab; this rule overrides it. If the person wants it otherwise, edit
     or delete the "Which space a tab goes in" section.
   - After a reboot, a parent reopens its `hc run` children from the
     `resume.*` labels. Those labels exist only once step 7 is done.
   - The skill also lists opencode among what reopens. This folder's Windows
     design covers Claude Code only and ships no opencode plugin, so
     opencode sessions do not reopen here unless you build that part too;
     tell the person.

6. **App settings.** Merge `settings/settings-snippet.json` into the app's
   `settings.json`. The app manual gives the settings folder
   (`~/.config/herdr-app` on macOS). The app applies `settings.json` on save.
   Tell the person what each value does:
   - `telemetry: false`: the default sends usage counts (version, OS, agent
     kinds, tab counts) once a day.
   - `font`: the step 4 font.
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
   when it is one.

   On macOS the sender also turned off font smoothing for the app; that is a
   macOS setting with no Windows counterpart.

7. **Auto-resume.** Build it as `auto-resume/DESIGN.md` describes, adapted to
   PowerShell. Read the whole document first; its "Windows changes" table
   lists every macOS-only piece. Test on an isolated core (`HC_SESSION`),
   simulating a lost terminal by killing that core: find its PID with
   `hc server status --json` under the test's `HC_SESSION`, as the reference
   suite does, and never kill by process name, which takes the person's core
   and this conversation with it. Show that each guard
   matters by removing it and watching its scenario fail. Then ask the person
   for one real reboot.

8. **Notifications.** Build them as `notify/DESIGN.md` describes: a mod that
   sends Herdr's notices to Windows notifications instead of the in-window
   toast, stays quiet while Herdr is in front, and clears what piled up when
   the person comes back. The decision logic in `notify/reference/main.js`
   uses only the Herdr mod API; replace the macOS notifier calls. Verify with
   `notify/fake-agent.ps1` while the person watches the screen.

9. **Tab bar (optional).** Ask the person first, then follow
   `tabbar/TABBAR.md`. It offers three changes, each a preference: numbers
   instead of session titles on unnamed tabs, + menu agent tabs that open
   unnamed, and no tab switching by scrolling over the tab bar. The mods use
   only the Herdr mod API; the source Mac's edits in `tabbar/reference/` were
   not run on Windows.

10. **Report.** Tell the person what you did, what you verified and how, and
   what only they can check:
   - In Claude Code inside the app, Ctrl+V pastes a clipboard image. The app
     manual says Ctrl+V on Windows pastes clipboard text, so this may differ
     from macOS, where it worked as is.
   - Ctrl+C reaches the program while the Korean IME is on. It did on macOS.
   - The theme they chose and the font look right.
   - After a reboot, the sessions they had open come back.
   - With Herdr in front a finished agent only makes a sound; with another
     app in front a notification appears, and it is gone after coming back to
     Herdr; clicking one lands on that agent's tab.

11. **Feedback for the sender (ask first).** Follow `FEEDBACK.md`: ask the
    person whether you may make a report for whoever gave them this folder,
    covering how its features were built on this machine and which of its
    Windows guesses held. Make it only on a yes; they send it themselves.

## Done when

- The app runs with the theme the person chose and the font, and the person
  has seen it.
- The skill is in place, and a fresh Claude Code session asked to open a tab
  in some repository opens it, unnamed, in that repository's space without
  moving the person's view (if the person kept the rule).
- Auto-resume passes its tests on an isolated core, and one real reboot
  reopened the person's sessions.
- Notifications behave as `notify/DESIGN.md` describes, checked with the fake
  agent and by the person.
- If the person took step 9, the tab bar behaves as `tabbar/TABBAR.md`
  describes for the changes they chose, checked by the person.
- The TUI's Claude Code integration is gone, and no hook in
  `settings.json` points at a missing script.
- The person was asked about the feedback zip of step 11; if they agreed, it
  is in a local, unsynced folder and they know where.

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
- The layout clone (`Herdr-Custom`) and the tab bar clones do not follow
  later changes to the shipped `main` layout and mods. After a Herdr update,
  compare them with the shipped ones and carry the changes over
  (`tabbar/TABBAR.md` says how for the mods).
- WSL can be attached as a separate machine, for information only; do it
  if the person asks, with their distribution's name:
  `hc machine add --via 'wsl.exe -d Ubuntu -e sh -c' --name wsl`.
