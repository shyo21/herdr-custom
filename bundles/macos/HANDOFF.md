# Herdr app migration on macOS: agent brief

You are setting up the Herdr desktop app on this Mac for the person you work
with. They have been running coding agents (Claude Code, maybe opencode)
inside the herdr TUI and want to move to the app, with the setup in this
folder. The folder comes from someone who made the same move on an Apple
Silicon Mac with zsh and Herdr 0.1.15, updated on 0.1.19 and 0.1.20; it was
built and tested there. Check each step on this machine anyway, and tell the
person what you could not verify.

## Ground rules

- Ask the person before anything that is hard to undo: ending running TUI
  sessions, uninstalling the TUI or its integrations, deleting files or
  folders, changing macOS privacy permissions. Look at a target before
  deleting it.
- Merge into existing files (`~/.claude/settings.json`, `~/.zshrc`,
  `~/.config/opencode/cli.json`, the app's `settings.json`); never overwrite
  them. Keep a copy of each before the first edit, in one dated folder
  outside `~/.claude/skills`, such as `~/herdr-backup-<YYYY-MM-DD>/`.
- Once the app is installed, read the manuals it prints, `hc --skill` and
  `herdr-app --skill`, and prefer them where this folder disagrees. The one
  exception is the skill's rule for spaces, tab names and the person's view
  (step 7), a deliberate override of the manual.
- Do not stop or restart the person's Herdr app or core while they work in it
  without asking. Test on an isolated core instead (step 8).
- Talk to the person in their language. This brief is in English only because
  you are its reader.
- If the install or an update fails, stops partway, or requires adapting
  steps for this Mac, offer `FEEDBACK.md` at that point.

## Updating an earlier install

If the person set this up from an earlier copy of this folder, do this
instead of the steps below. `CHANGELOG.md` lists what changed, by date.

1. **Herdr first.** If `herdr-app --version` is older than 0.1.19, update it
   before anything else: the rebuilt `Herdr-Custom` layout (`sheet-tabs`,
   `sheet-side`, `sheet-pane`) and unnamed `+` menu agent tabs need 0.1.19.
   An update restarts the app; ask the person first, as the ground rules say.
   Afterwards compare the `Herdr-Custom` layout and the tab bar clone with
   the shipped ones (see "Notes from the source Mac").
2. **Back up.** Copy every installed file you will replace into one dated
   folder outside `~/.claude/skills`, such as `~/herdr-backup-<YYYY-MM-DD>/`.
   A copy left under `~/.claude/skills/` loads as a second skill.
3. **Replace what changed.** For each file steps 7, 8 and 9 install, compare
   the installed copy with this folder's, tell the person which differ and
   why, from `CHANGELOG.md`, and replace it, carrying over any edit someone
   made to the installed copy. Settings (step 5): merge, never replace. Keep
   the installed theme (the theme is the person's choice; tell them they can
   switch it) and take only keys the snippet adds.
4. **From a copy older than 2026-11-16** (the newest date in its
   `CHANGELOG.md`; without that folder, a `system-toast` mod folder in
   `~/.config/herdr-app/mods/` marks one), rename the notification pieces, in
   this order:
   - Copy `notify/toast-custom/` to `~/.config/herdr-app/mods/toast-custom/`.
   - Write `layouts/Herdr-Custom.json` as a copy of
     `layouts/Herdr-Notification.json` with its two `system-toast` references
     changed to `toast-custom`. Switch with
     `herdr-app do layout.switch '{"name":"Herdr-Custom"}'` and confirm with
     `herdr-app status`; only then delete the old layout file and
     `mods/system-toast/`.
   - Banners the old mod still tracked (`system-toast.posted` in
     `shared.json`) are no longer removed when the person comes back to
     Herdr: remove each with `terminal-notifier -remove <group>`. Herdr owns
     `shared.json`: leave the stale key there.
   - Do step 10, and turn font smoothing off as step 5 says if it is still
     on (`defaults read dev.herdr.app AppleFontSmoothing`).
5. **From a copy older than 2026-12-04** (or when `mods/tabs-custom/` or
   `mods/new-menu-custom/` exist), move `Herdr-Custom` onto the 0.1.19
   sheet layout:
   - Make `sheet-tabs-custom` as step 10 (`tabbar/TABBAR.md`) says.
   - Replace `~/.config/herdr-app/layouts/Herdr-Custom.json` with a fresh
     clone of 0.1.19's `main.json` (having backed up the old copy in update
     item 2;
     add `"cloned_from": {"name": "main", "version": "0.1.19"}`), then apply
     `"toast": "toast-custom"` at the root, append the zero-size
     `notify-watch` block to `work`, and point block `"id": "tabs"` at
     `"sheet-tabs-custom"`.
   - Switch with `herdr-app do layout.switch '{"name":"Herdr-Custom"}'` and
     confirm `herdr-app status` shows `"layout": "Herdr-Custom"` with no
     errors; only then delete old `mods/tabs-custom/` and
     `mods/new-menu-custom/`.
