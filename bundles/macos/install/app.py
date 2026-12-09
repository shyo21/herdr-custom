"""The Herdr app and core, the login shell and its port, hc on the shell's PATH, the font, app
settings and font smoothing."""
import os
import re
import shutil
import time
from pathlib import Path

from common import (APP_HOME, HOME, MIN_HERDR, RESUME, STATE, Fail, Stop, append_block, consent_stop, copy_over,
                    herdr_app, read_json, sha256, version_tuple, write_json)

PRESETS = {"graphite", "ink", "moss", "paper"}
FONT_CASK = "font-d2coding-nerd-font"
SHELLS = ("zsh", "bash", "fish")
# A port is made from these; when either changes, or SHELL_API in herdr-resume.py, the port has to
# follow. PORT_COPY keeps the copies the port was made from, for the agent to compare.
PORT_BASE = ("resume/herdr-resume.bash", "resume/herdr-resume.fish")
PORT_COPY = STATE / "port-base"


def brew(ctx):
    for p in ("/opt/homebrew/bin/brew", "/usr/local/bin/brew"):
        if Path(p).exists():
            return p
    found = shutil.which("brew", path=ctx.env["PATH"])
    if found:
        return found
    raise Stop("Homebrew is not installed", "ask the person to install it (https://brew.sh), then run again")


def app(ctx):
    exe = herdr_app()
    if exe is None:
        ctx.run(brew(ctx), "install", "--cask", "herdr-app")
        ctx.changed("installed the Herdr app (Homebrew cask herdr-app)")
        raise Stop("the Herdr app was just installed",
                   "ask the person to open Herdr once (it installs herdr-core and hc), then run again")
    have = version_tuple(ctx.herdr("--version").stdout)
    if have < MIN_HERDR:
        if "herdr-update" not in ctx.yes:
            consent_stop("herdr-update",
                         f"Herdr {'.'.join(map(str, have))} is older than {'.'.join(map(str, MIN_HERDR))}, "
                         "which this setup needs. Updating restarts the Herdr window; terminals keep running")
        update(ctx, have)
    else:
        ctx.ok(f"Herdr {'.'.join(map(str, have))}")
    r = ctx.run("hc", "--version", check=False)
    if r.returncode != 0:
        raise Stop("hc (herdr-core) is not installed",
                   "ask the person to open Herdr once (it installs herdr-core and links hc), then run again")
    ctx.ok(r.stdout.strip())


def update(ctx, have):
    """Herdr's own update: check, download, restart into it. Each step is refused until the one
    before it has finished, so each is retried for a while."""
    def until(seconds, *args):
        deadline = time.time() + seconds
        while True:
            r = ctx.herdr("do", *args, check=False)
            if r.returncode == 0:
                return
            # Before 0.1.21 there is no download command: those versions download by themselves.
            if args[0] == "app.download_update" and "unknown command" in r.stdout + r.stderr:
                return
            if time.time() > deadline:
                raise Fail(f"herdr-app do {' '.join(args)} kept failing: {(r.stderr or r.stdout).strip()}")
            time.sleep(3)
    until(60, "app.check_updates")
    until(300, "app.download_update")
    until(300, "app.update")
    deadline = time.time() + 180
    while version_tuple(ctx.herdr("--version").stdout) < MIN_HERDR or ctx.herdr("status", check=False).returncode != 0:
        if time.time() > deadline:
            raise Fail("Herdr did not come back on a new enough version within 3 minutes")
        time.sleep(3)
    ctx.changed(f"updated Herdr from {'.'.join(map(str, have))} to {ctx.herdr('--version').stdout.strip()}")


def shell_name(ctx):
    return Path(ctx.env.get("SHELL", "")).name


def shell_kind(ctx):
    """The login shell, one this bundle has a build for: other_shell() settles any other before a step
    runs."""
    name = shell_name(ctx)
    if name not in SHELLS:
        raise Fail(f"no build for the login shell {name!r}, and no port was settled for it")
    return name


def shell_api(bundle):
    m = re.search(r"^SHELL_API = (\d+)$", (bundle / "resume" / "herdr-resume.py").read_text(), re.M)
    if not m:
        raise Fail("resume/herdr-resume.py names no SHELL_API")
    return int(m.group(1))


