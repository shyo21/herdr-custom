# Herdr app migration on Windows: agent brief

You are setting up the Herdr desktop app on this Windows machine for the
person you work with. They have been running coding agents (Claude Code, maybe
opencode) inside the herdr TUI, or nothing yet, and want the Herdr app with
the setup in this folder. Everything the setup installs ships finished here,
and `install.ps1` installs it: your part is the person's two choices, the
steps only they can take, and whatever `install.ps1` stops on. The Windows
code and `install.ps1` itself ran on a Windows 11 machine: a real update from
the previous copy, Herdr's own update from 0.1.20 to 0.1.21 included.

## Ground rules

- Ask the person before anything hard to undo: ending running TUI sessions,
  uninstalling the TUI or its integrations, deleting files or folders,
  writing the registry. `install.ps1` stops before each such step of its own
  and names it (see "When install.ps1 stops").
- Never edit what `install.ps1` installed to make a step pass. If it fails,
  report it (`FEEDBACK.md`) instead of patching the installed copy.
- Once the app is installed, read the manuals it prints, `hc --skill` and
  `herdr-app --skill`, and prefer them where this folder disagrees. The one
  exception is the skill's rule for spaces, tab names and the person's view
  (step 6), a deliberate override of the manual.
- Do not stop or restart the person's Herdr app or core while they work in
  it without asking. `install.ps1` restarts the Herdr window only to update
  Herdr, and only with their agreement.
- Run `install.ps1` from a Herdr terminal in the person's own session: some
  checks open a Herdr window, which an ssh session cannot.
- Talk to the person in their language. This brief is in English only because
  you are its reader.
- If the install or an update fails, stops on something these steps do not
  cover, or needs adapting for this machine, offer `FEEDBACK.md` at that
  point.

## Updating an earlier install

If the person set this up from an earlier copy of this folder, tell them what
changed, from the entries of `CHANGELOG.md` newer than their copy, then run
`install.ps1` with no options (the command in step 5). It keeps their theme,
settings and Ctrl+V choice, finds what earlier copies installed, the tab bar
an earlier agent cloned included, and replaces it, and stops where an
installed file was edited by someone, so you can carry the edit over (see
"When install.ps1 stops"). A copy older than 2026-12-08 never offered the
Ctrl+V mod: `install.ps1` stops to have you ask (step 4). Then do steps 7 to
9. Shells started before the update run the old code until they restart;
tell the person, and that a new tab, or one reboot, ends it.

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
   through it once the app is installed (step 5); do not end their sessions
   yourself. This conversation too: if it runs inside the TUI, ask the person
   to end it and resume it in an app tab, in this folder. Only in an app tab
   does auto-resume bring it back after a reboot.

2. **Clean up the TUI**, if the person used it. Ask first; the app does not
   use the TUI's program or config.
   - `herdr integration status`, then `herdr integration uninstall` for each
     integration it lists (`claude`, `opencode`, `codex`,
     `antigravity-cli`, ...) while the `herdr` binary still exists.
     Afterwards check `~/.claude/settings.json`, `~/.codex/hooks.json` and
     `~/.gemini/config/hooks.json`: no hook may point at a deleted script,
     or every session start reports a hook error.
   - The TUI's skill (`~/.agents/skills/herdr`, linked from
     `~/.claude/skills/herdr`) is replaced by `install.ps1`, which stops
     first and asks for `-Yes tui-skill`.
   - Uninstall the TUI program and its config folder only when the person
     says they no longer need it.

3. **Theme.** The theme is the person's choice; tastes differ. Ask which they
   want: one of the app's presets (`graphite`, `ink`, `moss` are dark,
   `paper` is light), `vira-graphene` (the example in `settings/themes/`, the
   one the source Mac uses), or the theme they use in their terminal today
   (Windows Terminal, for one). For their terminal's theme, write it as a
   Herdr theme file in the format the app's guide gives (`AGENTS.md` in the
   app home, once the app is installed: background, foreground, selection,
   cursor and 16 ANSI colors; `settings/themes/vira-graphene.json` is an
   example), save it anywhere, and pass its path. Settings has a theme picker
   that applies at once, so they can switch later.

4. **Ctrl+V image paste: ask.** Claude Code on Windows pastes a clipboard
   image with Alt+V, not Ctrl+V. `paste/DESIGN.md` describes an optional mod
   that makes Ctrl+V do it inside Herdr, leaving Claude Code outside Herdr as
   it is. Explain it to the person as its "Ask the person" section says, with
   its behaviour and side effects; their answer is `-Paste yes` or
   `-Paste no`.

