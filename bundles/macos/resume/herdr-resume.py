#!/usr/bin/env python3
"""Reopen Claude Code, opencode and agy sessions in Herdr terminals after the terminal is lost.

The record is a set of hc labels on the terminal (resume.*). A flag file per
terminal under $CLAUDE_PLUGIN_DATA/herdr-resume/ holds the agent's pid, so the
shell's prompt hook can skip hc while the agent is still running. Beside it,
"<flag>.agy" holds "<agy pid> <conversation>" as last recorded, which
herdr-resume-agy.sh compares before it starts this script, and "<flag>.ending"
the record a pending delayed clear is for.

  mark claude                                SessionStart hook; the hook JSON on stdin
  mark opencode <session> <dir> <pid>        opencode TUI plugin
  mark agy <pid>                             herdr-resume-agy.sh, agy's PreInvocation hook, with
                                             agy's pid; the hook JSON on stdin
  start <shell pid> [zsh|bash|fish|<port>]   the terminal's top shell at startup: prints
                                             code for that shell (zsh when omitted) that
                                             reopens the session, or nothing. A shell with
                                             no build here names its port, shells/<port>.py
                                             beside this file
  prompt <exit code>                         a prompt in any shell of the terminal after the
                                             agent ended: drops the record on code 0
  command                                    a command about to run in any shell of the
                                             terminal: drops the record once its agent is gone
  backfill                                   records the agents already running (once, at install)
  later <terminal> <at> <shell>              the delayed clear an agy exit with code 0 starts, for the
                                             record with those resume.at and resume.shell

A loss is told apart from a normal exit by the terminal's top program: a kept
terminal comes back with a new one, while an agent that exits normally leaves
the top program in place (`exec "$0" -li` keeps its pid too). The record names
the top program it was made under as "<boot session>:<pid>", since pids restart
low after a reboot.

An agent that ended under the same top program keeps its record unless it
exited with code 0, which is how Claude Code and opencode end when the person
quits them. A shutdown kills the agent while the interactive shell, which
ignores SIGTERM, lives on to show a prompt. A kept record goes with the next
command run in the terminal. agy exits with 0 on TERM, HUP and INT as well, so
its 0 clears the record only LATER_S seconds on, from a detached job: a
shutdown ends that job first, and a stopped core leaves the record too.

Recording an agent also deletes the flags of terminals the core no longer lists:
a tab closed while its agent ran leaves one, with no shell left to delete it.
"""
import importlib.util
import json
import os
import re
import shlex
import socket
import subprocess
import sys
import time
from pathlib import Path

PREFIX = "resume."
KEYS = ("agent", "session", "cwd", "pid", "shell", "at")
GO_BASE_URL = "https://opencode.ai/inference/go/anthropic"  # claude-go exports this per session
COMMANDS = {
    "claude": ["claude", "--resume"],
    "claude-go": ["claude-go", "--resume"],
    "opencode": ["opencode", "--session"],
    "agy": ["agy", "-r"],
}
# How long after agy exits with 0 its record is cleared. The test suite shortens it.
LATER_S = float(os.environ.get("HERDR_RESUME_LATER_S", "10"))


class Fail(Exception):
    pass


def hc(*args):
    try:
        r = subprocess.run(["hc", *args], capture_output=True, text=True, timeout=10)
    except FileNotFoundError:
        raise Fail("hc 를 PATH 에서 찾지 못했습니다")
    if r.returncode != 0:
        raise Fail(f"hc {' '.join(args)} 가 실패했습니다: {r.stderr.strip() or r.returncode}")
    return r.stdout


def get(t):
    return json.loads(hc("get", t, "--json"))


def labels(info):
    return {k[len(PREFIX):]: v for k, v in (info.get("labels") or {}).items() if k.startswith(PREFIX)}


def boot():
    r = subprocess.run(["sysctl", "-n", "kern.bootsessionuuid"], capture_output=True, text=True)
    value = r.stdout.strip()
    if r.returncode != 0 or not value:
        raise Fail(f"부팅 세션 ID 를 읽지 못했습니다: {r.stderr.strip() or r.returncode}")
    return value


