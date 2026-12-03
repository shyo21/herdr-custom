**English** | [한국어](README.ko.md)

# herdr-custom

Agent-ready customization bundles for the [Herdr](https://herdr.dev) desktop app on macOS and Windows.

Instead of reading a long setup guide and wiring hooks, mods, and layouts by hand, download the zip for your OS from [Releases](https://github.com/shyo21/herdr-custom/releases/latest), unzip it, and hand the folder directly to your coding agent (Claude Code, OpenCode, etc.). Everything inside the bundle is written for the agent to install, configure, and verify with you.

## Quick Start

1. Download the bundle for your OS from the [latest release](https://github.com/shyo21/herdr-custom/releases/latest):
   - macOS: `herdr-app-handoff-macos.zip`
   - Windows: `herdr-app-handoff-windows.zip`
2. Unzip the archive anywhere convenient.
3. Hand the unzipped folder to your coding agent:
   - First install: *"Follow `HANDOFF.md` in this folder to set up Herdr."*
   - Updating an earlier bundle: *"Read `CHANGELOG.md` and follow the 'Updating an earlier install' section of `HANDOFF.md`."*

The agent asks you to pick your color theme; all other customizations are installed and verified step by step, asking before any destructive action.

## What's Included

| Feature | macOS | Windows |
|---|---|---|
| **Auto-resume after reboot** | Reopens Claude Code and OpenCode sessions by session ID after a reboot, logout, or core crash (Python + zsh hooks + OpenCode TUI plugin). Skips sessions you quit cleanly (`exit 0`). | Reopens Claude Code sessions by session ID (PowerShell 7 + profile hooks, Fast Startup aware). OpenCode is not included. |
| **Native OS notifications** | Replaces Herdr's in-window toast with macOS Notification Center (`terminal-notifier`). Silent while Herdr is frontmost (sound still plays), clears piled-up agent banners when you return to Herdr, clicks jump to the agent's tab. | Replaces the in-window toast with Windows WinRT toast notifications + compiled C# click handler (`herdr-toast.exe`). Same focus/clear behavior. |
| **Sheet tab bar (`sheet-tabs-custom`)** | Cloned from Herdr 0.1.19's `sheet-tabs`: position numbers (`1`, `2`, …) instead of live session titles on unnamed tabs, no active-tab hover tooltip, and scroll-wheel tab switching disabled. Uses Herdr 0.1.19's built-in `+` menu (`new-menu`). | Same `sheet-tabs-custom` mod edit (uses Herdr's cross-platform mod API). |
| **Agent skill (`herdr`)** | One space per repository (named after the repo), new tabs opened unnamed without stealing focus (`--focus false`), and post-reboot recovery for `hc run` children. | Same skill (with PowerShell guidance for unwrapped `hc send`). |
| **Settings, font & example theme** | `telemetry: false`, `font_ligatures: true`, D2Coding Nerd Font, macOS font smoothing off (`AppleFontSmoothing 0`), and an example Vira Graphene theme. | Same settings snippet and example theme (font smoothing is macOS-only). |

## Requirements & Notes

- **Herdr desktop app 0.1.19 or newer** (tested on 0.1.19 / 0.1.20 with `herdr-core` 0.1.23).
- **macOS**: Tested on Apple Silicon macOS with `zsh`, Homebrew, `python3`, and `terminal-notifier`.
- **Windows**:
  - Requires PowerShell 7 (`pwsh`) for auto-resume and notification scripts, plus the built-in .NET Framework `csc.exe` compiler for the notification click handler.
  - Assumes **native Windows mode**, not Herdr 0.1.19's WSL local mode (`Settings > Machines`), where local terminals, `hc`, and local mod `exec()` commands run inside Linux WSL.
  - The Windows auto-resume and notification builds come from real Windows 11 feedback; items not yet verified on Windows (including the 0.1.19 `sheet-tabs-custom` edit) are listed in the bundle.
- **Feedback & Contributing (macOS & Windows)**: Both bundles include `FEEDBACK.md`. When something breaks, needs adaptation for your environment, or you want to share results, your agent drafts a short sanitized Markdown report and, with your explicit approval, either opens a [GitHub Issue](https://github.com/shyo21/herdr-custom/issues) directly (when `gh` or a GitHub tool is available) or guides you to paste it manually. Once an issue is filed, if a verified, general-purpose fix is warranted, the agent can also ask your permission to open a linked pull request (`Closes #N` / `Refs #N`) after showing you the full sanitized diff.

## Repository Layout

| Path | Description |
|---|---|
| `bundles/shared/` | Shared files included in both bundles: `FEEDBACK.md`, `herdr` agent skill, settings snippet, example theme, and `sheet-tabs-custom` tab bar guide & reference |
| `bundles/macos/` | macOS-specific agent instructions, auto-resume hooks & test suite (`herdr-resume.py`, `zsh`, OpenCode TUI plugin), and `toast-custom` macOS Notification Center mod |
| `bundles/windows/` | Windows-specific agent instructions, PowerShell auto-resume build, and WinRT notification build |
| `build.py` | Standalone packager: run `python3 build.py` to build both macOS and Windows zips into `dist/<date>/` (gitignored; published via GitHub Releases) |

## License

[MIT](LICENSE)
