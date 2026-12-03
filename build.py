#!/usr/bin/env python3
"""Build the Herdr handoff zips into dist/<date>/.

Documents come from bundles/; code comes from the chezmoi source at its main
branch, so a bundle never carries a stale hand copy of deployed code. A patch
in patches/ turns a deployed path into the bundle's install layout and must
apply exactly: when it does not, the chezmoi file changed under it, and the
patch is regenerated (AGENTS.md).

    python3 build.py [--chezmoi PATH]
"""
import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import NoReturn

ROOT = Path(__file__).resolve().parent
SKILL = "private_dot_claude/skills/my/skills/herdr/SKILL.md"
MODS = "dot_config/herdr-app/mods"
HOOKS = "private_dot_claude/skills/my/hooks"
TUI = "private_dot_claude/skills/my/dot_opencode/herdr-resume/tui.js"
ZSH = "dot_config/zsh/herdr-resume.zsh"

# (path in the bundle, source, mode). A source is ("repo", path under the
# repo), ("chezmoi", path in the chezmoi source) or ("chezmoi", path, patch).
SHARED = [
    ("FEEDBACK.md", ("repo", "bundles/macos/FEEDBACK.md"), 0o644),
    ("skill/herdr/SKILL.md", ("chezmoi", SKILL), 0o644),
    ("settings/settings-snippet.json", ("repo", "bundles/macos/settings/settings-snippet.json"), 0o644),
    ("settings/themes/vira-graphene.json", ("repo", "bundles/macos/settings/themes/vira-graphene.json"), 0o644),
    ("tabbar/TABBAR.md", ("repo", "bundles/macos/tabbar/TABBAR.md"), 0o644),
] + [
    (f"tabbar/reference/{m}/{f}", ("chezmoi", f"{MODS}/{m}/{f}"), 0o644)
    for m in ("sheet-tabs-custom",) for f in ("main.js", "mod.json")
]


def resume(prefix):
    return [
        (f"{prefix}/herdr-resume.py", ("chezmoi", f"{HOOKS}/executable_herdr-resume.py"), 0o644),
        (f"{prefix}/herdr-resume.zsh", ("chezmoi", ZSH, "herdr-resume.zsh.patch"), 0o644),
        (f"{prefix}/herdr-resume.test.sh", ("chezmoi", f"{HOOKS}/executable_herdr-resume.test.sh", "herdr-resume.test.sh.patch"), 0o755),
        (f"{prefix}/sessionstart-hook.json", ("repo", "bundles/macos/resume/sessionstart-hook.json"), 0o644),
    ]


def docs(bundle, *paths, mode=0o644):
    return [(p, ("repo", f"bundles/{bundle}/{p}"), mode) for p in paths]


BUNDLES = {
    "macos": SHARED + resume("resume") + docs(
        "macos", "README.md", "CHANGELOG.md", "HANDOFF.md", "notify/NOTIFY.md", "resume/DESIGN.md",
    ) + docs("macos", "notify/fake-agent.sh", mode=0o755) + [
        ("resume/opencode/herdr-resume/tui.js", ("chezmoi", TUI, "tui.js.patch"), 0o644),
        ("notify/toast-custom/main.js", ("chezmoi", f"{MODS}/toast-custom/main.js"), 0o644),
        ("notify/toast-custom/mod.json", ("chezmoi", f"{MODS}/toast-custom/mod.json"), 0o644),
    ],
    "windows": SHARED + resume("auto-resume/reference") + docs(
        "windows", "README.md", "CHANGELOG.md", "HANDOFF.md",
        "auto-resume/DESIGN.md", "notify/DESIGN.md", "notify/fake-agent.ps1",
        # Windows code that ran on a recipient's machine (feedback/); only its
        # comments are edited here.
        "auto-resume/windows/herdr-resume.ps1", "auto-resume/windows/profile.ps1",
        "auto-resume/windows/herdr-resume.test.ps1", "auto-resume/windows/WIRING.md",
        "notify/windows/main.js", "notify/windows/mod.json", "notify/windows/toast.ps1",
        "notify/windows/herdr-toast.cs", "notify/windows/install-shortcut.ps1",
        "notify/windows/WIRING.md",
    ) + [
        ("notify/reference/fake-agent.sh", ("repo", "bundles/macos/notify/fake-agent.sh"), 0o644),
        ("notify/reference/main.js", ("chezmoi", f"{MODS}/toast-custom/main.js"), 0o644),
        ("notify/reference/mod.json", ("chezmoi", f"{MODS}/toast-custom/mod.json"), 0o644),
    ],
}


def die(msg) -> NoReturn:
    sys.exit(f"build.py: {msg}")


def chezmoi_file(src, path):
    r = subprocess.run(["git", "-C", str(src), "show", f"main:{path}"], capture_output=True)
    if r.returncode != 0:
        die(f"chezmoi main has no {path}: {r.stderr.decode().strip()}")
    return r.stdout


def patched(data, patch, tmp):
    orig = tmp / "orig"
    out = tmp / "out"
    orig.write_bytes(data)
    r = subprocess.run(["patch", "-s", "-F0", "-o", str(out), str(orig), str(ROOT / "patches" / patch)],
                       capture_output=True, text=True)
    if r.returncode != 0:
        die(f"patches/{patch} does not apply to the chezmoi file any more:\n{r.stdout}{r.stderr}")
    return out.read_bytes()


def newest_date(changelog):
    m = re.search(r"^## (\d{4}-\d{2}-\d{2})$", changelog.read_text(), re.M)
    if not m:
        die(f"{changelog} has no '## YYYY-MM-DD' entry")
    return m.group(1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--chezmoi", default=str(Path.home() / ".local/share/chezmoi"))
    args = ap.parse_args()
    src = Path(args.chezmoi)
    rev = subprocess.run(["git", "-C", str(src), "rev-parse", "--short", "main"],
                         capture_output=True, text=True)
    if rev.returncode != 0:
        die(f"not a chezmoi git source: {src}")

    used = set()
    for name, files in BUNDLES.items():
        date = newest_date(ROOT / "bundles" / name / "CHANGELOG.md")
        top = f"herdr-app-handoff-{name}"
        out_dir = ROOT / "dist" / date
        out_dir.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory() as t:
            tmp = Path(t)
            stage = tmp / top
            for dest, source, mode in files:
                if source[0] == "repo":
                    used.add(source[1])
                    data = (ROOT / source[1]).read_bytes()
                else:
                    data = chezmoi_file(src, source[1])
                    if len(source) == 3:
                        data = patched(data, source[2], tmp)
                f = stage / dest
                f.parent.mkdir(parents=True, exist_ok=True)
                f.write_bytes(data)
                f.chmod(mode)
            zip_path = out_dir / f"{top}.zip"
            zip_path.unlink(missing_ok=True)
            r = subprocess.run(["zip", "-rqX", str(zip_path), top], cwd=tmp)
            if r.returncode != 0:
                die(f"zip failed for {top}")
        print(f"{zip_path.relative_to(ROOT)}  ({len(files)} files, chezmoi {rev.stdout.strip()})")

    unused = sorted(str(p.relative_to(ROOT)) for p in (ROOT / "bundles").rglob("*")
                    if p.is_file() and p.name != ".DS_Store" and str(p.relative_to(ROOT)) not in used)
    if unused:
        die("files under bundles/ that no bundle includes: " + ", ".join(unused))


if __name__ == "__main__":
    main()