def env(name):
    value = os.environ.get(name)
    if not value:
        raise Fail(f"{name} 가 없습니다")
    return value


def flag(t):
    # One core per socket; the same address can exist on another core.
    sock = env("HC_TERMINAL_SOCKET").replace("/", "%")
    return Path(env("CLAUDE_PLUGIN_DATA")) / "herdr-resume" / f"{sock}-{t}"


def side(t, kind):
    """A file beside the flag: "agy" for the last agy record, "ending" for a pending clear."""
    path = flag(t)
    return path.with_name(f"{path.name}.{kind}")


def drop_flag(t):
    for path in (flag(t), side(t, "agy"), side(t, "ending")):
        path.unlink(missing_ok=True)


def record(t, agent, session, cwd, pid, top):
    hc("label", t,
       f"{PREFIX}agent={agent}", f"{PREFIX}session={session}", f"{PREFIX}cwd={cwd}",
       f"{PREFIX}pid={pid}", f"{PREFIX}shell={boot()}:{top}", f"{PREFIX}at={int(time.time() * 1000)}")
    write_flag(t, pid)
    # A record kept in another terminal for this conversation would reopen it after a
    # reboot even once it is ended here. Records from an earlier boot are left to start().
    for item in json.loads(hc("ls", "--json", "--label", f"{PREFIX}session={session}"))["terminals"]:
        other = item["address"]
        if other != t and ended_this_boot(labels(get(other)), session):
            clear(other)
    prune()


def write_flag(t, pid):
    path = flag(t)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(f"{pid}\n")


def prune():
    """Deletes the markers of terminals this core no longer has.

    A tab closed while its agent runs leaves its marker: no shell is left to delete it.
    Markers of other cores are left, since only this core can be asked."""
    prefix = flag("").name
    # The folder is read first: a terminal recorded after the list was taken would lose its marker.
    paths = list(flag("").parent.iterdir())
    there = {item["address"] for item in json.loads(hc("ls", "--all", "--json"))["terminals"]}
    failed = []
    for path in paths:
        t = path.name[len(prefix):].split(".")[0]  # "<t>", "<t>.agy" or "<t>.ending"
        # A longer socket path can start with this one; its markers carry a "-" after it.
        if path.name.startswith(prefix) and t.isalnum() and t not in there:
            try:
                path.unlink(missing_ok=True)
            except OSError as e:
                failed.append(f"{path.name} ({e.strerror})")
    if failed:
        raise Fail("남은 마커를 지우지 못했습니다: " + ", ".join(failed))


def clear(t):
    hc("label", t, *(f"{PREFIX}{k}=" for k in KEYS))
    drop_flag(t)


def alive(pid):
    if pid <= 0:
        return False
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def parents():
    out = subprocess.run(["ps", "-A", "-o", "pid=,ppid="], capture_output=True, text=True, check=True).stdout
    return {int(a): int(b) for a, b in (line.split() for line in out.splitlines() if line.strip())}


def chain(pid):
    table, seen = parents(), []
    while pid > 1 and pid not in seen:
        seen.append(pid)
        pid = table.get(pid, 0)
    return seen


def ended_this_boot(rec, session):
    """A record of this conversation whose agent ran in this boot and is gone."""
    if rec.get("session") != session or not rec.get("shell", "").startswith(f"{boot()}:"):
        return False
    pid = int(rec["pid"])
    return pid > 0 and not alive(pid)


def current(info, rec):
    """The record was made under the program now at the top of the terminal: no loss since."""
    return rec.get("shell") == f"{boot()}:{info['pid']}"


def leads_foreground(pid):
    """The process leads its tty's foreground group, by the kernel's account.

    A shell starts each job as its own group, so the agent the person runs leads one.
    A `claude -p` that a hook or the agent itself starts joins the agent's group
    without leading it. hc's own `foreground` lags a new program by a sampling
    interval, long enough to miss an agent marking itself at startup."""
    out = subprocess.run(["ps", "-o", "pgid=,tpgid=", "-p", str(pid)], capture_output=True, text=True).stdout.split()
    if len(out) != 2:
        raise Fail(f"프로세스 {pid} 의 프로세스 그룹을 읽지 못했습니다")
    pgid, tpgid = map(int, out)
    return pgid == tpgid == pid


