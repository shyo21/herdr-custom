# Windows feedback (ask first)

The Windows code in this folder ran on one Windows machine before it came
here; the rest was built and tested on macOS, and each design still lists
what has not been verified on Windows. The maintainer wants every part to be
what actually worked on Windows, so that the next person there gets a bundle
that runs as it is. This step packs what you learned into one sanitized zip
the person can share via GitHub Issues
(`https://github.com/shyo21/herdr-custom/issues`).

## When

- At the end of a first install, after the report. If the person reboots
  during the install, ask once you have checked what the reboot did: this
  conversation comes back by itself only if it ran in a Herdr app tab with
  auto-resume installed (it then waits for the person to say continue);
  otherwise the person starts a new session in this folder and asks it to
  carry on from the reboot check. If they put the reboot off, ask anyway,
  mark the reboot as not verified, and tell them you can make the feedback
  again after a reboot if they ask.
- At the end of an update from an earlier copy of this folder, after the
  report.
- When the person stops an install or update partway or it fails, offer it
  then: a report of what broke is the most useful kind.

A "no" stands for this run only; ask again at the next update.

## Ask the person first

Make nothing, not even a staging folder, until the person says yes. Ask in
their language, and tell them:

- The maintainer of `shyo21/herdr-custom` welcomes a sanitized report of how
  these features were built on this Windows machine, to fix the Windows
  bundle for everyone who gets it next.
- What goes in: for each of the bundle's features, what was built, which of
  the bundle's assumptions held or failed, test results, and the final code.
  Their own requests beyond the bundle stay out.
- Personal values are removed first, and they see the result before it is
  zipped.
- They share the file themselves (for example by opening an issue at
  `https://github.com/shyo21/herdr-custom/issues`). You upload it nowhere.

If they say no, stop here; the install is complete without it.

## What goes in

Only the bundle's own features: the skill, settings and font, auto-resume,
notifications, and the tab bar. On an update, cover the
whole current state of those features, then what this update changed and
how it was carried over. Write it all in English in `REPORT.md`. For each
feature:

- **Status:** one of `works as designed` (the bundle's guidance for Windows
  held as written), `adapted` (it works, but some of that guidance had to
  change), `partly works` (say which behaviour fails), `failed`,
  `not attempted`.
