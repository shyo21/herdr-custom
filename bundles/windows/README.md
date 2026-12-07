# Herdr app migration bundle (Windows)

This folder is written for a coding agent (Claude Code or similar). The
person hands you the whole folder; nothing in it is meant for them to read.

It moves the person from the herdr TUI to the Herdr desktop app with this
repository's setup (`https://github.com/shyo21/herdr-custom`): settings, an
example theme and the agent skill, auto-resume of conversations after a
reboot, notifications that use Windows notifications instead of the in-window
toast, and a change to the tab bar. One part is the person's choice: a mod
that makes Ctrl+V paste images into Claude Code inside Herdr.
The setup was built on macOS. The Windows code for auto-resume and
notifications, and the tab bar edits, ran on one Windows machine and came
back from there; `HANDOFF.md` has you install that code and check with the
person what has not been verified on Windows yet.

- First install: follow `HANDOFF.md` from the top.
- The person installed an earlier copy: read the entries of `CHANGELOG.md`
  newer than their copy, then follow the "Updating an earlier install"
  section of `HANDOFF.md`.

At the end of either, or if something breaks or needs local adaptation,
`FEEDBACK.md` guides opening a GitHub Issue
(`https://github.com/shyo21/herdr-custom/issues`) and an optional linked PR
after scrubbing personal values and getting explicit permission, or guiding
manual posting when direct posting is unavailable.

Talk to the person in their language, and ask before anything `HANDOFF.md`
marks as hard to undo.
