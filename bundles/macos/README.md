# Herdr app migration bundle (macOS)

This folder is written for a coding agent (Claude Code or similar). The
person hands you the whole folder; nothing in it is meant for them to read.

It moves the person from the herdr TUI to the Herdr desktop app with this
repository's setup (`https://github.com/shyo21/herdr-custom`): settings and
font, an example theme, the agent skill, auto-resume of conversations after a
reboot, notifications in the macOS Notification Center, and a change to the
tab bar. It was built and tested on an Apple Silicon Mac with zsh.

- First install: follow `HANDOFF.md` from the top.
- The person installed an earlier copy: read the entries of `CHANGELOG.md`
  newer than their copy, then follow the "Updating an earlier install"
  section of `HANDOFF.md`.

If an install or update fails, requires adapting steps for this Mac, or the
person wants to share results, `FEEDBACK.md` drafts a sanitized Markdown
report for GitHub Issues (`https://github.com/shyo21/herdr-custom/issues`),
posts it with permission or guides manual posting, and can optionally open a
linked PR after explicit approval.

Talk to the person in their language, and ask before anything `HANDOFF.md`
marks as hard to undo.
