#!/usr/bin/env python3
"""Build the Herdr handoff zips into dist/<date>/.

Packages files purely from bundles/ (shared, macos, windows) into
dist/<date>/herdr-app-handoff-<os>.zip, where <date> is the newest entry of
that bundle's CHANGELOG.md. Fails if any file under bundles/ is left out.

    python3 build.py
"""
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
    "skill/herdr/SKILL.md",
    "settings/settings-snippet.json",
    "settings/themes/vira-graphene.json",
    "tabbar/TABBAR.md",
    "tabbar/reference/sheet-tabs-custom/main.js",
    "tabbar/reference/sheet-tabs-custom/mod.json",
)


BUNDLES = {
    "macos": SHARED + entries(
        "bundles/macos",
        "README.md",
        "CHANGELOG.md",
        "HANDOFF.md",
        "resume/DESIGN.md",
        "resume/herdr-resume.py",
        "resume/herdr-resume.zsh",
        "resume/sessionstart-hook.json",
        "resume/opencode/herdr-resume/tui.js",
        "notify/DESIGN.md",
        "notify/toast-custom/main.js",
        "notify/toast-custom/mod.json",
        "notify/herdr-notifier/herdr-notifier.swift",
        "notify/herdr-notifier/Info.plist",
    ) + entries(
        "bundles/macos",
        "resume/herdr-resume.test.sh",
        "notify/fake-agent.sh",
        mode=0o755,
    ),
    "windows": SHARED + entries(
        "bundles/windows",
        "README.md",
        "CHANGELOG.md",
        "HANDOFF.md",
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
    ),
}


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
            zip_path = out_dir / f"{top}.zip"
            zip_path.unlink(missing_ok=True)
            r = subprocess.run(["zip", "-rqX", str(zip_path), top], cwd=tmp)
            if r.returncode != 0:
                die(f"zip failed for {top}")
        print(f"{zip_path.relative_to(ROOT)}  ({len(files)} files)")

    unused = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "bundles").rglob("*")
                    if p.is_file() and p.name != ".DS_Store" and str(p.relative_to(ROOT)) not in used)
    if unused:
        die("files under bundles/ that no bundle includes: " + ", ".join(unused))


if __name__ == "__main__":
    main()
