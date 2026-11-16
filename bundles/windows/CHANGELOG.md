# Changes

One entry per bundle sent, newest first. A first install needs none of this:
`HANDOFF.md` installs the current state. For a person who installed an
earlier copy, the entries newer than their copy say what changed and why.
Tell them, then follow the "Updating an earlier install" section of
`HANDOFF.md`.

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
  "Windows changes" table and the "Tests" section of `auto-resume/DESIGN.md`,
  and the macOS code and tests in `auto-resume/reference/`. Carry the
  difference into the person's Windows build.
- **Shells started before the update** run the old shell code until that tab
  is reopened or the machine reboots once.
- **Skill.** A command an agent sent with `hc send` to a child that came back
  as a shell was wrapped in `<hc from="…">`, which the shell rejected as a
  syntax error. It now sends it unwrapped (`skill/herdr/SKILL.md`).

## 2026-11-11

First bundle.
