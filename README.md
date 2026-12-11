**English** | [한국어](README.ko.md)

# herdr-custom

Agent-ready customization bundles for the [Herdr](https://herdr.dev) desktop app on macOS and Windows.

Instead of reading a long setup guide and wiring hooks, mods, and layouts by hand, download the zip for your OS from [Releases](https://github.com/shyo21/herdr-custom/releases/latest), unzip it, and hand the folder directly to your coding agent (Claude Code, OpenCode, etc.). Every piece ships finished, and one installer per OS (`install.sh` on macOS, `install.ps1` on Windows) installs it or updates an earlier install; the agent runs it, settles what it stops on with you, and verifies the result with you.

## Quick Start

1. Download the bundle for your OS from the [latest release](https://github.com/shyo21/herdr-custom/releases/latest):
   - macOS: `herdr-app-handoff-macos.zip`
   - Windows: `herdr-app-handoff-windows.zip`
2. Unzip the archive anywhere convenient.
3. Hand the unzipped folder to your coding agent:
   - First install: *"Follow `HANDOFF.md` in this folder to set up Herdr."*
   - Updating an earlier bundle: *"Follow the 'Updating an earlier install' section of `HANDOFF.md` in this folder."*

Once installed from a bundle newer than 2026-12-10, later updates need no download: ask your agent *"Update herdr-custom."* Its `herdr-custom-update` skill checks the latest release and installs it only when it differs from yours.

The agent asks you to pick your color theme and, on Windows, whether to add Ctrl+V image paste for Claude Code; everything else is installed by the installer, which stops to ask before anything hard to undo and backs up every file it replaces.

## What's Included

| Feature | macOS | Windows |
|---|---|---|
| **Auto-resume after reboot** | Reopens the Claude Code, OpenCode and Antigravity CLI (`agy`) sessions that were running in terminals you opened, by session ID, after a reboot, logout, or core crash (Python + zsh, bash or fish hooks + OpenCode TUI plugin + an agy hook). Skips sessions you quit cleanly (`exit 0`); agy, which exits 0 on a shutdown too, is cleared 10 s after it exits. An `hc run` child with its own tab reopens the same way, even when its parent closed first. Codex sessions are not reopened: Codex's shared background server runs hooks with another terminal's environment. | Reopens Claude Code, OpenCode and Antigravity CLI (`agy`) sessions by session ID (PowerShell 7 profile hooks; sessions are recorded by a C# program compiled at install, plus the OpenCode TUI plugin and an agy hook; Fast Startup aware). So does an `hc run` child with its own tab. Codex sessions are not reopened, as on macOS. |
| **Native OS notifications** | Replaces Herdr's in-window toast with macOS Notification Center (`Herdr Notifier`, a small Swift app compiled at install). Silent while Herdr is frontmost (sound still plays), clears piled-up agent banners when you return to Herdr, clicks jump to the agent's tab. | Replaces the in-window toast with Windows notifications posted, removed and clicked through `herdr-toast.exe`, a C# program compiled at install. Same focus/clear behavior. |
| **Sheet tab bar (`sheet-tabs-custom`)** | Herdr 0.1.21's own `sheet-tabs` with four changes: position numbers (`1`, `2`, …) instead of live session titles on unnamed tabs, in the bar and in the hidden-tab list; no active-tab hover tooltip; no tab switching by scrolling over the bar; and the sidebar's session groups, a line in each group's color along the top of its tabs. A tab dragged among a group's tabs joins that group, one dragged among the other tabs leaves its group, and dragging a group's line moves the whole group. Installed with a `Herdr-Custom` layout that uses it. | The same mod and layout (Herdr's mod API is cross-platform). |
| **Session groups in the sidebar (`sheet-side-custom`)** | Herdr 0.1.21's own `sheet-side` with one addition: in the agents list grouped by space, a space's groups sit first under foldable, colored headers. Right-click menus and drag and drop group, move, reorder, rename, recolor and delete them without restarting anything, and the tab bar follows the list, a group's tabs side by side. Groups hold whole tabs: sessions split into one tab join and leave together, joined by a line on their left in the list. Agents do the same with a small `herdr-group` command that asks the sidebar. Installed with the same `Herdr-Custom` layout. | The same mod and layout. |
| **Ctrl+V image paste in Claude Code** | Works as is: Claude Code pastes clipboard images with Ctrl+V on macOS. | Optional, your choice at install: a small Herdr mod makes Ctrl+V paste a clipboard image into Claude Code inside Herdr (Claude Code's own key on Windows is Alt+V). Text paste, other programs, other Herdr layouts, and Claude Code outside Herdr are unchanged; the mod keeps Herdr's key settings current across Herdr updates. |
| **Agent skill (`herdr`)** | One space per repository (named after the repo), new tabs opened unnamed without stealing focus (`--focus false`), a group proposal when an agent opens a session related to others in its space, grouping on request after showing the plan (only with your yes), post-reboot recovery for tab-less `hc run` children from their `resume.*` labels, and how an agent finds its own terminal when its harness runs commands elsewhere (OpenCode's server, Codex's shared background server, where Codex then starts no agents through `hc`). Installed in both `~/.claude/skills` and `~/.agents/skills`, where Codex and Antigravity CLI read skills. | Same skill (with PowerShell guidance for unwrapped `hc send`). |
| **Update skill (`herdr-custom-update`)** | Asked to update herdr-custom, an agent (Claude Code, OpenCode, Codex or Antigravity CLI) checks the latest release, verifies the download against the SHA-256 GitHub publishes, and runs the installer only when the release differs from what is installed. Installed in both `~/.claude/skills` and `~/.agents/skills`. | Same skill. |
| **Settings, font & example theme** | `telemetry: false`, `font_ligatures: true`, D2Coding Nerd Font, macOS font smoothing off (`AppleFontSmoothing 0`), and an example Vira Graphene theme. | Same settings snippet and example theme (font smoothing is macOS-only). |

## Requirements & Notes

- **Herdr desktop app 0.1.21 or newer** (tested on 0.1.21 with `herdr-core` 0.1.23); the installer offers to update an older one.
- **macOS**: Tested on Apple Silicon macOS with Homebrew (for the app and the font) and the Command Line Tools (`python3` 3.9 or later, `swiftc`). Auto-resume supports `zsh`, `bash` (3.2 and 5) and `fish` (4) as the login shell; for another login shell the installer stops, and with your agreement your agent ports the shell side of auto-resume to it while everything else installs as shipped. A shell that cannot carry auto-resume gets everything but auto-resume, again with your agreement. The installer was also run in an empty home folder.
- **Windows**:
  - The installer starts on the built-in Windows PowerShell 5.1 and installs PowerShell 7 (`pwsh`, needed for the auto-resume shell hooks) with `winget` if you agree; the built-in .NET Framework `csc.exe` compiles the C# programs for the session record and notifications.
  - Assumes **native Windows mode**, not Herdr 0.1.19's WSL local mode (`Settings > Machines`), where local terminals, `hc`, and local mod `exec()` commands run inside Linux WSL, so the PowerShell auto-resume and WinRT notifications do not work there.
  - The installer and the Windows code were run on a Windows 11 machine, as a real update from the previous bundle with Herdr's own update from 0.1.20 to 0.1.21; what is still unverified is listed in the bundle's design documents.
- **Feedback & Contributing (macOS & Windows)**: Both bundles include `FEEDBACK.md`. You can share feedback or bug reports freely on [GitHub Issues](https://github.com/shyo21/herdr-custom/issues) (and optionally open a linked PR for general-purpose fixes). Your agent can prepare the post—scrubbing personal info and asking your explicit permission before posting directly or guiding you to post manually.

## Repository Layout

| Path | Description |
|---|---|
| `bundles/shared/` | Shared files included in both bundles: `FEEDBACK.md`, the `herdr` and `herdr-custom-update` agent skills, settings snippet, example theme, the `sheet-tabs-custom` tab bar and `sheet-side-custom` sidebar mods and their guides, and `LICENSE-APACHE` for the files derived from Herdr |
| `bundles/macos/` | macOS-specific agent instructions, the installer (`install.sh`, `install/`), the `Herdr-Custom` layout, auto-resume hooks & test suite (`herdr-resume.py`, `zsh`/`bash`/`fish`, OpenCode TUI plugin), the `toast-custom` mod and the `Herdr Notifier` app it posts through (`notify/herdr-notifier/`) |
| `bundles/windows/` | Windows-specific agent instructions, the installer (`install.ps1`, `install/`), the `Herdr-Custom` layouts, PowerShell auto-resume build, WinRT notification build, and the optional Ctrl+V image paste mod (`paste/`) |
| `build.py` | Standalone packager: run `python3 build.py` to build both macOS and Windows zips into `dist/<date>/` (gitignored; published via GitHub Releases). It also writes, for the installers, the hash of every version of each installed file in git history, and a build hash the update skill compares with the installed one |

## License

[MIT](LICENSE), except the tab bar mod (`bundles/shared/tabbar/sheet-tabs-custom/`), the sidebar mod (`bundles/shared/sidebar/sheet-side-custom/`) and the `Herdr-Custom` layouts, which are modified copies of Herdr's own `sheet-tabs` and `sheet-side` mods and `main` layout and stay under the [Apache License 2.0](bundles/shared/LICENSE-APACHE).
