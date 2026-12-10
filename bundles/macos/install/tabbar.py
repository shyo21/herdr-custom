"""The sheet-tabs-custom tab bar and sheet-side-custom sidebar mods, and the Herdr-Custom layout that uses them
and toast-custom."""
import json

from common import APP_HOME, Fail, consent_stop, place, read_json

TABBAR_FILES = ("main.js", "mod.json", "sidebar.js", "foot-left.svg", "foot-right.svg", "preview.svg")
SIDEBAR_FILES = ("agents.js", "groupmenus.js", "groups.js", "live.js", "main.js", "menus.js", "mod.json", "sidebar.js",
                 "spaces.js")


def tabbar(ctx):
    dest = APP_HOME / "mods" / "sheet-tabs-custom"
    for f in TABBAR_FILES:
        place(ctx, ctx.bundle / "tabbar" / "sheet-tabs-custom" / f, dest / f, f"tabbar/sheet-tabs-custom/{f}", "tabbar")
    ctx.herdr("check", str(dest))
    ctx.ok("herdr-app check passed for sheet-tabs-custom")
    sidebar(ctx)
    layout(ctx, ctx.bundle / "layout" / "Herdr-Custom.json")


def sidebar(ctx):
    dest = APP_HOME / "mods" / "sheet-side-custom"
    # The folders herdr-group's requests and the sidebar's answers pass through, there before the
    # mod (re)loads and starts watching.
    for d in ("requests", "results"):
        (APP_HOME / "groups" / d).mkdir(parents=True, exist_ok=True)
    for f in SIDEBAR_FILES:
        place(ctx, ctx.bundle / "sidebar" / "sheet-side-custom" / f, dest / f, f"sidebar/sheet-side-custom/{f}", "sidebar")
    place(ctx, ctx.bundle / "sidebar" / "herdr-group.py", dest / "herdr-group.py", "sidebar/herdr-group.py", "sidebar")
    ctx.herdr("check", str(dest))
    ctx.ok("herdr-app check passed for sheet-side-custom")


def same_layout(a, b):
    """Layouts compared as Herdr reads them: key order, number spelling and cloned_from aside."""
    def norm(x):
        x = {k: v for k, v in x.items() if k != "cloned_from"}
        return json.loads(json.dumps(x, sort_keys=True), parse_float=lambda s: round(float(s), 6))
    return norm(a) == norm(b)


def layout(ctx, src):
    dest = APP_HOME / "layouts" / "Herdr-Custom.json"
    # A link goes through place(), which replaces it only with consent: comparing what it points to
    # would leave the link, or write the shipped layout into the file it points to.
    if dest.exists() and not dest.is_symlink():
        if same_layout(read_json(dest), read_json(src)):
            if dest.read_bytes() != src.read_bytes():
                ctx.save(dest)
                dest.write_bytes(src.read_bytes())
                ctx.changed(f"rewrote {dest} as shipped (same layout)")
            else:
                ctx.ok(f"{dest} is current")
        else:
            if "layout" not in ctx.yes:
                consent_stop("layout", f"{dest} differs from the layout this bundle ships. It may be an earlier "
                             f"install's layout or hold someone's own blocks: compare it with {src}, and carry "
                             "over anything the person added after the run")
            place(ctx, src, dest, "layout/Herdr-Custom.json", "layout")
    else:
        place(ctx, src, dest, "layout/Herdr-Custom.json", "layout")
    ctx.herdr("do", "layout.switch", json.dumps({"name": "Herdr-Custom"}))
    status = json.loads(ctx.herdr("status").stdout)
    if status.get("layout") != "Herdr-Custom" or status.get("errors"):
        raise Fail(f"after switching, herdr-app status shows layout {status.get('layout')} and errors {status.get('errors')}")
    ctx.ok("Herdr shows the Herdr-Custom layout with no errors")