- **Goal:** one line, as the bundle states it.
- **What was built:** the files, where they are installed (personal parts of
  paths replaced), how they are wired (profile lines, the `settings.json`
  hook entry, the layout's mod names, registry values), and every change you
  made to this folder's Windows code, with the reason.
- **Assumptions:** for each item of the "Not verified on Windows yet" lists
  in "The Windows build" of `auto-resume/DESIGN.md` and `notify/DESIGN.md`,
  what you saw. For each row of their tables, whether it held here as
  written, and if not, what was done instead and why. Add what they missed.
  Name the evidence: a command and what it printed, or a test.
- **Dead ends:** approaches that were tried and dropped, and why. A guess
  that failed is exactly what the maintainer has to remove.
- **Tests:** the suite you ran (this folder's, or one you wrote), the
  scenarios it covers, its last result, which guards you removed to show
  they matter, and what the real reboot did (or "reboot not verified").
- **How it was confirmed:** what the person or you saw it do on this machine
  (a notification appeared and cleared, a conversation reopened after the
  reboot), not only that it was built.
- **Not verified:** what you could not check, and why.

Then:

- **Bundle:** the newest date in this folder's `CHANGELOG.md`.
- **Environment:** Windows edition and build, PowerShell version (and whether
  Windows PowerShell 5.1 or PowerShell 7 runs the profile), Herdr app and core
  versions (`herdr-app --version`, `hc --version`), Claude Code version,
  opencode version if used, Python version if the build uses it, the font
  family name Windows registered, and whether WSL is attached.
- **Changed by the user's choice:** where the person had one of the bundle's
  behaviours work differently because they prefer it, one line naming the
  behaviour and "changed by the user's choice". In the code copies, put the
  bundle's own behaviour back in place of that change, and list in
  `REPORT.md` the lines that now differ from the installed code: those lines
  did not run here. The Windows adaptation of the bundle's behaviour stays.
  A change needed to make the bundle's stated behaviour work on Windows is
  not a preference: it goes in. When you cannot tell which it was, ask the
  person. Their theme is their taste and is not recorded.
- **The person's checks:** ask the person about each of these before you
  write the report, and record what they saw; where they cannot check one
  now, record that and why. The items are the ones `HANDOFF.md`'s report
  step leaves to them (Ctrl+V pasting an image into Claude Code, Ctrl+C with
  the Korean IME on, the theme and font, the reboot, notifications).
- **Suggested changes to the bundle:** what you would change in
  `HANDOFF.md` or the designs so the next Windows install goes straight
  through, as text.

Leave out features the person asked for that are not in the bundle, even when
they live in the same files: cut them from the copies and say in one line
that something was cut. Attach no conversation transcripts and no images
or screenshots (a picture holds whatever was on screen); the report is the
account.

## Personal values

Work on copies only; never edit the installed files. Make the staging
folder in a local folder no cloud service syncs (not under a Desktop,
Documents or Downloads folder that OneDrive or similar redirects): the copies
hold personal values until this step is done. In every copied file, replace
or remove:

- the Windows user name and home folder in paths (`<user>`, `~`), and folder
  names that carry an employer or organisation, such as a OneDrive folder;
- computer names, host names, machine names from `hc machine ls`, IP
  addresses, the Windows SID;
- Claude Code and opencode session IDs (`<session>`), and conversation
  titles;
- tokens, keys, passwords, email addresses (remove them);
- names and paths of the person's own projects and repositories.

Herdr's own IDs may stay: terminals (`t` plus a few letters and digits),
tabs (`tb` plus 32 hex digits) and panes (`p` plus 32 hex digits). Then search
the copies mechanically for the user name, the computer name, anything shaped
like a UUID (8-4-4-4-12 hex digits with dashes, the shape of a session ID),
and anything shaped like a token or key; nothing may remain. The one
exception: Windows interface and property ids written into code, such as
the `Guid("…")` of a COM declaration in `notify/windows/install-shortcut.ps1`,
are public constants and stay.

## Layout of the zip

```
herdr-windows-feedback-<YYYY-MM-DD>/
  REPORT.md            the report above
  code/
    auto-resume/       the final Windows build, its test suite, the profile
                       lines and the hook entry as installed
    notify/            the final notification build: main.js, mod.json,
                       toast.ps1, herdr-toast.cs, install-shortcut.ps1
                       (not the built .exe or the icon)
    tabbar/            the edited tab bar clone
    skill/             only if the skill had to change on Windows
    settings/          only the keys this bundle sets, where Windows needed
                       a different value (e.g. the font family name)
```

Copy the code as installed, after the cuts and replacements. Beside each
file, put a `.diff` against this folder's copy of it (`windows/` for the
Windows code, `tabbar/reference/` for the tab bar). Logs and
error output go in only where they show a failure, sanitized the same way.
Runtime state (resume records, shared state) is data, not code: leave it
out.

## Show, zip, hand over

1. Show the person the report summarized in their language, the full file
   list, and what was cut or replaced. Show `REPORT.md` itself if they want
   it. Change what they ask.
2. Once they agree, zip the staging folder as
   `herdr-windows-feedback-<YYYY-MM-DD>.zip` (no user name in it) in a local
   folder that no cloud service syncs: their Downloads folder, unless it is
   redirected to OneDrive or similar, then another local folder. Delete the
   staging folder. If they cancel instead, delete the staging folder and make
   no zip.
3. Tell them where the zip is, and that sharing it (for example by opening an
   issue at `https://github.com/shyo21/herdr-custom/issues`) is up to them.
