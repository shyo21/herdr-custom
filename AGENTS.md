# AGENTS.md

Standalone public repository (`shyo21/herdr-custom`) holding the complete
source of the Herdr desktop app handoff bundles for macOS and Windows. Every
file packaged into the release zips lives directly under `bundles/`.

- **Readers.** Everything under `bundles/` is read only by the recipient's
  agent: write it in English, for an agent. Korean stays only where it quotes
  program output. Root `README.md` (English) and `README.ko.md` (Korean) are
  public-facing for humans and must stay in sync.
- **Ship finished, install with one script.** Every feature ships as the
  finished files the recipient's machine runs, and each bundle's installer
  (`bundles/macos/install.sh` with `install/*.py`, `bundles/windows/install.ps1`
  with `install/*.ps1`, one file per feature) installs or updates all of it.
  Only what cannot be decided here is left to the recipient's agent: the two
  choices below, steps only the person can take, and what the installer
  stops on. Never write a doc step that has the agent edit, clone or write
  code, except where the recipient's machine leaves no other way: the one
  case is the shell side of auto-resume for a macOS login shell with no
  build here (`resume/DESIGN.md` "Porting to another shell"). The
  installer is idempotent, stops with `STOP`/`NEXT` (exit 2) at anything
  unexpected or hard to undo, takes the person's agreement as
  `--yes`/`-Yes` keys, and backs up every file it replaces.
- **Layout.**
  - `bundles/shared/`: files shared by both macOS and Windows bundles
    (`FEEDBACK.md`, `LICENSE-APACHE`, `skill/`, `settings/`, `tabbar/`, `sidebar/`).
  - `bundles/macos/`: macOS-specific docs, the installer, the layout,
    auto-resume scripts for zsh, bash and fish, and `toast-custom`.
  - `bundles/windows/`: Windows-specific docs, the installer, the layouts,
    PowerShell auto-resume build, WinRT notification build, and the optional
    Ctrl+V image paste mod (`paste/`, Windows only: macOS Herdr already
    pastes images with Ctrl+V).
  - `build.py` packages `bundles/` into `dist/<date>/herdr-app-handoff-<os>.zip`
    with zero external dependencies. A file under `bundles/` that no zip
    includes fails the build. It also writes `install/known-files.json`, the
    SHA-256 of every version of each installed file in the branch's git
    history (CRLF read as LF), which lets the installer tell an earlier
    shipped copy, safe to replace, from someone's edit. Its `EARLIER` map
    names the paths earlier releases kept a file under.
- **Derived from Herdr.** `bundles/shared/tabbar/sheet-tabs-custom/`,
  `bundles/shared/sidebar/sheet-side-custom/` and the `Herdr-Custom` layouts
  are Herdr's own `sheet-tabs` and `sheet-side` mods and `main` layout at the
  version their `cloned_from` names, under Apache-2.0
  (`bundles/shared/LICENSE-APACHE`). Change only what this setup decided,
  keep the notice at the top of `main.js` listing every change, and when
  Herdr changes them, rebase onto the new upstream rather than patching.
- **Windows code.** `bundles/windows/resume/` (`.ps1`, `.cs`, the opencode
  plugin's `.js`), `bundles/windows/notify/toast-custom/` (`.js`, `.ps1`,
  `.cs`) and `bundles/windows/paste/paste-custom/` (`.js`) hold code verified
  on a Windows 11 machine, and so does `bundles/windows/install/`. Never
  ship PowerShell or C# code that has not run on Windows: test it on the
  Windows machine before the release that carries it. A change still waiting
  for that goes under "Not in the Windows code yet" in that design's "The
  Windows build", never into a step for the recipient's agent.
- **Build and releases.** `python3 build.py` writes
  `dist/<date>/herdr-app-handoff-<os>.zip`, `<date>` being the newest entry
  of that bundle's `CHANGELOG.md`. `dist/` is gitignored; publish the built
  zips as assets on a GitHub Release tagged `<date>`.
- **Changelog.** Every change gets a dated entry in each affected bundle's
  `CHANGELOG.md`. A file that moved or was renamed goes into `build.py`'s
  `EARLIER` map and the installer's cleanup step, not into steps for the
  recipient's agent.
- **Two choices.** The recipient's agent asks which theme the person wants,
  and on Windows whether to install the optional Ctrl+V image paste mod
  (`bundles/windows/paste/`); everything else (tab bar, font smoothing, the
  skill's rules) is installed as shipped, without asking.
- **Feedback and PRs (`bundles/shared/FEEDBACK.md`).** Both bundles let
  agents help file GitHub Issues (and optional linked PRs for general-purpose
  fixes) using GitHub's native features freely, without forcing a rigid
  format—requiring only personal-data scrubbing and explicit user permission
  before posting. Never commit third-party private data or `dist/` zips.
- **Commits.** `<type>: <Korean noun-phrase title>`, body in 해라체.