def port_base(ctx):
    """What a port made now is made from, as install.json keeps it."""
    return {"api": shell_api(ctx.bundle), "files": {p: sha256(ctx.bundle / p) for p in PORT_BASE}}


def keep_port_base(ctx):
    PORT_COPY.mkdir(parents=True, exist_ok=True)
    for p in (*PORT_BASE, "resume/herdr-resume.py"):
        copy_over(ctx.bundle / p, PORT_COPY / Path(p).name)


def other_shell(ctx, record):
    """Settles a login shell this bundle has no build for, before any step changes anything: sets
    ctx.port once its port is in place and the person agreed to it (--yes ported-shell), or
    ctx.no_resume once the person agreed to go without auto-resume (--yes no-resume); otherwise a
    Stop. install.json keeps either agreement; a kept port holds until the shell side it was made
    from changes."""
    name = shell_name(ctx)
    if not name:
        raise Stop("SHELL is not set", "run install.sh from a terminal of the person's login shell")
    if name in SHELLS:
        return
    if {"ported-shell", "no-resume"} <= ctx.yes:
        raise Stop("--yes ported-shell and --yes no-resume were both given",
                   "run again with only the one the person agreed to")
    if "no-resume" in ctx.yes or ("ported-shell" not in ctx.yes
                                  and (record.get("no_resume") or {}).get("name") == name):
        ctx.ok(f"the login shell {name} goes without auto-resume, as the person agreed")
        ctx.no_resume = name
        return
    kept = record.get("ported_shell") or {}
    if "ported-shell" not in ctx.yes:
        if kept.get("name") != name:
            raise Stop(f"the login shell is {name}, which this bundle has no build for",
                       "tell the person, then take one of two ways with their agreement, putting "
                       f"~/.local/bin on {name}'s PATH in either: port the shell side of auto-resume as "
                       "resume/DESIGN.md 'Porting to another shell' says and run again with "
                       f"--yes ported-shell; or, where {name} cannot give the port the hooks that section "
                       "needs, run again with --yes no-resume to install everything but auto-resume")
        now = port_base(ctx)
        if {"api": kept.get("api"), "files": kept.get("files")} != now:
            moved = [p for p in PORT_BASE if (kept.get("files") or {}).get(p) != now["files"][p]]
            if kept.get("api") != now["api"]:
                moved.append(f"SHELL_API in resume/herdr-resume.py ({kept.get('api')} to {now['api']})")
            raise Stop(f"the {name} port was made from a shell side that has changed since: {', '.join(moved)}",
                       f"compare {PORT_COPY} (what the port was made from) with this folder's resume/, carry "
                       f"the changes into the {name} port and pass its tests again, then run again with "
                       "--yes ported-shell")
    module = RESUME / "shells" / f"{name}.py"
    m = re.search(r"^API = (\d+)$", module.read_text(), re.M) if module.is_file() else None
    if not m or int(m.group(1)) != shell_api(ctx.bundle):
        raise Stop(f"the {name} port is not in place: {module} "
                   + ("is missing" if not module.is_file() else f"does not declare API = {shell_api(ctx.bundle)}"),
                   "finish the port as resume/DESIGN.md 'Porting to another shell' says, then run again "
                   "with --yes ported-shell")
    ctx.ok(f"the login shell {name} has a port ({module})")
    ctx.port = name


def bash_login_file():
    for f in (".bash_profile", ".bash_login", ".profile"):
        if (HOME / f).exists():
            return HOME / f
    return HOME / ".bash_profile"


