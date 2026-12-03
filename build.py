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


def macos_resume(prefix):
    return [
        (f"{prefix}/herdr-resume.py", "bundles/macos/resume/herdr-resume.py", 0o644),
        (f"{prefix}/herdr-resume.zsh", "bundles/macos/resume/herdr-resume.zsh", 0o644),
        (f"{prefix}/herdr-resume.test.sh", "bundles/macos/resume/herdr-resume.test.sh", 0o755),
        (f"{prefix}/sessionstart-hook.json", "bundles/macos/resume/sessionstart-hook.json", 0o644),
    ]


BUNDLES = {
    "macos": SHARED + macos_resume("resume") + entries(
        "bundles/macos",
        "README.md",
        "CHANGELOG.md",
        "HANDOFF.md",
        "notify/NOTIFY.md",
        "notify/toast-custom/main.js",
        "notify/toast-custom/mod.json",
        "resume/DESIGN.md",
        "resume/opencode/herdr-resume/tui.js",
    ) + entries("bundles/macos", "notify/fake-agent.sh", mode=0o755),
    "windows": SHARED + macos_resume("auto-resume/reference") + entries(
        "bundles/windows",
        "README.md",
        "CHANGELOG.md",
        "HANDOFF.md",
        "auto-resume/DESIGN.md",
        "notify/DESIGN.md",
        "notify/fake-agent.ps1",
        # Windows code that ran on a Windows 11 machine; keep executable lines
        # as verified on Windows.
        "auto-resume/windows/herdr-resume.ps1",
        "auto-resume/windows/profile.ps1",
        "auto-resume/windows/herdr-resume.test.ps1",
        "auto-resume/windows/WIRING.md",
        "notify/windows/main.js",
        "notify/windows/mod.json",
        "notify/windows/toast.ps1",
        "notify/windows/herdr-toast.cs",
        "notify/windows/install-shortcut.ps1",
        "notify/windows/WIRING.md",
    ) + [
        ("notify/reference/fake-agent.sh", "bundles/macos/notify/fake-agent.sh", 0o644),
        ("notify/reference/main.js", "bundles/macos/notify/toast-custom/main.js", 0o644),
        ("notify/reference/mod.json", "bundles/macos/notify/toast-custom/mod.json", 0o644),
    ],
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
