"""The agent skills, herdr and herdr-custom-update, each at <Claude config>/skills/<name>/ and at
~/.agents/skills/<name>/, where Codex and Antigravity CLI read skills. Both are real copies: a skills
folder that is a link would put these files wherever it points."""
import json
import os
import shutil

from common import CLAUDE, HOME, consent_stop, place, read_json

# The skills CLI that installed the herdr TUI's skill records it here.
LOCK = HOME / ".agents" / ".skill-lock.json"
AGENTS = HOME / ".agents" / "skills"
# Each skill: the files it ships and the skills folders it goes into.
SKILLS = {
    "herdr": (["SKILL.md"], [CLAUDE / "skills", AGENTS]),
    "herdr-custom-update": (["SKILL.md", "fetch.py"], [CLAUDE / "skills", AGENTS]),
}


def skill(ctx):
    tui_skill(ctx, [CLAUDE / "skills" / "herdr", AGENTS / "herdr"])
    for name, (files, roots) in SKILLS.items():
        for root in roots:
            install(ctx, name, files, root / name)


def remove(path):
    """Removes a file or a folder, or only the link where path is one."""
    if path.is_symlink() or path.is_file():
        path.unlink()
    elif path.exists():
        shutil.rmtree(path)


def tui_skill(ctx, dest_dirs):
    """The skills CLI keeps the TUI's skill at ~/.agents/skills/herdr and links agents' folders to it."""
    lock = read_json(LOCK) if LOCK.exists() else {"skills": {}}
    if "herdr" not in lock.get("skills", {}):
        return
    held = [d for d in dest_dirs if d.exists() or d.is_symlink()]
    where = f", in {', '.join(map(str, held))}" if held else ""
    if "tui-skill" not in ctx.yes:
        consent_stop("tui-skill", f"the herdr TUI's skill is installed (listed in {LOCK}{where})")
    for d in held:
        ctx.save(d)
        remove(d)
    ctx.save(LOCK)
    del lock["skills"]["herdr"]
    LOCK.write_text(json.dumps(lock, indent=2) + "\n")
    ctx.changed(f"removed the herdr TUI skill{where} and its entry in {LOCK} (backup in {ctx.backup})")


def install(ctx, name, files, dest_dir):
    if dest_dir.is_symlink():
        if "skill-link" not in ctx.yes:
            consent_stop("skill-link", f"{dest_dir} is a link to {os.readlink(dest_dir)}; it would become a folder "
                         f"of its own with this bundle's files (what it shows now is backed up)")
        ctx.save(dest_dir)
        dest_dir.unlink()
        ctx.changed(f"replaced the link {dest_dir} with a folder (backup in {ctx.backup})")
    extra = sorted(p for p in dest_dir.iterdir() if p.name not in files) if dest_dir.exists() else []
    if extra:
        if "skill-folder" not in ctx.yes:
            consent_stop("skill-folder", f"{dest_dir} holds files this bundle never shipped: "
                         f"{', '.join(p.name for p in extra)}; they would be removed (with a backup)")
        ctx.save(dest_dir)
        for p in extra:
            remove(p)
        ctx.changed(f"removed {', '.join(p.name for p in extra)} from {dest_dir} (backup in {ctx.backup})")
    for f in files:
        place(ctx, ctx.bundle / "skill" / name / f, dest_dir / f, f"skill/{name}/{f}", "skill")