5. **Run the installer** from this folder, in a Herdr terminal once the app
   exists (the first run installs it if missing):

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Theme <choice> -Paste <yes|no>
   ```

   `install.ps1` runs on Windows PowerShell 5.1, which every Windows has, and
   hands over to `install\main.ps1` under PowerShell 7. The bypass covers
   this run only; scripts it installs are unblocked so the person's policy
   lets them run. Its output says what it checked (`ok:`), what it changed
   (`changed:`), and at the end what only the person can do (`PERSON:`). It
   runs, in order:
   - **PowerShell 7**, with `winget install --id Microsoft.PowerShell`
     (Microsoft's recommended way on Windows PCs), with the person's
     agreement: new Herdr tabs then open in PowerShell 7, which the
     auto-resume shell hooks need.
   - **app**: Herdr's installer if the app is missing (then stops until the
     person opens Herdr once, which sets up herdr-core and `hc`); Herdr 0.1.21
     or newer, updating it with the person's agreement; `hc` on the user's
     PATH.
   - **font**: D2Coding Nerd Font from the Nerd Fonts releases, per user. It
     holds Latin, Hangul and the Nerd Font icons with Hangul drawn two cells
     wide; Windows registers it as `D2KodingLigature Nerd Font Mono`.
   - **settings**: merges `settings/settings-snippet.json` and the theme into
     the app's `settings.json`.
   - **skill**: `skill/herdr/` and the update skill
     `skill/herdr-custom-update/` each to `~/.claude/skills/<name>/` and
     `~/.agents/skills/<name>/`, the folder Codex and Antigravity CLI read
     skills from, as real copies.
   - **resume**: auto-resume after a reboot (`resume/DESIGN.md`): the scripts
     and the compiled record program in `~/.claude/herdr-resume/`, the last
     lines of the PowerShell 7 profile, the Claude Code hook, the opencode
     plugin for opencode 2.x, the agy hook when `agy` is installed, then the
     test suite on the installed copies and the backfill of sessions already
     running. Codex sessions are not reopened (`resume/DESIGN.md`, "Codex").
   - **notify**: Windows notifications instead of the in-window toast
     (`notify/DESIGN.md`): compiles `herdr-toast.exe`, saves Herdr's icon from
     the installed app, writes the HKCU registry values (with the person's
     agreement), makes the Start menu shortcut, and posts and removes a test
     notification.
   - **paste**: with `-Paste yes`, the Ctrl+V mod and its three `keys.json`
     lines; with `-Paste no` after an earlier install had it, removes it with
     the person's agreement.
   - **tabbar**: the `sheet-tabs-custom` tab bar (`tabbar/TABBAR.md`), the
     `sheet-side-custom` sidebar (`sidebar/SIDEBAR.md`) and the
     `Herdr-Custom` layout that uses them, the notifications and, if chosen,
     the Ctrl+V mod; then switches the window to that layout.
   - **cleanup**: what earlier copies left that is no longer used.

6. **Tell the person about the skill's extra rules.**
   - One space per repository, named after it. An agent opens a tab in the
     space of the repository the tab starts in (a worktree counts as its
     repository), creating that space when it is missing. It opens the tab
     without moving the person's view (`--focus false`) and says which space
     and tab number it is. The view moves only when the person, in their own
     message, asked to see the new tab right away. Tabs stay unnamed and show
     their number. The app manual says to name every space and tab; this
     rule overrides it.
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
   - Codex's sandbox. On the Windows 11 test machine, Codex 0.177 with its
     non-admin sandbox ran no command at all in a Herdr terminal
     (`CreateProcessAsUserW failed: 5`), so it could not read the skill or
     run `hc`; choosing Full Access in `/permissions` made both work. If the
     person uses Codex in Herdr, tell them so.
   - The skill lists both the POSIX (`env -u HC_TERMINAL_ID hc send …`) and
     PowerShell (`& { $k = $env:HC_TERMINAL_ID; … }`) forms for unwrapped
     `hc send`.
   - Updates. Asking an agent to update herdr-custom (Claude Code, OpenCode,
     Codex or Antigravity CLI) runs `herdr-custom-update`: it installs the
     latest release only when it differs from this install, and says so
     when there is nothing new. From this install on, an update needs no
     folder handed over by hand.

7. **Check with the person** what only they can see:
   - Notifications: run `pwsh -ExecutionPolicy Bypass -File notify\fake-agent.ps1`
     as `notify/DESIGN.md` "Verify" says. With Herdr in front a finished agent
     only makes a sound; with another app in front a notification appears and
     is gone after coming back to Herdr; clicking one lands on that agent's
     tab.
   - The tab bar as `tabbar/TABBAR.md` "Verify" says.
   - The sidebar groups as `sidebar/SIDEBAR.md` "Verify" says.
   - In Claude Code inside the app, Alt+V pastes a clipboard image, and so
     does Ctrl+V if they chose the mod (`paste/DESIGN.md` "Verify").
   - Ctrl+C reaches the program while the Korean IME is on.
   - The theme and the font look right, after the restart `PERSON:` asks for.
   - After one real reboot, the sessions they had open come back.

8. **Report** what you did, what you verified and how, and what is left for
   the person (the `PERSON:` lines).

9. **Feedback (ask first).** Ask whether to share what held or needed
   adaptation on this machine, following `FEEDBACK.md`: scrub personal
   values, show the prepared content first, and get explicit permission
   before opening a GitHub Issue (`https://github.com/shyo21/herdr-custom/issues`)
   or an optional linked PR (or guide manual posting when direct posting is
   unavailable).

