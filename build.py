#!/usr/bin/env python3
"""Build the Herdr handoff zips into dist/<date>/.

Packages files purely from bundles/ (shared, macos, windows) into
dist/<date>/herdr-app-handoff-<os>.zip, where <date> is the newest entry of
that bundle's CHANGELOG.md. Fails if any file under bundles/ is left out.
Each zip also gets install/known-files.json: the SHA-256 of every version of
each file the installer places that this repository's history holds, so the
installer can tell an earlier shipped copy from someone's edit; and
install/build.json, whose id is a hash of every other file in the zip, which
the installer records so the herdr-custom-update skill can tell a release
from what is installed, a same-day re-release included.

    python3 build.py
"""
import hashlib
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import NoReturn

ROOT = Path(__file__).resolve().parent


def entries(base, *paths, mode=0o644):
    return [(p, f"{base}/{p}", mode) for p in paths]


SHARED = entries(
    "bundles/shared",
    "FEEDBACK.md",
    "LICENSE-APACHE",
    "skill/herdr/SKILL.md",
    "skill/herdr-custom-update/SKILL.md",
    "settings/settings-snippet.json",
    "settings/themes/vira-graphene.json",
    "tabbar/TABBAR.md",
    "tabbar/sheet-tabs-custom/main.js",
    "tabbar/sheet-tabs-custom/mod.json",
    "tabbar/sheet-tabs-custom/sidebar.js",
    "tabbar/sheet-tabs-custom/foot-left.svg",
    "tabbar/sheet-tabs-custom/foot-right.svg",
    "tabbar/sheet-tabs-custom/preview.svg",
    "sidebar/SIDEBAR.md",
    "sidebar/groups.test.mjs",
    "sidebar/live.test.mjs",
    "sidebar/sheet-side-custom/agents.js",
    "sidebar/sheet-side-custom/groupmenus.js",
    "sidebar/sheet-side-custom/groups.js",
    "sidebar/sheet-side-custom/live.js",
    "sidebar/sheet-side-custom/main.js",
    "sidebar/sheet-side-custom/menus.js",
    "sidebar/sheet-side-custom/mod.json",
    "sidebar/sheet-side-custom/sidebar.js",
    "sidebar/sheet-side-custom/spaces.js",
)


BUNDLES = {
    "macos": SHARED + entries(
        "bundles/macos",
        "README.md",
        "CHANGELOG.md",
        "HANDOFF.md",
        "install/main.py",
        "install/common.py",
        "install/app.py",
        "install/skill.py",
        "install/resume.py",
        "install/notify.py",
        "install/tabbar.py",
        "install/cleanup.py",
        "skill/herdr-custom-update/fetch.py",
        "layout/Herdr-Custom.json",
        "resume/DESIGN.md",
        "resume/herdr-resume.py",
        "resume/herdr-resume.zsh",
        "resume/herdr-resume.bash",
        "resume/herdr-resume.fish",
        "resume/sessionstart-hook.json",
        "resume/opencode/herdr-resume/tui.js",
        "notify/DESIGN.md",
        "notify/toast-custom/main.js",
        "notify/toast-custom/mod.json",
        "notify/herdr-notifier/herdr-notifier.swift",
        "notify/herdr-notifier/Info.plist",
    ) + entries(
        "bundles/macos",
        "install.sh",
        "resume/herdr-resume.test.sh",
        "resume/herdr-resume-agy.sh",
        "sidebar/herdr-group.py",
        "sidebar/herdr-group.test.py",
        "skill/herdr-custom-update/fetch.test.py",
        "notify/fake-agent.sh",
        mode=0o755,
    ),
    "windows": SHARED + entries(
        "bundles/windows",
        "README.md",
        "CHANGELOG.md",
        "HANDOFF.md",
        "install.ps1",
        "install/main.ps1",
        "install/common.ps1",
        "install/app.ps1",
        "install/skill.ps1",
        "install/resume.ps1",
        "install/notify.ps1",
        "install/paste.ps1",
        "install/tabbar.ps1",
        "install/cleanup.ps1",
        "skill/herdr-custom-update/fetch.ps1",
        "skill/herdr-custom-update/fetch.test.ps1",
        "layout/Herdr-Custom.json",
        "layout/Herdr-Custom.paste.json",
        "resume/DESIGN.md",
        # Windows code verified on a Windows 11 machine; keep executable lines
        # as verified on Windows.
        "resume/herdr-resume.cs",
        "resume/herdr-resume.ps1",
        "resume/herdr-resume.test.ps1",
        "resume/profile.ps1",
        "resume/opencode/herdr-resume/tui.js",
        "notify/DESIGN.md",
        "notify/fake-agent.ps1",
        "notify/toast-custom/main.js",
        "notify/toast-custom/mod.json",
        "notify/toast-custom/herdr-toast.cs",
        "notify/toast-custom/install-shortcut.ps1",
        "paste/DESIGN.md",
        "paste/paste-custom/main.js",
        "paste/paste-custom/keys.js",
        "paste/paste-custom/rebase.js",
        "paste/paste-custom/mod.json",
        "sidebar/herdr-group.ps1",
        "sidebar/herdr-group.test.ps1",
    ),
}


