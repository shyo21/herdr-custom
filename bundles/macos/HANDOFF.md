# Herdr app migration on macOS: agent brief

You are setting up the Herdr desktop app on this Mac for the person you work
with. They have been running coding agents (Claude Code, maybe opencode)
inside the herdr TUI, or nothing yet, and want the Herdr app with the setup in
this folder. Everything the setup installs ships finished here, and
`install.sh` installs it: your part is the person's choices, the steps only
they can take, and whatever `install.sh` stops on. The folder comes from an
Apple Silicon Mac with zsh, where it was built and tested; `install.sh` was
also run in an empty home folder, and the auto-resume suite passes on zsh,
bash 3.2, bash 5 and fish 4.

## Ground rules

- Ask the person before anything hard to undo: ending running TUI sessions,
  uninstalling the TUI or its integrations, deleting files or folders,
  changing macOS privacy permissions. `install.sh` stops before each such
  step of its own and names it (see "When install.sh stops").
- Never edit what `install.sh` installed to make a step pass. If it fails,
  report it (`FEEDBACK.md`) instead of patching the installed copy.
- Once the app is installed, read the manuals it prints, `hc --skill` and
  `herdr-app --skill`, and prefer them where this folder disagrees. The one
  exception is the skill's rule for spaces, tab names and the person's view
  (step 5), a deliberate override of the manual.
- Do not stop or restart the person's Herdr app or core while they work in
  it without asking. `install.sh` restarts the Herdr window only to update
  Herdr, and only with their agreement.
- Talk to the person in their language. This brief is in English only because
  you are its reader.
- If the install or an update fails, stops on something these steps do not
  cover, or needs adapting for this Mac, offer `FEEDBACK.md` at that point.

## Updating an earlier install

If the person set this up from an earlier copy of this folder, tell them what
changed, from the entries of `CHANGELOG.md` newer than their copy, then run
`bash install.sh` with no options. It keeps their theme and settings, finds
what earlier copies installed and replaces it, and stops where an installed
file was edited by someone, so you can carry the edit over (see "When
install.sh stops"). Then do steps 6 to 8. Shells and Claude Code sessions
started before the update keep the old code until they restart; tell the
person, and that a new tab, or one reboot, ends it.

An install from this folder also has the `herdr-custom-update` skill: asked
to update herdr-custom, an agent downloads the latest release, checks it
against what is installed, and follows this section from the new folder
only when the release differs.

## Steps

1. **Move running work.** The app and the TUI do not share agents, and there
   is no session transfer. Conversations stay on disk: the person ends a TUI
   session, opens an app tab in the same folder, and runs
   `claude --resume <session id>` (or `opencode --session <id>`,
   `agy -r <id>`, `codex resume <id>`). Walk them
   through it once the app is installed (step 4); do not end their sessions
   yourself. This conversation too: if it runs inside the TUI, ask the person
   to end it and resume it in an app tab, in this folder. Only in an app tab
   does auto-resume bring it back after a reboot.

2. **Clean up the TUI**, if the person used it. Ask first; the app does not
   use the TUI's socket or config.
   - `herdr integration status`, then `herdr integration uninstall` for each
     integration it lists (`claude`, `opencode`, `codex`,
     `antigravity-cli`, ...) while the `herdr` binary still exists.
     Afterwards check `~/.claude/settings.json`, `~/.codex/hooks.json` and
     `~/.gemini/config/hooks.json`: no hook may point at a deleted script,
     or every session start reports a hook error.
   - The TUI's skill (`~/.agents/skills/herdr`, linked from
     `~/.claude/skills/herdr`) is replaced by `install.sh`, which stops first
     and asks for `--yes tui-skill`.
   - When the person no longer needs the TUI: `brew uninstall herdr` and
     delete `~/.config/herdr` and `~/.local/state/herdr`.

3. **Theme.** The theme is the person's choice; tastes differ. Ask which they
   want: one of the app's presets (`graphite`, `ink`, `moss` are dark,
   `paper` is light), `vira-graphene` (the example in `settings/themes/`, the
   one the source Mac uses), or the theme they use in their terminal today.
   For their terminal's theme, write it as a Herdr theme file in the format
   the app's guide gives (`AGENTS.md` in the app home, once the app is
   installed: background, foreground, selection, cursor and 16 ANSI colors;
   `settings/themes/vira-graphene.json` is an example), save it anywhere,
   and pass its path. Settings has a theme picker that applies at once, so
   they can switch later.

