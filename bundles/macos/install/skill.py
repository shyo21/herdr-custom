"""The herdr agent skill at <Claude config>/skills/herdr/."""
import json
import shutil

from common import CLAUDE, HOME, consent_stop, place, read_json

# The skills CLI that installed the herdr TUI's skill records it here.
LOCK = HOME / ".agents" / ".skill-lock.json"


def skill(ctx):
    src = ctx.bundle / "skill" / "herdr" / "SKILL.md"
    dest_dir = CLAUDE / "skills" / "herdr"
    lock = read_json(LOCK) if LOCK.exists() else {"skills": {}}
    if "herdr" in lock.get("skills", {}):
        if "tui-skill" not in ctx.yes:
            consent_stop("tui-skill", f"{dest_dir} holds the herdr TUI's skill (listed in {LOCK})")
        ctx.save(dest_dir)
        ctx.save(LOCK)
        if dest_dir.exists():
            shutil.rmtree(dest_dir)
        del lock["skills"]["herdr"]
        LOCK.write_text(json.dumps(lock, indent=2) + "\n")
        ctx.changed(f"removed the herdr TUI skill and its entry in {LOCK} (backup in {ctx.backup})")
    extra = sorted(p for p in dest_dir.iterdir() if p.name != "SKILL.md") if dest_dir.exists() else []
    if extra:
        if "skill-folder" not in ctx.yes:
            consent_stop("skill-folder", f"{dest_dir} holds files this bundle never shipped: "
                         f"{', '.join(p.name for p in extra)}; they would be removed (with a backup)")
        ctx.save(dest_dir)
        for p in extra:
            shutil.rmtree(p) if p.is_dir() else p.unlink()
        ctx.changed(f"removed {', '.join(p.name for p in extra)} from {dest_dir} (backup in {ctx.backup})")
    place(ctx, src, dest_dir / "SKILL.md", "skill/herdr/SKILL.md", "skill")
