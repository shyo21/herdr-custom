# AGENTS.md

Public repository (`shyo21/herdr-custom`) holding the source of the Herdr
handoff bundles: zips handed to coding agents to set up the Herdr desktop app
with this setup. The maintainer's deployed setup (layout, mods, the herdr
skill, the auto-resume hooks) lives in their local chezmoi source,
`~/.local/share/chezmoi`; this repo never keeps a hand copy of it.

- **Readers.** Everything under `bundles/` is read only by the recipient's
  agent: write it in English, for an agent. Korean stays only where it quotes
  program output. Root `README.md` (English) and `README.ko.md` (Korean) are
  public-facing for humans and must stay in sync.
- **Layout.** `bundles/macos/` and `bundles/windows/` hold the files that
  exist only here. `build.py` lists every file of each zip and its source:
  `bundles/`, or chezmoi `main`, optionally through a patch in `patches/`
  that rewrites deployed paths into the bundle's install layout. A file in
  `bundles/` that no zip includes fails the build.
- **Windows code.** `bundles/windows/*/windows/` is code that ran on a
  Windows machine and came back through feedback. Here only its comments are
  edited (translated to English, checked line by line against the received
  copy); every other line stays as it ran. This Mac has no PowerShell or C#
  compiler to run it, so a macOS change the Windows code needs too is never
  made here. List it under "Not in the Windows code yet" in that design's
  "The Windows build", with a dated CHANGELOG entry: the recipient's agent
  makes and tests it on Windows. Code that comes back in feedback with the
  change replaces the shipped copy, and the item leaves the list.
- **Build and releases.** `python3 build.py` writes
  `dist/<date>/herdr-app-handoff-<os>.zip`, `<date>` being the newest entry
  of that bundle's `CHANGELOG.md`. `dist/` is gitignored; publish the built
  zips as assets on a GitHub Release tagged `<date>`. A change after a
  release gets a new dated entry rather than replacing a published date.
- **A patch that stops applying** means the chezmoi file changed in the
  patched lines. Regenerate it from the chezmoi file and the intended bundle
  copy:
  `diff -u --label chezmoi/<f> --label bundle/<f> <(git -C ~/.local/share/chezmoi show main:<path>) <bundle copy> > patches/<f>.patch`.
- **Changelog.** Every change a recipient must act on gets a dated entry in
  each affected bundle's `CHANGELOG.md`; a rename also gets steps in
  `HANDOFF.md`'s "Updating an earlier install".
- **Only the theme is a choice.** The recipient's agent asks which theme
  the person wants; everything else (tab bar, font smoothing, the skill's
  rules) is applied as written, without asking.
- **Feedback comes through GitHub Issues (`FEEDBACK.md`).** Both bundles
  share `bundles/macos/FEEDBACK.md`, which drafts a sanitized Markdown issue
  and posts it directly with permission (or guides manual posting). Legacy
  local feedback archives stay in gitignored `feedback/` and are never
  committed to this public repository.
- **Wiki.** The maintainer's homelab-wiki describes this repo in
  `local/macbook/herdr-app.md`; record changes in that folder's `log.md`.
- **Commits.** `<type>: <Korean noun-phrase title>`, body in 해라체.