def mark_claude():
    hook = json.load(sys.stdin)
    t = os.environ.get("HC_TERMINAL_ID")
    if not t:
        return  # not in a Herdr terminal
    sessions = Path.home() / ".claude" / "sessions"
    owner = next((p for p in chain(os.getppid()) if (sessions / f"{p}.json").exists()), None)
    if owner is None:
        raise Fail("이 훅을 띄운 Claude Code 프로세스를 찾지 못했습니다(~/.claude/sessions/<pid>.json 이 없습니다)")
    # A `claude -p` run from the agent's own shell inherits HC_TERMINAL_ID; only the
    # terminal's foreground Claude is the session to reopen.
    if not leads_foreground(owner):
        return
    record(t, "claude-go" if (os.environ.get("ANTHROPIC_BASE_URL") or "").rstrip("/") == GO_BASE_URL else "claude",
           hook["session_id"], hook["cwd"], owner, get(t)["pid"])


def go_session(session):
    """An existing claude record opened against OpenCode Go, from its transcript's route."""
    if not (Path.home() / ".local" / "state" / "claude-go" / "settings.json").is_file():
        return False
    root = Path.home() / ".claude" / "projects"
    if not root.is_dir():
        return False
    for path in root.glob(f"*/{session}.jsonl"):
        try:
            with path.open(encoding="utf-8", errors="ignore") as handle:
                head = handle.read(65536)
        except OSError:
            continue
        for line in head.splitlines():
            if "api-request-route" not in line:
                continue
            try:
                entry = json.loads(line)
            except json.JSONDecodeError:
                continue
            if (isinstance(entry, dict) and entry.get("type") == "api-request-route"
                    and entry.get("provider") == "customEndpoint"):
                return True
    return False


def mark_opencode(session, cwd, pid):
    t = os.environ.get("HC_TERMINAL_ID")
    if not t:
        return
    if not leads_foreground(int(pid)):
        return
    record(t, "opencode", session, cwd, int(pid), get(t)["pid"])


