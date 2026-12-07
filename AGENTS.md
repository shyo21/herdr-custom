# AGENTS.md

Standalone public repository (`shyo21/herdr-custom`) holding the complete
source of the Herdr desktop app handoff bundles for macOS and Windows. Every
file packaged into the release zips lives directly under `bundles/`.

- **Readers.** Everything under `bundles/` is read only by the recipient's
  agent: write it in English, for an agent. Korean stays only where it quotes
  program output. Root `README.md` (English) and `README.ko.md` (Korean) are
  public-facing for humans and must stay in sync.
- **Layout.**
  - `bundles/shared/`: files shared by both macOS and Windows bundles
    (`FEEDBACK.md`, `skill/`, `settings/`, `tabbar/`).
  - `bundles/macos/`: macOS-specific docs, auto-resume scripts, and
    `toast-custom`.
  - `bundles/windows/`: Windows-specific docs, PowerShell auto-resume build,
    WinRT notification build, and the optional Ctrl+V image paste mod
    (`paste/`, Windows only: macOS Herdr already pastes images with Ctrl+V).
  - `build.py` packages `bundles/` into `dist/<date>/herdr-app-handoff-<os>.zip`
    with zero external dependencies. A file under `bundles/` that no zip
    includes fails the build.
- **Windows code.** `bundles/windows/resume/` (`.ps1`, `.cs`, the opencode
  plugin's `.js`), `bundles/windows/notify/toast-custom/` (`.js`, `.ps1`,
  `.cs`) and `bundles/windows/paste/paste-custom/` (`.js`) hold code verified
  on a Windows 11 machine. Keep executable lines as
  verified on Windows; never edit PowerShell or C# code blindly from macOS.
  Changes needed on Windows go under "Not in the Windows code yet" in that
  design's "The Windows build" with a dated CHANGELOG entry until verified on
  Windows (via issue/PR feedback).
- **Build and releases.** `python3 build.py` writes
  `dist/<date>/herdr-app-handoff-<os>.zip`, `<date>` being the newest entry
  of that bundle's `CHANGELOG.md`. `dist/` is gitignored; publish the built
  zips as assets on a GitHub Release tagged `<date>`.
- **Changelog.** Every change a recipient must act on gets a dated entry in
  each affected bundle's `CHANGELOG.md`; a rename also gets steps in
  `HANDOFF.md`'s "Updating an earlier install".
- **Two choices.** The recipient's agent asks which theme the person wants,
  and on Windows whether to install the optional Ctrl+V image paste mod
  (`bundles/windows/paste/`); everything else (tab bar, font smoothing, the
  skill's rules) is applied as written, without asking.
- **Feedback and PRs (`bundles/shared/FEEDBACK.md`).** Both bundles let
  agents help file GitHub Issues (and optional linked PRs for general-purpose
  fixes) using GitHub's native features freely, without forcing a rigid
  format—requiring only personal-data scrubbing and explicit user permission
  before posting. Never commit third-party private data or `dist/` zips.
- **Commits.** `<type>: <Korean noun-phrase title>`, body in 해라체.
