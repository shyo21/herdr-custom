"""Notifications: the Herdr Notifier app (built here from source) and the toast-custom mod."""
import hashlib
import shutil

from common import APP_HOME, HOME, STATE, Fail, Stop, place

APP = HOME / "Applications" / "Herdr Notifier.app"
LSREGISTER = ("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework"
              "/Support/lsregister")
HERDR_ICON = "/Applications/Herdr.app/Contents/Resources/Herdr.icns"


def notify(ctx):
    notifier(ctx)
    dest = APP_HOME / "mods" / "toast-custom"
    for f in ("main.js", "mod.json"):
        place(ctx, ctx.bundle / "notify" / "toast-custom" / f, dest / f, f"notify/toast-custom/{f}", "toast-mod")
    ctx.herdr("check", str(dest))
    ctx.ok("herdr-app check passed for toast-custom")


def notifier(ctx):
    src = ctx.bundle / "notify" / "herdr-notifier"
    digest = hashlib.sha256((src / "herdr-notifier.swift").read_bytes() + (src / "Info.plist").read_bytes()).hexdigest()
    stamp = STATE / "notifier.sha256"
    binary = APP / "Contents" / "MacOS" / "herdr-notifier"
    if binary.exists() and stamp.exists() and stamp.read_text().strip() == digest:
        ctx.ok(f"{APP} is built from this bundle's source")
    else:
        if not shutil.which("swiftc", path=ctx.env["PATH"]):
            raise Stop("swiftc is missing (Apple's Command Line Tools)",
                       "ask the person to run `xcode-select --install` and finish its dialog, then run again")
        build = STATE / "notifier-build"
        if build.exists():
            shutil.rmtree(build)
        app = build / APP.name
        (app / "Contents" / "MacOS").mkdir(parents=True)
        (app / "Contents" / "Resources").mkdir()
        ctx.run("swiftc", "-O", "-swift-version", "5", "-o", str(app / "Contents" / "MacOS" / "herdr-notifier"),
                str(src / "herdr-notifier.swift"))
        shutil.copyfile(src / "Info.plist", app / "Contents" / "Info.plist")
        shutil.copyfile(HERDR_ICON, app / "Contents" / "Resources" / "Herdr.icns")
        ctx.run("codesign", "--force", "--sign", "-", str(app))
        ctx.save(APP)
        if APP.exists():
            shutil.rmtree(APP)
        APP.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(str(app), str(APP))
        shutil.rmtree(build)
        ctx.run(LSREGISTER, "-f", str(APP))
        stamp.write_text(digest + "\n")
        ctx.changed(f"built {APP}")
    # The first post asks for permission and waits up to two minutes for the answer.
    r = ctx.run(str(binary), "post", "herdr-setup-test", "Herdr", "herdr-custom setup test", check=False)
    if r.returncode != 0:
        raise Stop(f"the test notification failed: {(r.stderr or r.stdout).strip()}",
                   "ask the person to allow notifications for Herdr (System Settings > Notifications > Herdr; "
                   "Banners style), then run again")
    ctx.run(str(binary), "remove", "herdr-setup-test", check=False)
    ctx.ok("the notifier posted and removed a test banner")
