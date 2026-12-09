"""What every feature of the macOS installer shares: paths, backups, JSON edits, shipped-file
checks, and the two ways a step ends early (Stop for the agent, Fail for a defect)."""
import datetime
import filecmp
import hashlib
import json
import os
import shutil
import subprocess
from pathlib import Path

HOME = Path.home()
APP_HOME = HOME / ".config" / "herdr-app"
CLAUDE = Path(os.environ.get("CLAUDE_CONFIG_DIR") or HOME / ".claude")
# The resume scripts and the shell files name this folder themselves, whatever CLAUDE_CONFIG_DIR says.
RESUME = HOME / ".claude" / "herdr-resume"
STATE = HOME / ".local" / "state" / "herdr-custom"
MIN_HERDR = (0, 1, 21)


class Stop(Exception):
    """The installer cannot go on without the person or the agent: says what to do, exit code 2."""

    def __init__(self, reason, needs):
        super().__init__(reason)
        self.reason = reason
        self.needs = needs


class Fail(Exception):
    """Something that should not happen: a command failed or a file is not what it must be."""


def consent_stop(key, reason):
    raise Stop(reason, f"ask the person; if they agree, run again with --yes {key}")


class Ctx:
    def __init__(self, bundle, yes, theme, out):
        self.bundle = bundle
        self.yes = set(yes)
        self.theme = theme
        self.out = out
        self.backup = HOME / f"herdr-backup-{datetime.date.today().isoformat()}"
        self.person = []  # what only the person can do, said at the end
        # A login shell with no build here (app.other_shell): ported by the agent, or going without
        # auto-resume.
        self.port = None
        self.no_resume = None
        self.env = dict(os.environ)
        local_bin = str(HOME / ".local" / "bin")
        if local_bin not in self.env.get("PATH", "").split(":"):
            self.env["PATH"] = local_bin + ":" + self.env.get("PATH", "")

    def say(self, line):
        print(line, file=self.out, flush=True)

    def changed(self, what):
        self.say(f"changed: {what}")

    def ok(self, what):
        self.say(f"ok: {what}")

    def tell_person(self, what):
        if what not in self.person:
            self.person.append(what)

    def save(self, path):
        """Copies path into the dated backup folder, keeping its place under HOME. The first copy
        of the day stays: a later run must not replace the state before the first change."""
        path = Path(path).absolute()
        if not path.exists():
            return
        try:
            rel = path.relative_to(HOME)
        except ValueError:
            rel = Path(*path.parts[1:])
        dest = self.backup / rel
        if dest.exists():
            return
        dest.parent.mkdir(parents=True, exist_ok=True)
        if path.is_dir():
            shutil.copytree(path, dest, symlinks=True)
        else:
            shutil.copy2(path, dest)

    def run(self, *args, check=True, **kw):
        r = subprocess.run(list(args), capture_output=True, text=True, env=kw.pop("env", self.env), **kw)
        if check and r.returncode != 0:
            raise Fail(f"{' '.join(map(str, args))} exited {r.returncode}: {(r.stderr or r.stdout).strip()}")
        return r

    def herdr(self, *args, check=True):
        return self.run(str(herdr_app()), *args, check=check)


def herdr_app():
    for p in (HOME / ".local" / "bin" / "herdr-app", Path("/Applications/Herdr.app/Contents/MacOS/Herdr")):
        if p.exists():
            return p
    return None


def version_tuple(text):
    parts = text.strip().split()[-1].split(".")
    try:
        return tuple(int(p) for p in parts[:3])
    except ValueError:
        raise Fail(f"cannot read a version from {text!r}")


def read_json(path):
    try:
        return json.loads(Path(path).read_text())
    except json.JSONDecodeError as e:
        raise Stop(f"{path} is not plain JSON ({e})",
                   "fix the file by hand (comments and trailing commas are not read), then run again")


def write_json(ctx, path, data):
    path = Path(path)
    ctx.save(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    tmp = path.with_name(path.name + ".herdr-custom-tmp")
    tmp.write_text(text)
    os.replace(tmp, path)


def sha256(path):
    """With CRLF read as LF, as build.py computes known-files.json."""
    return hashlib.sha256(Path(path).read_bytes().replace(b"\r\n", b"\n")).hexdigest()


def known(ctx):
    if not hasattr(ctx, "_known"):
        ctx._known = json.loads((ctx.bundle / "install" / "known-files.json").read_text())
    return ctx._known


def copy_over(src, dest):
    """Copies src to dest. A link at dest is replaced by the file: copying onto it would write
    into the file it points to and leave the link."""
    dest = Path(dest)
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.is_symlink():
        dest.unlink()
    shutil.copyfile(src, dest)


def place(ctx, src, dest, key, consent):
    """Installs a shipped file. An installed copy that is an earlier shipped version of the same file
    (known-files.json, under key) is replaced; any other content is someone's edit, and is replaced
    only with consent, after a backup."""
    src, dest = Path(src), Path(dest)
    if dest.is_symlink() and dest.resolve() == src.resolve():
        ctx.ok(f"{dest} links to this bundle")
        return False
    if dest.exists() and not dest.is_symlink() and filecmp.cmp(src, dest, shallow=False):
        ctx.ok(f"{dest} is current")
        return False
    if dest.exists() or dest.is_symlink():
        if dest.is_symlink() and consent not in ctx.yes:
            consent_stop(consent, f"{dest} is a link to {os.readlink(dest)}, not this bundle's file")
        if sha256(dest) not in known(ctx).get(key, []) and not same_clone(src, dest) and consent not in ctx.yes:
            consent_stop(consent,
                         f"{dest} differs from every version this bundle shipped: someone edited it. "
                         f"Compare it with {src} and carry the edit over if it is still wanted")
        ctx.save(dest)
    copy_over(src, dest)
    ctx.changed(f"installed {dest}")
    return True


def same_clone(src, dest):
    """A mod.json Herdr wrote when an earlier copy cloned a mod: the shipped one apart from the
    version it was cloned from and the formatting."""
    if Path(src).suffix != ".json":
        return False
    try:
        a, b = json.loads(Path(src).read_text()), json.loads(Path(dest).read_text())
    except json.JSONDecodeError:
        return False
    if not (isinstance(a, dict) and isinstance(b, dict)):
        return False
    drop = lambda d: {k: v for k, v in d.items() if k != "cloned_from"}
    return drop(a) == drop(b) and (a.get("cloned_from") or {}).get("name") == (b.get("cloned_from") or {}).get("name")


def append_block(ctx, path, marker, lines, before=None):
    """Adds lines to a text file once, identified by the marker comment. With before, a regex
    for a line that must stay last (a syntax highlighter), the block goes above the first match."""
    import re
    path = Path(path)
    text = path.read_text() if path.exists() else ""
    if marker in text:
        ctx.ok(f"{path} already has the {marker} lines")
        return False
    block = "\n".join([marker, *lines]) + "\n"
    ctx.save(path)
    rows = text.splitlines(keepends=True)
    at = len(rows)
    if before:
        for i, row in enumerate(rows):
            if re.search(before, row):
                at = i
                break
    if at == len(rows):
        sep = "" if not text or text.endswith("\n\n") else ("\n" if text.endswith("\n") else "\n\n")
        new = text + sep + block
    else:
        new = "".join(rows[:at]) + block + "\n" + "".join(rows[at:])
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(new)
    ctx.changed(f"added the {marker} lines to {path}")
    return True
