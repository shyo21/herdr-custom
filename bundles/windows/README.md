# Herdr app migration bundle (Windows)

This folder is written for a coding agent (Claude Code or similar). The
person hands you the whole folder; nothing in it is meant for them to read.

It moves the person from the herdr TUI to the Herdr desktop app with this
repository's setup (`https://github.com/shyo21/herdr-custom`): settings, an
example theme and the agent skill, auto-resume of conversations after a
reboot, notifications that use Windows notifications instead of the in-window
toast, and a change to the tab bar.
The setup was built on macOS. The Windows code for auto-resume and
notifications, and the tab bar edits, ran on one Windows machine and came
back from there; `HANDOFF.md` has you install that code and check with the
person what has not been verified on Windows yet.

- First install: follow `HANDOFF.md` from the top.
- The person installed an earlier copy: read the entries of `CHANGELOG.md`
  newer than their copy, then follow the "Updating an earlier install"
  section of `HANDOFF.md`.

At the end of either, or if something breaks or needs local adaptation,
`FEEDBACK.md` has you ask the person whether to draft a sanitized Markdown
report for GitHub Issues (`https://github.com/shyo21/herdr-custom/issues`),
post it directly with their approval when possible or guide them to post it
manually, and optionally open a linked PR for verified general-purpose fixes
with explicit permission.

Talk to the person in their language, and ask before anything `HANDOFF.md`
marks as hard to undo.