4. **Run `bash install.sh --theme <choice>`** from this folder, in a Herdr
   terminal once the app exists (the first run installs it if missing). Its
   output says what it checked (`ok:`), what it changed (`changed:`), and at
   the end what only the person can do (`PERSON:`). It runs, in order:
   - **app**: Homebrew's `herdr-app` cask if Herdr is missing (then stops
     until the person opens Herdr once, which installs herdr-core and `hc`);
     Herdr 0.1.21 or newer, updating it with the person's agreement; `hc` on
     the login shell's PATH, adding `~/.local/bin` to the shell's rc file if
     needed.
   - **font**: D2Coding Nerd Font (Homebrew cask `font-d2coding-nerd-font`),
     which holds Latin, Hangul and the Nerd Font icons with Hangul drawn two
     cells wide.
   - **settings**: merges `settings/settings-snippet.json` and the theme into
     the app's `settings.json`, and turns macOS font smoothing off for the app
     (`defaults write dev.herdr.app AppleFontSmoothing -int 0`).
   - **skill**: `skill/herdr/` and the update skill
     `skill/herdr-custom-update/` each to `~/.claude/skills/<name>/` and
     `~/.agents/skills/<name>/`, the folder Codex and Antigravity CLI read
     skills from, as real copies.
   - **resume**: auto-resume after a reboot (`resume/DESIGN.md`) for zsh,
     bash or fish: the script, the shell file and its rc lines, the Claude
     Code hook, the opencode plugin for opencode 2.x, the agy hook when `agy`
     is installed, then the test suite on the installed copies and the
     backfill of sessions already running. Codex sessions are not reopened
     (`resume/DESIGN.md`, "Codex").
     Skipped whole under `--yes no-resume` (see "When install.sh stops").
   - **notify**: builds the Herdr Notifier app from `notify/herdr-notifier/`
     into `~/Applications`, posts a test banner (the first one asks the
     person to allow notifications), and installs the `toast-custom` mod
     (`notify/DESIGN.md`).
   - **tabbar**: the `sheet-tabs-custom` tab bar (`tabbar/TABBAR.md`), the
     `sheet-side-custom` sidebar (`sidebar/SIDEBAR.md`) and the
     `Herdr-Custom` layout that uses them and the notifications, then switches
     the window to that layout.
   - **cleanup**: what earlier copies left that is no longer used.

5. **Tell the person about the skill's extra rules.**
   - One space per repository, named after it. An agent opens a tab in the
     space of the repository the tab starts in (a worktree counts as its
     repository), creating that space when it is missing. It opens the tab
     without moving the person's view (`--focus false`) and says which space
     and tab number it is. The view moves only when the person, in their own
     message, asked to see the new tab right away. Tabs stay unnamed and show
     their number. The app manual says to name every space and tab; this rule
     overrides it.
   - Groups. When an agent opens a new session tab, it looks for related
     sessions in that space, its own included, and proposes putting them in
     a group, which it does only on the person's yes. Asked to group
     sessions, it shows which go into which named group first, unless the
     person named every member and name. Agents change groups with
     `herdr-group`; the person right-clicks or drags in the sidebar, or
     drags tabs and groups in the tab bar, which shows each group as a line
     in its color (`sidebar/SIDEBAR.md`, `tabbar/TABBAR.md`). A group holds
     whole tabs: sessions split into one tab move together.
   - After a reboot, a parent reopens its `hc run` children without a tab
     from the `resume.*` labels auto-resume writes.
   - opencode runs an agent's commands in its server, outside the agent's
     terminal, so the agent finds its terminal by its session ID. Codex on
     its shared app-server (its default) does the same and keeps no record,
     so there it starts no agent and sends no message through `hc`, and says
     that `codex --no-daemon` lets it.
   - Updates. Asking an agent to update herdr-custom (Claude Code, OpenCode,
     Codex or Antigravity CLI) runs `herdr-custom-update`: it installs the
     latest release only when it differs from this install, and says so
     when there is nothing new. From this install on, an update needs no
     folder handed over by hand.

