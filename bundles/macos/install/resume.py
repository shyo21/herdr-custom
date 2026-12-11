"""Auto-resume: the script, the shell side for the person's shell, the Claude Code hook, the
opencode plugin, the agy hook, the test suite on the installed copies, and the backfill."""
import re
import shlex
import shutil
from pathlib import Path

from app import rc_files, shell_kind
from common import CLAUDE, HOME, RESUME, STATE, Fail, append_block, place, read_json, write_json

HOOK = ('CLAUDE_PLUGIN_DATA="$HOME/.claude/herdr-resume/data" python3 '
        '"$HOME/.claude/herdr-resume/herdr-resume.py" mark claude')
# A syntax highlighter has to stay the last thing zsh sources.
ZSH_LAST = r"(zsh-syntax-highlighting|fast-syntax-highlighting|F-Sy-H)"


def shell_file(kind):
    """Where the shell side goes. An earlier install may have put the zsh file elsewhere; the
    rc line that sources it says where."""
    if kind == "zsh":
        rc = rc_files(kind)[0]
        if rc.exists():
            m = re.search(r'source\s+"?([^"\s]*herdr-resume\.zsh)"?', rc.read_text())
            if m:
                return Path(m.group(1).replace("$HOME", str(HOME)).replace("${HOME}", str(HOME))).expanduser()
        return HOME / ".config" / "zsh" / "herdr-resume.zsh"
    if kind == "bash":
        return HOME / ".config" / "bash" / "herdr-resume.bash"
    return HOME / ".config" / "fish" / "herdr-resume.fish"


def home_path(p):
    return "$HOME/" + str(Path(p).relative_to(HOME))


def resume(ctx):
    if ctx.no_resume:
        ctx.say(f"skipped: auto-resume, which the person agreed to go without on {ctx.no_resume}")
        return
    script = RESUME / "herdr-resume.py"
    place(ctx, ctx.bundle / "resume" / "herdr-resume.py", script, "resume/herdr-resume.py", "resume-script")
    (RESUME / "data").mkdir(parents=True, exist_ok=True)
    if ctx.port:
        ctx.say(f"skipped: the {ctx.port} shell side, its rc lines and its tests are part of the port")
    else:
        kind = shell_kind(ctx)
        sh = shell_file(kind)
        place(ctx, ctx.bundle / "resume" / f"herdr-resume.{kind}", sh, f"resume/herdr-resume.{kind}", "resume-shell")
        source_lines(ctx, kind, sh)
    hook(ctx)
    opencode(ctx)
    agy(ctx)
    if not ctx.port:
        suite(ctx, kind, script, sh)
    r = ctx.run("python3", str(script), "backfill", env={**ctx.env, "CLAUDE_PLUGIN_DATA": str(RESUME / "data")})
    for line in r.stdout.splitlines():
        ctx.say(f"backfill: {line}")
    ctx.tell_person("shells and Claude Code sessions opened before this install are covered once they are "
                    "restarted (quit the agent, start a new shell, resume it)")
    ctx.tell_person("one real reboot when convenient, to see the conversations come back")


def source_lines(ctx, kind, sh):
    marker = "# herdr-custom: reopen agents after a reboot"
    p = home_path(sh)
    rcs = rc_files(kind)
    if kind == "zsh":
        if rcs[0].exists() and "herdr-resume.zsh" in rcs[0].read_text():
            ctx.ok(f"{rcs[0]} already sources herdr-resume.zsh")
            return
        append_block(ctx, rcs[0], marker, [f'[ -f "{p}" ] && source "{p}"'], before=ZSH_LAST)
    elif kind == "bash":
        append_block(ctx, rcs[0], marker, [f'[ -f "{p}" ] && source "{p}"'])
        append_block(ctx, rcs[1], marker, [f'[ -f "{p}" ] && source "{p}" login'])
    else:
        append_block(ctx, rcs[0], marker, [f'test -f "{p}"; and source "{p}"'])