# Earlier paths a shipped file had, so their versions count as shipped too.
EARLIER = {
    "bundles/shared/tabbar/sheet-tabs-custom/main.js": ["bundles/shared/tabbar/reference/sheet-tabs-custom/main.js"],
    "bundles/shared/tabbar/sheet-tabs-custom/mod.json": ["bundles/shared/tabbar/reference/sheet-tabs-custom/mod.json"],
}


def git(*args):
    r = subprocess.run(["git", *args], cwd=ROOT, capture_output=True)
    if r.returncode != 0:
        die(f"git {' '.join(args)} failed: {r.stderr.decode().strip()}")
    return r.stdout


def digest(data):
    """SHA-256 with CRLF read as LF: a file Herdr cloned on Windows has CRLF line ends."""
    return hashlib.sha256(data.replace(b"\r\n", b"\n")).hexdigest()


def known_files(files):
    """Zip path -> sorted digests of every version of its source in this branch's history."""
    out = {}
    for dest, src_rel, _mode in files:
        digests = {digest((ROOT / src_rel).read_bytes())}
        for path in [src_rel, *EARLIER.get(src_rel, [])]:
            for commit in git("rev-list", "HEAD", "--", path).decode().split():
                blob = subprocess.run(["git", "show", f"{commit}:{path}"], cwd=ROOT, capture_output=True)
                if blob.returncode == 0:
                    digests.add(digest(blob.stdout))
        out[dest] = sorted(digests)
    return out


def build_id(stage):
    """Hash of every file staged so far, by path and content: equal for equal zips."""
    h = hashlib.sha256()
    for f in sorted(p for p in stage.rglob("*") if p.is_file()):
        h.update(f.relative_to(stage).as_posix().encode() + b"\0")
        h.update(hashlib.sha256(f.read_bytes()).digest())
    return h.hexdigest()


def die(msg) -> NoReturn:
    sys.exit(f"build.py: {msg}")


def newest_date(changelog):
    m = re.search(r"^## (\d{4}-\d{2}-\d{2})$", changelog.read_text(), re.M)
    if not m:
        die(f"{changelog} has no '## YYYY-MM-DD' entry")
    return m.group(1)


def main():
    used = set()
    for name, files in BUNDLES.items():
        date = newest_date(ROOT / "bundles" / name / "CHANGELOG.md")
        top = f"herdr-app-handoff-{name}"
        out_dir = ROOT / "dist" / date
        out_dir.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory() as t:
            tmp = Path(t)
            stage = tmp / top
            for dest, src_rel, mode in files:
                src = ROOT / src_rel
                if not src.is_file():
                    die(f"missing source file: {src_rel}")
                used.add(src_rel)
                f = stage / dest
                f.parent.mkdir(parents=True, exist_ok=True)
                f.write_bytes(src.read_bytes())
                f.chmod(mode)
            known = stage / "install" / "known-files.json"
            known.write_text(json.dumps(known_files(files), indent=1, sort_keys=True) + "\n")
            known.chmod(0o644)
            build = stage / "install" / "build.json"
            build.write_text(json.dumps({"id": build_id(stage)}) + "\n")
            build.chmod(0o644)
            zip_path = out_dir / f"{top}.zip"
            zip_path.unlink(missing_ok=True)
            r = subprocess.run(["zip", "-rqX", str(zip_path), top], cwd=tmp)
            if r.returncode != 0:
                die(f"zip failed for {top}")
        print(f"{zip_path.relative_to(ROOT)}  ({len(files)} files)")

    unused = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "bundles").rglob("*")
                    if p.is_file() and p.name != ".DS_Store" and "__pycache__" not in p.parts
                    and str(p.relative_to(ROOT)) not in used)
    if unused:
        die("files under bundles/ that no bundle includes: " + ", ".join(unused))


if __name__ == "__main__":
    main()