6. **Check with the person** what only they can see:
   - Notifications: run `notify/fake-agent.sh` as `notify/DESIGN.md`
     "Verify" says; the person watches, and clicking a banner lands on that
     agent's tab.
   - The tab bar as `tabbar/TABBAR.md` "Verify" says.
   - The sidebar groups as `sidebar/SIDEBAR.md` "Verify" says.
   - Ctrl+C reaches the program while the Korean IME is on, and Ctrl+V pastes
     a clipboard image into Claude Code. Both worked as is on the source Mac.
   - The theme and the font look right, after the restart `PERSON:` asks for.
   - After one real reboot, the sessions they had open come back.

7. **Report** what you did, what you verified and how, and what is left for
   the person (the `PERSON:` lines).

8. **Feedback (optional, ask first).** If anything failed or had to be
   adapted for this Mac, or the person wants to share results, follow
   `FEEDBACK.md`: scrub personal values, show the prepared content first, and
   get explicit permission before opening a GitHub Issue
   (`https://github.com/shyo21/herdr-custom/issues`) or an optional linked PR.

## When install.sh stops

It ends with `STOP:` (why) and `NEXT:` (what to do), exit code 2. Do what
`NEXT:` says and run it again with the same options; every step is safe to
repeat. Where `NEXT:` asks for the person's agreement, explain the step in
their terms and add `--yes <key>` only if they agree; `bash install.sh
--help` lists the keys. A failed step ends with `FAILED:` and exit code 1:
report it as a defect (`FEEDBACK.md`), do not work around it.

- **An installed file someone edited** (`... differs from every version this
  bundle shipped`): compare it with this folder's copy, tell the person what
  the edit does, and ask whether to keep it. Add the key `NEXT:` names; if
  the edit is still wanted, carry it over to the newly installed copy after
  the run and tell the person it now differs from the shipped file.
- **A layout that differs** (`--yes layout`): the same, for the person's own
  blocks in `~/.config/herdr-app/layouts/Herdr-Custom.json`.
- **A skill folder that is a link** (`--yes skill-link`): the person (or a
  tool of theirs) pointed `~/.claude/skills/<name>` or
  `~/.agents/skills/<name>` elsewhere. Say where it points; with the key it
  becomes a folder of its own and the place it pointed at is left as it was.
- **Every replaced or deleted file is backed up** first in
  `~/herdr-backup-<date>/`, mirroring its place under the home folder. A
  file changed twice in one day keeps the copy from before the first change.
- **A login shell other than zsh, bash or fish** (`--yes ported-shell`):
  this bundle ships no build for it, so auto-resume needs one written on
  this Mac. Tell the person, and with their agreement port the shell side as
  `resume/DESIGN.md` "Porting to another shell" says, `~/.local/bin` on that
  shell's PATH included, then run again with the key. On a later update it
  stops again only when what the port was made from changed (the bash or
  fish build, or `SHELL_API` in `herdr-resume.py`): carry the change into
  the port as `NEXT:` says, pass its tests, and run with the key again.
  Where that shell cannot give the port the hooks the section names
  (`--yes no-resume`): tell the person auto-resume will not run there, put
  `~/.local/bin` on its PATH, and with their agreement run with this key
  instead. Everything but auto-resume installs, the choice is kept, and the
  reboot checks below do not apply.

## Done when

- `install.sh` ended with `DONE`.
- The app runs with the theme the person chose and the font, and the person
  has seen it.
- A fresh Claude Code session asked to open a tab in some repository opens
  it, unnamed, in that repository's space without moving the person's view.
- Notifications and the tab bar behave as their documents describe, checked
  by the person.
- One real reboot reopened the sessions.
- The TUI's integrations are gone, and no hook in `settings.json` points at a
  missing script.

## Notes from the source Mac

- Closing the window leaves the terminals running; herdr-core holds them.
- Closing a tab sends the program a hangup and kills it if it stays. Claude
  Code cleans up and exits on the hangup, stopping its background tasks.
  Ctrl+C instead offers to keep background tasks running.
- A macOS software-update restart logs out first and shuts down about a
  minute later. The shutdown kills the agents while their shells live on and
  show a prompt; the keep-or-clear rule in `resume/DESIGN.md` keeps their
  records, so they reopen.
- The tab bar and the layout do not follow later Herdr updates by
  themselves. When Herdr changes the shipped `sheet-tabs` mod or `main`
  layout, a new copy of this folder carries the change; until then the
  installed ones keep working as they are. Do not edit them to follow Herdr.