## When install.ps1 stops

It ends with `STOP:` (why) and `NEXT:` (what to do), exit code 2. Do what
`NEXT:` says and run it again with the same options; every step is safe to
repeat. Where `NEXT:` asks for the person's agreement, explain the step in
their terms and add `-Yes <key>` (several: `-Yes key1,key2`) only if they
agree. A failed step ends with `FAILED:` and exit code 1: report it as a
defect (`FEEDBACK.md`), do not work around it.

- **An installed file someone edited** (`... differs from every version this
  bundle shipped`): compare it with this folder's copy, tell the person what
  the edit does, and ask whether to keep it. Add the key `NEXT:` names; if
  the edit is still wanted, carry it over to the newly installed copy after
  the run and tell the person it now differs from the shipped file.
- **A layout that differs** (`-Yes layout`): the same, for the person's own
  blocks in the app home's `layouts\Herdr-Custom.json`.
- **A skill folder that is a link** (`-Yes skill-link`): the person (or a
  tool of theirs) pointed `~/.claude/skills/<name>` or
  `~/.agents/skills/<name>` elsewhere (a symbolic link or a junction). Say
  where it points; with the key it becomes a folder of its own and the
  place it pointed at is left as it was.
- **Ctrl+V set by the person** in `keys.json`: ask what Ctrl+V should do
  before touching it.
- **Every replaced or deleted file is backed up** first in
  `~\herdr-backup-<date>\`, mirroring its place under the home folder; the
  registry keys it rewrites are exported there as `.reg` files. A file
  changed twice in one day keeps the copy from before the first change.

## Done when

- `install.ps1` ended with `DONE`.
- The app runs with the theme the person chose and the font, and the person
  has seen it.
- A fresh Claude Code session asked to open a tab in some repository opens
  it, unnamed, in that repository's space without moving the person's view.
- Notifications, the tab bar and, if chosen, Ctrl+V behave as their
  documents describe, checked by the person.
- One real reboot reopened the sessions.
- The TUI's integrations are gone, and no hook in `settings.json` points at a
  missing script.
- The person was asked about sharing feedback via `FEEDBACK.md`.

## Notes

- Closing the window leaves the terminals running; herdr-core holds them.
- A shutdown with Fast Startup and a restart both left the records in place,
  and every session reopened once Herdr was opened. A conversation in the
  home folder first shows Claude Code's folder trust question again: Claude
  Code trusts a home folder for one session only.
- Out of the box, app notifications are a sound and an in-window toast only,
  and the toast cannot be turned off; the notify step replaces the toast.
- The tab bar and the layout do not follow later Herdr updates by
  themselves. When Herdr changes the shipped `sheet-tabs` mod or `main`
  layout, a new copy of this folder carries the change; until then the
  installed ones keep working as they are. Do not edit them to follow Herdr.
- From Herdr 0.1.19, Windows Settings > Machines can run "This computer"
  directly inside a WSL distribution. In that mode local terminals, `hc` and
  local mod `exec()` commands run inside Linux, so this folder's PowerShell
  auto-resume and Windows notifications do not apply; this setup assumes
  native Windows mode.
