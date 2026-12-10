---
name: herdr-custom-update
description: Updates herdr-custom, the customization bundle for the Herdr desktop app (auto-resume, notifications, tab bar, sidebar groups, the herdr skill), to its latest GitHub release on this machine. Use only when the person asks to update herdr-custom or to check it for a new version ("herdr-custom 업데이트해 줘", "update herdr-custom"). Not for updating the Herdr app itself or any other tool, and never on your own initiative.
---

# herdr-custom-update

Brings this machine's herdr-custom install up to the latest release. This
skill only finds, downloads and checks the release; how to install it is in
the release's own `HANDOFF.md`, so a newer release's steps apply at once.

1. **Check.** `fetch.py` (macOS) or `fetch.ps1` (Windows) sits beside this
   file, in `~/.claude/skills/herdr-custom-update/` or
   `~/.agents/skills/herdr-custom-update/` (under `%USERPROFILE%` on
   Windows). Run it:

   ```sh
   python3 ~/.claude/skills/herdr-custom-update/fetch.py
   ```

   ```powershell
   pwsh -NoProfile -ExecutionPolicy Bypass -File "$HOME\.claude\skills\herdr-custom-update\fetch.ps1"
   ```

   It reads the install record, asks GitHub for the latest release,
   downloads this OS's zip into a new temporary folder, checks it against
   the SHA-256 GitHub publishes for it, and compares it with what is
   installed. Its last line is the result:

   - `CURRENT: <why>`: nothing to install, and nothing it downloaded is
     left. Tell the person and stop.
   - `NEW: <folder>`: a release that differs from the installed one is
     unzipped in `<folder>`. Go on with step 2.
   - `FAILED: <why>` (exit 1): tell the person why and stop. Nothing was
     installed.

2. **Install.** Follow the section "Updating an earlier install" of
   `<folder>/HANDOFF.md`, with `<folder>` as the bundle folder. It says how
   to tell the person what changed, how to run the installer, and what to do
   where it stops. The person asked for the update, so run the installer
   without asking again; ask only where it stops.

3. **Clean up.** Once the installer has printed `DONE` and the section's
   steps are done, delete the folder `fetch` printed on its `TEMP:` line. If
   the update could not finish, leave it and tell the person where it is.

## In Codex

Codex's default sandbox refuses network access and writes outside the
workspace, and both steps need them: the check downloads from GitHub, and
the installer writes under the home folder. When a command is refused or
fails with a sandbox or permission error, tell the person that, and that
the update needs their approval for each command or a permission mode that
allows it (`/permissions`). Do not change Codex's settings yourself.
