"""Installs this bundle's Herdr setup on a Mac, or updates an earlier install. Run through
../install.sh; HANDOFF.md says when and with which options.

Exit codes: 0 done; 2 stopped for something only the person or the agent can settle (the
lines STOP and NEXT say what); 1 a step failed (the line FAILED says which and why).
"""
import argparse
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import app  # noqa: E402
import cleanup  # noqa: E402
import notify  # noqa: E402
import resume  # noqa: E402
import skill  # noqa: E402
import tabbar  # noqa: E402
from common import APP_HOME, RESUME, STATE, Ctx, Fail, Stop, read_json  # noqa: E402

FEATURES = ["app", "font", "settings", "skill", "resume", "notify", "tabbar", "cleanup"]
CONSENTS = {
    "herdr-update": "update Herdr to 0.1.21 or newer (restarts the Herdr window)",
    "tui-skill": "remove the herdr TUI's skill and its skills-CLI lock entry",
    "skill-folder": "remove files this bundle never shipped from a skill folder it installs",
    "resume-script": "replace an edited ~/.claude/herdr-resume/herdr-resume.py",
    "resume-shell": "replace an edited shell file of auto-resume",
    "opencode-plugin": "replace an edited opencode plugin",
    "agy-hook": "replace an edited ~/.claude/herdr-resume/herdr-resume-agy.sh",
    "toast-mod": "replace an edited toast-custom mod",
    "tabbar": "replace an edited sheet-tabs-custom mod",
    "sidebar": "replace an edited sheet-side-custom mod",
    "layout": "replace a Herdr-Custom layout that differs from the shipped one",
    "skill": "replace an edited file of a skill this bundle installs",
    "skill-link": "replace a link at a skill folder this bundle installs with a folder of its own",
    "old-pieces": "delete the mods and layout earlier copies left",
    "ported-shell": "the agent ported auto-resume's shell side to a login shell this bundle has no build for, "
                    "and the person agreed",
    "no-resume": "install everything but auto-resume on a login shell this bundle has no build for, which "
                 "cannot be ported",
}


def bundle_date(bundle):
    m = re.search(r"^## (\d{4}-\d{2}-\d{2})$", (bundle / "CHANGELOG.md").read_text(), re.M)
    return m.group(1) if m else None


def build_id(bundle):
    """The id build.py gave this bundle, or None when it runs from a repository checkout."""
    stamp = bundle / "install" / "build.json"
    if not stamp.exists():
        return None
    b = read_json(stamp)
    if not (isinstance(b, dict) and isinstance(b.get("id"), str)):
        raise Fail(f"{stamp} names no build id; this folder is damaged, unzip the release again")
    return b["id"]


def main(argv):
    p = argparse.ArgumentParser(prog="install.sh", description=__doc__,
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--theme", help="first install: a preset (graphite, ink, moss, paper), vira-graphene, "
                   "or a theme .json made from the person's terminal theme")
    p.add_argument("--yes", action="append", default=[], metavar="KEY",
                   help="the person agreed to one step that stopped; keys: " + ", ".join(CONSENTS))
    p.add_argument("--only", help="comma-separated features to run: " + ", ".join(FEATURES))
    a = p.parse_args(argv)
    yes = [k for v in a.yes for k in v.split(",") if k]
    unknown = [k for k in yes if k not in CONSENTS]
    if unknown:
        p.error("unknown --yes key: " + ", ".join(unknown))
    only = FEATURES if not a.only else [f.strip() for f in a.only.split(",")]
    if any(f not in FEATURES for f in only):
        p.error("unknown feature in --only: " + a.only)

    bundle = Path(__file__).resolve().parent.parent
    ctx = Ctx(bundle, yes, a.theme, sys.stdout)
    record = STATE / "install.json"
    earlier = record.exists() or any(p.exists() for p in (
        APP_HOME / "mods" / "toast-custom", APP_HOME / "layouts" / "Herdr-Custom.json", RESUME / "herdr-resume.py"))
    ctx.say(f"herdr-custom macOS bundle {bundle_date(bundle)}: {'update' if earlier else 'first install'}")
    steps = {
        "app": lambda: (app.app(ctx), app.path(ctx)),
        "font": lambda: app.font(ctx),
        "settings": lambda: app.settings(ctx, first_install=not earlier),
        "skill": lambda: skill.skill(ctx),
        "resume": lambda: resume.resume(ctx),
        "notify": lambda: notify.notify(ctx),
        "tabbar": lambda: tabbar.tabbar(ctx),
        "cleanup": lambda: cleanup.cleanup(ctx),
    }
    kept = {}
    build = None
    try:
        build = build_id(bundle)
        kept = read_json(record) if record.exists() else {}
        if not isinstance(kept, dict):
            raise Stop(f"{record} holds a {type(kept).__name__}, not an object",
                       "show the person the file; it is this installer's own record and can be deleted")
        if "app" in only or "resume" in only:
            app.other_shell(ctx, kept)
        cleanup.survey(ctx)
        for f in FEATURES:
            if f in only:
                ctx.say(f"== {f}")
                steps[f]()
    except Stop as e:
        ctx.say(f"STOP: {e.reason}")
        ctx.say(f"NEXT: {e.needs}")
        return 2
    except Fail as e:
        ctx.say(f"FAILED: {e}")
        return 1
    new = dict(kept)
    if only == FEATURES:
        new.update(bundle=bundle_date(bundle), shell=ctx.env.get("SHELL"))
        # No id is recorded rather than an earlier zip's: herdr-custom-update then says it
        # cannot compare, instead of comparing against what is no longer installed.
        new.pop("build", None)
        if build:
            new["build"] = build
        if not ctx.port:
            new.pop("ported_shell", None)
        if not ctx.no_resume:
            new.pop("no_resume", None)
    if ctx.port and "ported-shell" in ctx.yes:
        new["ported_shell"] = {"name": ctx.port, **app.port_base(ctx)}
        new.pop("no_resume", None)
        app.keep_port_base(ctx)
    if ctx.no_resume and "no-resume" in ctx.yes:
        new["no_resume"] = {"name": ctx.no_resume}
        new.pop("ported_shell", None)
    if new != kept:
        STATE.mkdir(parents=True, exist_ok=True)
        record.write_text(json.dumps(new, indent=2) + "\n")
    if ctx.backup.exists():
        ctx.say(f"backups of everything changed: {ctx.backup}")
    ctx.say("DONE")
    for t in ctx.person:
        ctx.say(f"PERSON: {t}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