6. **From a copy older than 2026-12-07** (the installed mod's `main.js`
   runs `terminal-notifier`), move notifications to the Herdr Notifier app.
   Do this before update item 3 replaces `notify/toast-custom/main.js`, so banners
   keep working in between:
   - Build the app and post the test banner as `notify/DESIGN.md` "Install"
     step 1 says; the person allows its notifications once (System Settings
     lists them under Herdr).
   - After `main.js` is replaced, the mod no longer removes banners that
     `terminal-notifier` posted: remove each group listed under
     `toast-custom.posted` in `~/.config/herdr-app/shared.json` with
     `terminal-notifier -remove <group>`.
   - `terminal-notifier` is no longer needed for Herdr. Uninstall it
     (`brew uninstall terminal-notifier`) only if the person agrees and
     nothing else on the Mac calls it.
7. Run the auto-resume suite before and after, as step 8 says. After, pass
   the shell file where this install put it: copies before 2026-12-08 gave
   `~/.config/zsh/herdr-resume.zsh` only as an example.
8. Shells started before the update keep the old shell code until they
   restart. Tell the person what `CHANGELOG.md` says happens in them, and
   that `exec zsh -l` in an idle tab, or one reboot, ends it.
9. Report what you replaced and how you verified it. If anything broke or
   had to be adapted for this Mac (or the person wants to share results),
   follow `FEEDBACK.md`.

## Steps

1. **Install the app.** `brew install --cask herdr-app` (or the `.dmg` from
   https://herdr.dev/download/). Ask the person to open it; the app installs
   herdr-core itself and links `hc` and `herdr-core` into `~/.local/bin`.
   If that folder is not on your shell's PATH, put it there
   (`export PATH="$HOME/.local/bin:$PATH"`): the step 8 suite looks `hc` up
   on PATH.
   Confirm with `herdr-app status` and `hc server status`. This setup
   needs Herdr 0.1.19 or newer; `herdr-app --version` shows it.

2. **Move running work.** The app and the TUI do not share agents, and there
   is no session transfer. Conversations stay on disk: the person ends a TUI
   session, opens an app tab in the same folder, and runs
   `claude --resume <session id>` (or `opencode --session <id>`). Walk them
   through it; do not end their sessions yourself. This conversation too: if
   it runs inside the TUI, ask the person to end it and resume it in an app
   tab, in this folder, before step 3 removes the TUI. Only in an app tab
   does auto-resume (step 8) bring it back after a reboot.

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
   `~/.config/herdr-app/settings.json`. The app applies `settings.json` on
   save. Tell the person what each value does:
   - `telemetry: false`: the default sends usage counts (version, OS, agent
     kinds, tab counts) once a day.
   - `font`: the step 4 font.
   - `font_ligatures: true`: draws `->` and the like as ligatures; the
     default is off.

   The theme is the person's choice; tastes differ, so this folder sets
   none. Ask which they want: one of the app's presets (`graphite`, `ink`,
   `moss` are dark, `paper` is light), the shipped `atom-one-dark`, the theme
   they use in their terminal today, or `settings/themes/vira-graphene.json`,
   the one the source Mac uses. Settings has a theme picker that applies at
   once, so they can try them. A theme brought over from their terminal
   becomes `~/.config/herdr-app/themes/<name>.json` in the format the
   installed guide `~/.config/herdr-app/AGENTS.md` gives (background,
   foreground, selection, cursor and 16 ANSI colors); `vira-graphene.json`
   is an example of that format. Put the choice in `settings.json` as
   `theme`, copying a theme file into `themes/` first when it is one. The
   value is a preset's name or a theme file's name without `.json`:
   `"theme": "vira-graphene"` for the example.

   Turn macOS font smoothing off for the app:
   `defaults write dev.herdr.app AppleFontSmoothing -int 0`. With it on,
   strokes are thickened and text looks bold. It takes effect at the app's
   next start, the same restart step 4 asks for; undo with
   `defaults delete dev.herdr.app AppleFontSmoothing`.

6. **Permissions.** Programs in Herdr terminals run under Herdr Core, so
   macOS privacy permissions (Accessibility, Screen Recording, Full Disk
   Access, as the person needs them) go to
   `~/.local/share/herdr-core/active/Herdr Core.app`, not to `Herdr.app`. The
   person grants them in System Settings; you cannot.

