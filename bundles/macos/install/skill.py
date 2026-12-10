"""The agent skills: herdr at <Claude config>/skills/herdr/, and herdr-custom-update both there and
at ~/.agents/skills/herdr-custom-update/, where Codex and Antigravity CLI read skills."""
import json
import shutil

from common import CLAUDE, HOME, consent_stop, place, read_json

# The skills CLI that installed the herdr TUI's skill records it here.
LOCK = HOME / ".agents" / ".skill-lock.json"
AGENTS = HOME / ".agents" / "skills"
# Each skill: the files it ships and the skills folders it goes into.
SKILLS = {
    "herdr": (["SKILL.md"], [CLAUDE / "skills"]),
    "herdr-custom-update": (["SKILL.md", "fetch.py"], [CLAUDE / "skills", AGENTS]),
}


def skill(ctx):
    tui_skill(ctx, CLAUDE / "skills" / "herdr")
    for name, (files, roots) in SKILLS.items():
        for root in roots:
            install(ctx, name, files, root / name)


def tui_skill(ctx, dest_dir):
    lock = read_json(LOCK) if LOCK.exists() else {"skills": {}}
    if "herdr" not in lock.get("skills", {}):
        return
    if "tui-skill" not in ctx.yes:
        consent_stop("tui-skill", f"{dest_dir} holds the herdr TUI's skill (listed in {LOCK})")
    ctx.save(dest_dir)
    ctx.save(LOCK)
    if dest_dir.exists():
        shutil.rmtree(dest_dir)
    del lock["skills"]["herdr"]
    LOCK.write_text(json.dumps(lock, indent=2) + "\n")
    ctx.changed(f"removed the herdr TUI skill and its entry in {LOCK} (backup in {ctx.backup})")


def install(ctx, name, files, dest_dir):
    extra = sorted(p for p in dest_dir.iterdir() if p.name not in files) if dest_dir.exists() else []
    if extra:
        if "skill-folder" not in ctx.yes:
            consent_stop("skill-folder", f"{dest_dir} holds files this bundle never shipped: "
                         f"{', '.join(p.name for p in extra)}; they would be removed (with a backup)")
        ctx.save(dest_dir)
        for p in extra:
            shutil.rmtree(p) if p.is_dir() else p.unlink()
        ctx.changed(f"removed {', '.join(p.name for p in extra)} from {dest_dir} (backup in {ctx.backup})")
    for f in files:
        place(ctx, ctx.bundle / "skill" / name / f, dest_dir / f, f"skill/{name}/{f}", "skill")