def mark_agy(pid):
    hook = json.load(sys.stdin)
    t = os.environ.get("HC_TERMINAL_ID")
    if not t:
        return
    pid = int(pid)
    out = subprocess.run(["ps", "-o", "comm=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
    # agy runs its hooks as its own children, which herdr-resume-agy.sh counts on to pass $PPID.
    if Path(out).name != "agy":
        raise Fail(f"이 훅을 띄운 프로세스 {pid} 가 agy 가 아닙니다: {out!r}")
    if not leads_foreground(pid):
        return  # an `agy -p` another program runs in this terminal
    # A sub-agent's calls carry its own conversationId; the root is the conversation to reopen.
    session = hook.get("rootConversationId")
    if not session:
        raise Fail(f"훅 입력에 rootConversationId 가 없습니다: {sorted(hook)}")
    record(t, "agy", session, hook["cwd"], pid, get(t)["pid"])
    side(t, "agy").write_text(f"{pid} {session}\n")


def winner(session):
    found = json.loads(hc("ls", "--json", "--label", f"{PREFIX}session={session}"))["terminals"]
    ranked = []
    for item in found:
        rec = labels(get(item["address"]))
        # start() in that terminal may have cleared it since the list was taken, reopening at once after a loss.
        if rec.get("session") == session:
            ranked.append((int(rec["at"]), item["address"]))
    if not ranked:
        raise Fail(f"{PREFIX}session={session} 를 단 터미널이 없습니다")
    return max(ranked)[1]


def fish_quote(s):
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"


# The shell code start() prints: a line on screen, then the reopen, keeping its exit code.
SHELLS = {
    "zsh": (shlex.quote, "print -r -- {}", "cd -- {} && {}", "_herdr_resume_exit=$?"),
    "bash": (shlex.quote, "printf '%s\\n' {}", "cd -- {} && {}", "_herdr_resume_exit=$?"),
    "fish": (fish_quote, "printf '%s\\n' {}", "cd {}; and {}", "set -g _herdr_resume_exit $status"),
}
# What a shell side relies on: the subcommands, their arguments and outputs, and the tuple a port's
# shells/<name>.py gives as SHELL. Bump it with any change a ported shell side has to follow:
# install.sh then stops for every port until it is brought up to date (resume/DESIGN.md).
SHELL_API = 1


def shell_code(kind):
    """The SHELLS entry for kind; for a shell with no build here, the one its port defines."""
    if kind in SHELLS:
        return SHELLS[kind]
    if not re.fullmatch(r"[A-Za-z0-9_-]+", kind):
        raise Fail(f"모르는 셸입니다: {kind}")
    path = Path(__file__).resolve().parent / "shells" / f"{kind}.py"
    if not path.is_file():
        raise Fail(f"모르는 셸입니다: {kind} ({path} 가 없습니다)")
    spec = importlib.util.spec_from_file_location(f"herdr_resume_shell_{kind}", path)
    if spec is None or spec.loader is None:
        raise Fail(f"{path} 를 모듈로 읽지 못했습니다")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    if getattr(mod, "API", None) != SHELL_API:
        raise Fail(f"{path} 의 API 는 {getattr(mod, 'API', None)} 이고 이 스크립트는 {SHELL_API} 입니다")
    code = getattr(mod, "SHELL", None)
    if not (isinstance(code, tuple) and len(code) == 4 and callable(code[0])
            and all(isinstance(s, str) for s in code[1:])):
        raise Fail(f"{path} 의 SHELL 이 (따옴표 함수, 출력, 이동과 실행, 종료 코드 보관) 네 칸이 아닙니다")
    return code


def start(shell, kind):
    quote, say, run, keep = shell_code(kind)
    t = env("HC_TERMINAL_ID")
    info = get(t)
    rec = labels(info)
    if not rec.get("session"):
        drop_flag(t)
        return
    if info["pid"] != shell:
        return  # a nested shell; only the terminal's own top shell reopens
    if current(info, rec):
        return  # `exec "$0" -li` kept the pid; the prompt decides on the agent's exit code
    if info.get("parent") and not (info.get("labels") or {}).get("herdr.space"):
        # An hc child without a tab: its parent reopens it from the labels, which
        # stay. The flag goes, so this shell's prompts stop asking. A child with a
        # tab (herdr.space) reopens itself, as its parent may be gone.
        drop_flag(t)
        return
    agent = rec["agent"]
    if agent == "claude" and go_session(rec["session"]):
        agent = "claude-go"
    if agent not in COMMANDS:
        raise Fail(f"모르는 에이전트입니다: {rec['agent']}")
    best = winner(rec["session"])
    if best != t:
        clear(t)
        note = "[재개 안 함] 같은 대화를 %s 에서 엽니다: %s" % (best, rec["session"])
        print(say.format(quote(note)))
        return
    cmd = [*COMMANDS[agent], rec["session"]]
    # Adopt the record into this shell with no live agent, so the first prompt after
    # the attempt drops it whether or not the agent started (the agent re-marks itself).
    hc("label", t, f"{PREFIX}pid=0", f"{PREFIX}shell={boot()}:{shell}")
    drop_flag(t)
    write_flag(t, 0)
    line = " ".join(quote(c) for c in cmd)
    print(say.format(quote("[재개] " + " ".join(shlex.quote(c) for c in cmd))))
    print(run.format(quote(rec["cwd"]), line))
    # The rest of the rc runs before the first prompt and would overwrite the exit code.
    print(keep)


def own_record(t):
    """This terminal's record, made under its current top program; None once it is gone."""
    info = get(t)
    rec = labels(info)
    if not rec.get("session"):
        drop_flag(t)
        return None
    if not current(info, rec):
        # start() settles every recovered terminal before its first prompt.
        raise Fail(f"기록({rec.get('shell')})이 이 터미널의 지금 셸({info['pid']})에서 만든 것이 아닙니다")
    return rec


def prompt(code):
    t = env("HC_TERMINAL_ID")
    rec = own_record(t)
    if rec is None:
        return
    pid = int(rec["pid"])
    if rec["agent"] == "agy" and code == 0 and not alive(pid):
        clear_later(t, rec)
    elif pid == 0:
        clear(t)  # a reopen whose agent never recorded itself; the next boot does not retry it
    elif not alive(pid) and code == 0:
        clear(t)


def clear_later(t, rec):
    """Starts the delayed clear of an agy record, once per record: every prompt until then asks."""
    ending = side(t, "ending")
    if ending.exists() and ending.read_text().strip() == rec["at"]:
        return
    ending.parent.mkdir(parents=True, exist_ok=True)
    ending.write_text(f"{rec['at']}\n")
    # The job outlives this prompt and the terminal; what it fails on goes to this log.
    with open(Path(env("CLAUDE_PLUGIN_DATA")) / "herdr-resume.log", "a") as log:
        subprocess.Popen([sys.executable, str(Path(__file__).resolve()), "later", t, rec["at"], rec["shell"]],
                         stdin=subprocess.DEVNULL, stdout=log, stderr=log, start_new_session=True)


def core_up():
    """Whether the core answers on its socket. Never asks hc: an hc command starts a stopped core,
    which brings its kept terminals back and reopens them."""
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(5)
    try:
        s.connect(env("HC_TERMINAL_SOCKET"))
        return True
    except (FileNotFoundError, ConnectionRefusedError):
        return False
    finally:
        s.close()


def later(t, at, shell):
    time.sleep(LATER_S)
    if not core_up():
        return  # the core stopped with the agent: the record stays for the next start
    there = {item["address"] for item in json.loads(hc("ls", "--all", "--json"))["terminals"]}
    if t not in there:
        return  # the tab was closed
    rec = labels(get(t))
    # Recorded again or cleared since; or start() took it over after a core crash to reopen it, which keeps resume.at.
    if rec.get("at") == at and rec.get("shell") == shell:
        clear(t)


def command():
    t = env("HC_TERMINAL_ID")
    rec = own_record(t)
    if rec is not None and not alive(int(rec["pid"])):
        clear(t)


def backfill():
    sessions = Path.home() / ".claude" / "sessions"
    for item in json.loads(hc("ls", "--json"))["terminals"]:
        t = item["address"]
        info = get(t)
        if labels(info).get("session"):
            print(f"{t}: 이미 기록돼 있습니다")
            continue
        fg = info.get("foreground") or {}
        pid = fg.get("pid")
        name = Path(str((fg.get("argv") or [""])[0])).name
        path = sessions / f"{pid}.json"
        if isinstance(pid, int) and path.exists():
            s = json.loads(path.read_text())
            agent = "claude-go" if go_session(s["sessionId"]) else "claude"
            record(t, agent, s["sessionId"], s["cwd"], pid, info["pid"])
            print(f"{t}: {agent} {s['sessionId']} 를 기록했습니다")
        elif name.startswith("opencode"):
            print(f"{t}: opencode 는 채우지 못했습니다. 그 TUI 를 다시 열면 기록됩니다")
        elif name == "agy":
            print(f"{t}: agy 는 다음 메시지를 보낼 때 기록됩니다")


def main(argv):
    if argv == ["mark", "claude"]:
        mark_claude()
    elif len(argv) == 5 and argv[:2] == ["mark", "opencode"]:
        mark_opencode(*argv[2:])
    elif len(argv) == 3 and argv[:2] == ["mark", "agy"]:
        mark_agy(argv[2])
    elif len(argv) in (2, 3) and argv[0] == "start":
        start(int(argv[1]), argv[2] if len(argv) == 3 else "zsh")
    elif len(argv) == 2 and argv[0] == "prompt":
        if not argv[1].isdigit():
            raise Fail(f"종료 코드가 숫자가 아닙니다: {argv[1]}")
        prompt(int(argv[1]))
    elif argv == ["command"]:
        command()
    elif argv == ["backfill"]:
        backfill()
    elif len(argv) == 4 and argv[0] == "later":
        later(*argv[1:])
    else:
        raise Fail(f"알 수 없는 사용법입니다: {' '.join(argv)}")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except Fail as e:
        print(f"herdr-resume: {e}", file=sys.stderr)
        sys.exit(1)
