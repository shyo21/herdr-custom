# Feedback via GitHub Issues and optional linked PR (ask first)

This bundle is maintained at `https://github.com/shyo21/herdr-custom`. Sharing
what broke, what had to be adapted for this machine, or what held on Windows
helps fix the bundle for the next person.

Always file a **GitHub Issue first** (never open a PR without an issue), and
only consider an optional PR linked to that issue when a verified,
general-purpose fix is warranted and the person explicitly approves. Never
create a zip archive and never post anything without the person's approval of
the exact text or diff.

## When to offer

- **Proactively offer** when:
  - an install or update fails or stops partway;
  - code or steps had to be adapted for this machine's environment (for
    example a non-zsh shell on macOS, a different tool/font path, or an OS
    version difference);
  - on Windows, at the end of an install or update while items under "Not
    verified on Windows yet" remain in `auto-resume/DESIGN.md`,
    `notify/DESIGN.md`, or `HANDOFF.md` step 9 (`sheet-tabs-custom`).
- **On a clean macOS run** with no adaptations needed, draft a report only if
  the person asks to share results.

Always ask the person before drafting anything. If they say no, stop here.

## Step 1: Draft the GitHub Issue (write in English)

Keep the report short, factual, and ready to paste into a GitHub Issue.

- **Suggested title:** `[<macos|windows>] <short summary> (<bundle date>)`
  where `<bundle date>` is the newest `## YYYY-MM-DD` heading in
  `CHANGELOG.md`.
- **Environment:**
  - OS and version/build
  - Shell (e.g. `zsh`, `fish`, `PowerShell 7.x`)
  - `herdr-app --version`, `hc --version`, Claude Code (and OpenCode, if used)
    version (write `not installed` or `unavailable` if a check fails)
  - Bundle date (from `CHANGELOG.md`)
  - Windows only: whether Herdr's WSL local mode is enabled, and the font
    family name Windows registered
- **Summary:**
  - Feature statuses (`works as designed`, `adapted`, `partly works`,
    `failed`, `not attempted`) and which step failed or needed local changes.
  - Windows only: results for any items checked from "Not verified on Windows
    yet" and from the person's manual checks in `HANDOFF.md`.
  - Leave out extra features the person asked for beyond this bundle. If the
    person changed a bundle behaviour by taste, mention it in one line as
    "changed by user's choice".
- **Diffs and error output (snippets only):**
  - Include only unified diffs (`diff -u`) for bundle files you had to modify
    and/or the relevant error output inside fenced code blocks (wrap long
    blocks in `<details><summary>...</summary>...</details>`).
  - Never include full unmodified files, screenshots, or conversation
    transcripts, and do not create a zip archive.

## Personal values (mandatory before showing or posting)

Scrub all of the following from every issue title, body, diff, log, commit
message, and PR text, replacing them with neutral placeholders (`<user>`,
`<host>`, `<project>`, `<session>`, `<redacted>`):

- user names and home folder paths;
- company or organisation folder names (such as a work OneDrive path);
- computer names, host names, and remote machine names (`hc machine ls`);
- IP addresses;
- Windows SID;
- Claude Code / OpenCode session IDs (UUIDs shaped `8-4-4-4-12` hex);
- conversation titles;
- tokens, API keys, passwords, and email addresses;
- names and paths of the person's own projects and repositories.

Herdr's opaque terminal/tab/pane IDs (`t…`, `tb…`, `p…`) and public Windows
COM `Guid("…")` constants in `notify/windows/install-shortcut.ps1` may stay.

Run a quick check over the draft (and any PR diff) for the person's username,
hostname, UUIDs, and token patterns before showing it.

## Step 2: Review and file the GitHub Issue (always first)

1. **Show the complete final draft first.** Print the exact suggested title
   and the full sanitized Markdown body for the person to review, and remind
   them to check for any company or project names you might have missed. Edit
   whatever they ask. Never post anything before they approve the exact text.
2. **Check whether direct posting is available in this environment** (for
   example an authenticated GitHub CLI where `gh auth status` exits 0, or a
   connected GitHub MCP tool that can open issues on `shyo21/herdr-custom`).
   - **Path A — Direct posting is available:** Ask the person's explicit
     permission to open the GitHub Issue on `shyo21/herdr-custom` with the
     exact draft they just approved. Only on a clear yes, create the issue
     (for example write the body to a temporary file, run
     `gh issue create --repo shyo21/herdr-custom --title "<title>" --body-file "<file>"`,
     delete the temporary file) and print the created issue URL and number
     (`#<n>`). If posting fails or the person prefers to post manually, follow
     Path B.
   - **Path B — Direct posting is not available (no `gh`, not logged in, no
     network, or the person prefers manual posting):** Give clear steps:
     1. Open `https://github.com/shyo21/herdr-custom/issues/new`.
     2. Copy the suggested title and sanitized Markdown body shown above into
        the form (if the body is too long to copy comfortably from chat, save
        it to a local temporary `.md` file outside any cloud-synced folder,
        give them its path, and tell them they can delete it once submitted).
     3. Verify once more that no personal values remain and click **Submit
        new issue**.

## Step 3: Optional linked PR (only after the issue exists, ask first)

Skip this step unless **all** of the following hold:

- The issue is already filed (you have its issue number `#<n>`).
- You have a **verified, general-purpose** bug fix, documentation fix, or
  tested Windows update that helps other users—never personal-taste tweaks
  (theme choice, keybinds, personal extra features).
- Direct git and GitHub tooling (such as an authenticated `gh` CLI) is
  available to fork, push a branch, and open a PR against
  `shyo21/herdr-custom`.

When all three hold:

1. **Ask before starting PR work.** Explain which files in
   `shyo21/herdr-custom` (`bundles/shared/`, `bundles/macos/`,
   `bundles/windows/`, or root docs) you would update and ask whether the
   person wants you to prepare a PR linked to `#<n>`. If they say no, stop
   here—the issue alone is complete.
2. **Prepare on a clean fork and branch.** Clone a fork of
   `shyo21/herdr-custom` in a temporary directory outside any cloud-synced
   folder (e.g. `gh repo fork shyo21/herdr-custom --clone`), create a focused
   branch, apply only the general-purpose fix, and run `python3 build.py`
   (plus any applicable test suite) to confirm it builds cleanly. Never commit
   `dist/`, personal config files, or personal-taste changes.
3. **Review and approve before opening the PR.** Scrub personal values from
   the diff, commit message, PR title, and PR body. Show the person the full
   `git diff`, the PR title, and the PR body—linking the issue with
   `Closes #<n>` (if the PR resolves the whole issue) or `Refs #<n>` (if
   partial)—and ask explicit permission to push and create the PR.
4. **Open the PR and clean up.** Only on a clear yes, push the branch and run
   `gh pr create --repo shyo21/herdr-custom --title "<title>" --body-file "<file>"`,
   print the PR URL, and delete the temporary clone directory. If anything
   fails or the person declines, clean up the temporary clone and stop—the
   issue already holds the report.