def rc_files(kind):
    """The files a Herdr terminal's shell reads last, in the order the source lines go in."""
    if kind == "zsh":
        return [Path(os.environ.get("ZDOTDIR", HOME)) / ".zshrc"]
    if kind == "bash":
        return [HOME / ".bashrc", bash_login_file()]
    return [Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config")) / "fish" / "config.fish"]


def path(ctx):
    """hc on the PATH of a new Herdr terminal's shell, which reads the person's rc files."""
    if ctx.port or ctx.no_resume:
        ctx.say(f"skipped: hc on {ctx.port or ctx.no_resume}'s PATH is the agent's, as the first stop said "
                "(not checked)")
        return
    kind = shell_kind(ctx)
    sh = ctx.env.get("SHELL")
    env = {k: v for k, v in ctx.env.items() if not k.startswith("HC_")}
    env["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
    marker = "# herdr-custom: hc and herdr-core"
    try:
        r = ctx.run(sh, "-lic", "command -v hc", env=env, check=False, stdin=open(os.devnull), timeout=30)
    except Exception as e:  # a rc that waits for input
        raise Fail(f"could not run {sh} -lic to look for hc: {e}")
    if r.returncode == 0 and r.stdout.strip().splitlines()[-1:] and r.stdout.strip().splitlines()[-1].endswith("/hc"):
        ctx.ok("hc is on the login shell's PATH")
        return
    if kind == "fish":
        lines = ['contains -- $HOME/.local/bin $PATH; or set -gx PATH $HOME/.local/bin $PATH']
        append_block(ctx, rc_files(kind)[0], marker, lines)
    else:
        lines = ['case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac']
        for f in rc_files(kind):
            append_block(ctx, f, marker, lines)


def font(ctx):
    # Nerd Fonts names the patched D2Coding "D2Koding".
    found = sorted((HOME / "Library" / "Fonts").glob("D2[CK]oding*Nerd*"))
    if found:
        ctx.ok("D2Coding Nerd Font is installed")
        return
    ctx.run(brew(ctx), "install", "--cask", FONT_CASK)
    ctx.changed(f"installed the font ({FONT_CASK})")
    ctx.tell_person("restart Herdr: it reads the font list only when it starts")


def settings(ctx, first_install):
    path = APP_HOME / "settings.json"
    if not path.exists():
        raise Stop(f"{path} does not exist", "ask the person to open Herdr once, then run again")
    data = read_json(path)
    snippet = read_json(ctx.bundle / "settings" / "settings-snippet.json")
    before = dict(data)
    for k, v in snippet.items():
        if first_install or k not in data:
            data[k] = v
    if ctx.theme:
        data["theme"] = theme(ctx, ctx.theme)
    elif "theme" not in data:
        raise Stop("no theme is set and none was chosen",
                   "ask the person which theme they want (see HANDOFF.md 'Theme'), then run again with --theme <name or file>")
    if data != before:
        write_json(ctx, path, data)
        ctx.changed(f"merged {', '.join(sorted(k for k in data if data.get(k) != before.get(k)))} into {path}")
    else:
        ctx.ok(f"{path} has the bundle's settings")
    r = ctx.run("defaults", "read", "dev.herdr.app", "AppleFontSmoothing", check=False)
    if r.stdout.strip() != "0":
        ctx.run("defaults", "write", "dev.herdr.app", "AppleFontSmoothing", "-int", "0")
        ctx.changed("turned macOS font smoothing off for Herdr")
        ctx.tell_person("restart Herdr: font smoothing changes at its next start")
    else:
        ctx.ok("font smoothing is off for Herdr")


def theme(ctx, choice):
    """A preset name, the bundle's example (vira-graphene), a theme already in themes/, or a path to
    a theme file the agent made from the person's terminal theme."""
    themes = APP_HOME / "themes"
    if choice == "vira-graphene":
        copy_theme(ctx, ctx.bundle / "settings" / "themes" / "vira-graphene.json", themes)
        return choice
    if choice in PRESETS or (not Path(choice).suffix and (themes / f"{choice}.json").exists()):
        return choice
    src = Path(choice).expanduser()
    if src.suffix == ".json" and src.is_file():
        read_json(src)
        copy_theme(ctx, src, themes)
        return src.stem
    raise Stop(f"--theme {choice} is neither a preset ({', '.join(sorted(PRESETS))}), vira-graphene, "
               "a theme in themes/, nor a .json file", "run again with one of those")


def copy_theme(ctx, src, themes):
    dest = themes / src.name
    if dest.exists() and dest.read_bytes() == src.read_bytes():
        return
    ctx.save(dest)
    copy_over(src, dest)
    ctx.changed(f"installed theme {dest}")
