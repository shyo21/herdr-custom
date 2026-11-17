# AGENTS.md

Source of the Herdr handoff bundles: zips the user hands to other people's
coding agents to move them from the herdr TUI to the Herdr desktop app with
the user's setup. The deployed setup itself (layout, mods, the herdr skill,
the auto-resume hooks) lives in the chezmoi source, `~/.local/share/chezmoi`;
this repo never keeps a hand copy of it.

- **Readers.** Everything under `bundles/` is read only by the recipient's
  agent: write it in English, for an agent. Korean stays only where it quotes
  program output. `README.md` at the root is for the user.
- **Layout.** `bundles/macos/` and `bundles/windows/` hold the files that
  exist only here. `build.py` lists every file of each zip and its source:
  `bundles/`, or chezmoi `main`, optionally through a patch in `patches/`
  that rewrites deployed paths into the bundle's install layout. A file in
  `bundles/` that no zip includes fails the build.
- **Windows code.** `bundles/windows/*/windows/` is code that ran on a
  recipient's Windows machine and came back through `feedback/`. Here only
  its comments are edited (translated to English, checked line by line
  against the received copy); every other line stays as it ran. This Mac has
  no PowerShell or C# compiler to run it, so a macOS change the Windows code
  needs too is never made here. List it under "Not in the Windows code yet"
  in that design's "The Windows build", with a dated CHANGELOG entry: the
  recipient's agent makes and tests it on Windows. Code that comes back in
  feedback with the change replaces the shipped copy, and the item leaves
  the list.
- **Build.** `python3 build.py` writes
  `dist/<date>/herdr-app-handoff-<os>.zip`, `<date>` being the newest entry
  of that bundle's `CHANGELOG.md`. `dist/` is committed and holds every
  version that was sent; a change after a send gets a new dated entry rather
  than rebuilding the sent date.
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
- **`feedback/`** holds what Windows recipients send back; the Windows
  bundle's `FEEDBACK.md` describes that zip. It is other people's
  environment data: the repo stays private.
- **Wiki.** The user's homelab-wiki describes this repo in
  `local/macbook/herdr-app.md`; record changes in that folder's `log.md`.
- **Commits.** `<type>: <Korean noun-phrase title>`, body in 해라체.