def hook(ctx):
    path = CLAUDE / "settings.json"
    data = read_json(path) if path.exists() else {}
    starts = data.setdefault("hooks", {}).setdefault("SessionStart", [])
    ours = [h for group in starts for h in group.get("hooks", [])
            if "herdr-resume.py" in h.get("command", "") and "mark claude" in h.get("command", "")]
    if any(h["command"] == HOOK for h in ours):
        ctx.ok(f"{path} has the SessionStart hook")
        return
    if ours:
        # An earlier install's hook, pointing at another copy of the script.
        for h in ours:
            h["command"] = HOOK
            h["timeout"] = 10
    else:
        starts.append({"matcher": "*", "hooks": [{"type": "command", "command": HOOK, "timeout": 10}]})
    write_json(ctx, path, data)
    ctx.changed(f"set the SessionStart hook in {path}")


def opencode(ctx):
    exe = shutil.which("opencode", path=ctx.env["PATH"])
    if not exe:
        ctx.ok("opencode is not installed; its plugin is skipped")
        return
    version = ctx.run(exe, "--version", check=False).stdout.strip()
    if not re.search(r"(^|\s)v?2\.", version):
        ctx.say(f"skipped: the opencode plugin needs opencode 2.x, and this is {version or 'unknown'}")
        return
    conf = HOME / ".config" / "opencode"
    place(ctx, ctx.bundle / "resume" / "opencode" / "herdr-resume" / "tui.js", conf / "herdr-resume" / "tui.js",
          "resume/opencode/herdr-resume/tui.js", "opencode-plugin")
    cli = conf / "cli.json"
    data = read_json(cli) if cli.exists() else {}
    plugins = data.setdefault("plugins", [])
    if "./herdr-resume" in plugins:
        ctx.ok(f"{cli} lists the plugin")
        return
    plugins.append("./herdr-resume")
    write_json(ctx, cli, data)
    ctx.changed(f"added ./herdr-resume to plugins in {cli}")


def agy(ctx):
    """agy's PreInvocation hook. agy reads ~/.gemini/config/hooks.json again before each model call, so
    an agy already running is recorded from its next message."""
    if not shutil.which("agy", path=ctx.env["PATH"]):
        ctx.ok("agy is not installed; its hook is skipped")
        return
    script = RESUME / "herdr-resume-agy.sh"
    place(ctx, ctx.bundle / "resume" / "herdr-resume-agy.sh", script, "resume/herdr-resume-agy.sh", "agy-hook")
    path = HOME / ".gemini" / "config" / "hooks.json"
    data = read_json(path) if path.exists() else {}
    # agy splits the command as a shell does. The script must be agy's own child: herdr-resume.py
    # takes the hook's parent for agy.
    want = {"PreInvocation": [{"type": "command", "command": f"/bin/bash {shlex.quote(str(script))}", "timeout": 10}]}
    if data.get("herdr-resume") == want:
        ctx.ok(f"{path} has the agy hook")
        return
    data["herdr-resume"] = want
    write_json(ctx, path, data)
    ctx.changed(f"set the agy hook herdr-resume in {path}")


def suite(ctx, kind, script, sh):
    STATE.mkdir(parents=True, exist_ok=True)
    log = STATE / f"resume-test-{kind}.log"
    ctx.say(f"running the auto-resume test suite for {kind} on the installed copies (a few minutes)")
    env = dict(ctx.env)
    if kind != "zsh":
        env["HRT_SHELL_BIN"] = ctx.env["SHELL"]
    r = ctx.run("bash", str(ctx.bundle / "resume" / "herdr-resume.test.sh"), "--shell", kind, str(script), str(sh),
                env=env, check=False)
    log.write_text(r.stdout + r.stderr)
    if r.returncode != 0:
        tail = "\n".join((r.stdout + r.stderr).splitlines()[-15:])
        raise Fail(f"the auto-resume suite failed; full log in {log}:\n{tail}")
    ctx.ok(f"auto-resume suite passed ({log})")