7. **Skill.** Put `skill/herdr/` at `~/.claude/skills/herdr/`; if something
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
     show their number with step 10's tab bar, and the agent's session title
     with the one Herdr ships. The app manual says to name every space
     and tab; this rule overrides it.
   - After a reboot, a parent reopens its `hc run` children from the
     `resume.*` labels that step 8 writes.

8. **Auto-resume.** Read `resume/DESIGN.md` first, then install as its
   "Install layout" section says (script, data folder, shell line, the
   `settings.json` hook, the opencode plugin only if they use opencode 2.x).
   - Run the suite before installing, on the bundle's copies:
     `bash resume/herdr-resume.test.sh`. After installing, run it on the
     installed copies:
     `bash resume/herdr-resume.test.sh ~/.claude/herdr-resume/herdr-resume.py ~/.config/zsh/herdr-resume.zsh`.
     It starts its own core (`HC_SESSION`) and never touches the person's.
     It needs zsh, python3 and `hc`, and ends with "전부 통과".
   - If the person's shell is not zsh (`echo $SHELL`), port the shell
     side and the suite first, as `DESIGN.md` "Porting the shell side"
     says, and run the ported suite.
   - Run the backfill command from `DESIGN.md` once, and tell the person that
     shells and Claude Code sessions opened before the install need a restart
     to be covered.
   - Ask the person for one real reboot when convenient.

9. **Notifications.** Follow `notify/DESIGN.md`: the Herdr Notifier app, the
   `toast-custom` mod, and `Herdr-Custom`, a clone of the main layout that
   names it. Verify with the fake agent it describes; the person watches the
   screen and checks that clicking a banner lands on that agent's tab.

10. **Tab bar.** Follow `tabbar/TABBAR.md` to create `sheet-tabs-custom`
    with all three of its changes: numbers instead of session titles on
    unnamed tabs, no hover tooltip on the active tab, and no tab switching by
    scrolling over the tab bar. They are part of this setup, not choices to
    ask about. Since Herdr 0.1.19 the shipped `+` menu already opens agent
    tabs unnamed, so no `+` menu clone is needed.

11. **Report.** Tell the person what you did, what you verified and how, and
    what only they can check:
    - Ctrl+C reaches the program while the Korean IME is on, and Ctrl+V
      pastes a clipboard image into Claude Code. Both worked as is on the
      source Mac.
    - The theme they chose and the font look right.
    - After a reboot, the sessions they had open come back.

12. **Feedback (optional, ask first).** If anything failed or had to be
    adapted for this Mac (such as a non-zsh shell or a path/permission
    difference), or if the person wants to share results, follow
    `FEEDBACK.md`: scrub personal values, show the prepared content first,
    and get explicit permission before opening a GitHub Issue
    (`https://github.com/shyo21/herdr-custom/issues`) or an optional linked
    PR (or guide manual posting when direct posting is unavailable).

## Done when

- The app runs with the theme the person chose and the font, and the person
  has seen it.
- The skill is in place, and a fresh Claude Code session asked to open a tab
  in some repository opens it, unnamed, in that repository's space without
  moving the person's view.
- The auto-resume suite passes, the backfill recorded the running sessions,
  and one real reboot reopened them.
- Notifications behave as `notify/DESIGN.md` describes, checked with the fake
  agent and by the person.
- The tab bar behaves as `tabbar/TABBAR.md` describes, checked by the
  person.
- The TUI's integrations are gone, and no hook in `settings.json` points at a
  missing script.

## Notes from the source Mac

- Closing the window leaves the terminals running; herdr-core holds them.
- Closing a tab sends the program a hangup and kills it if it stays. Claude
  Code cleans up and exits on the hangup, stopping its background tasks.
  Ctrl+C instead offers to keep background tasks running.
- Closing a tab also skips the shell's clean-up step, so a few-byte marker
  file stays in `~/.claude/herdr-resume/data/herdr-resume/` until the next
  agent starts in Herdr, which deletes it.
- A macOS software-update restart logs out first and shuts down about a
  minute later. The shutdown kills the agents while their shells live on and
  show a prompt. The first version cleared every record then, and nothing
  reopened; the keep-or-clear rule in `resume/DESIGN.md` is the fix.
- The layout clone (`Herdr-Custom`) and the tab bar clone
  (`sheet-tabs-custom`) do not follow later changes to the shipped `main`
  layout and `sheet-tabs` mod. After a Herdr update, compare them with the
  shipped ones and carry the changes over (`tabbar/TABBAR.md` says how for
  the mod).
