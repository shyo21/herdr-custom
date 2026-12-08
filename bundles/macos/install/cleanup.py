"""What earlier copies of this bundle left that the current setup no longer uses."""
import json
import shutil

from common import APP_HOME, STATE, consent_stop, read_json

OLD_BANNERS = STATE / "old-banners.json"

OLD = [
    APP_HOME / "mods" / "system-toast",              # notifications before 2026-11-16
    APP_HOME / "layouts" / "Herdr-Notification.json",
    APP_HOME / "mods" / "tabs-custom",               # the tab bar before 2026-12-04
    APP_HOME / "mods" / "new-menu-custom",
]


def survey(ctx):
    """Runs before anything is replaced. Before 2026-12-07 the notification mod posted through
    terminal-notifier; the banners it left can only be removed with terminal-notifier. Their
    groups are kept in a file, so a run that stops before cleanup does not lose them."""
    mods = [APP_HOME / "mods" / m / "main.js" for m in ("toast-custom", "system-toast")]
    if not any(p.exists() and "terminal-notifier" in p.read_text() for p in mods):
        return
    shared = APP_HOME / "shared.json"
    data = read_json(shared) if shared.exists() else {}
    groups = [g for key in ("system-toast.posted", "toast-custom.posted")
              for g in (data.get(key) or []) if isinstance(g, str)]
    STATE.mkdir(parents=True, exist_ok=True)
    OLD_BANNERS.write_text(json.dumps(groups) + "\n")


def cleanup(ctx):
    if OLD_BANNERS.exists():
        tn = shutil.which("terminal-notifier", path=ctx.env["PATH"])
        if tn:
            groups = json.loads(OLD_BANNERS.read_text())
            for g in groups:
                ctx.run(tn, "-remove", g, check=False)
            ctx.changed(f"removed {len(groups)} banner(s) the terminal-notifier version had posted")
            ctx.tell_person("terminal-notifier is no longer used by Herdr; `brew uninstall terminal-notifier` "
                            "if nothing else on this Mac calls it")
        OLD_BANNERS.unlink()
    left = [p for p in OLD if p.exists()]
    if not left:
        ctx.ok("no pieces of earlier copies are left")
        return
    if "old-pieces" not in ctx.yes:
        consent_stop("old-pieces", "earlier copies of this bundle left pieces Herdr-Custom no longer uses: "
                     + ", ".join(map(str, left)) + "; they would be deleted (with a backup)")
    for p in left:
        ctx.save(p)
        shutil.rmtree(p) if p.is_dir() else p.unlink()
        ctx.changed(f"deleted {p} (backup in {ctx.backup})")
