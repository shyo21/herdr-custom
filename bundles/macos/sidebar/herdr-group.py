#!/usr/bin/env python3
"""herdr-group: list and change the session groups in Herdr's sidebar.

  herdr-group list [--all]
  herdr-group new NAME [TERMINAL ...] [--color COLOR]
  herdr-group move GROUP TERMINAL [TERMINAL ...]
  herdr-group remove TERMINAL [TERMINAL ...]
  herdr-group rename NAME NEW_NAME
  herdr-group color NAME COLOR
  herdr-group ungroup NAME

A COLOR is ansi6, ansi3, ansi4, ansi5, ansi2 or ansi1 (the space colors) or a hex value.
--space takes a space's id or name; without it, the space of the terminals given, else of
this terminal ($HC_TERMINAL_ID). The sidebar (the sheet-side-custom mod) does the change
and answers with the space as it now is, printed as JSON; a refusal exits 1 with its reason.
"""
import argparse
import json
import os
import sys
import time
import uuid
from pathlib import Path


def main(argv):
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--space", help="a space's id or name")
    common.add_argument("--timeout", type=float, default=10, help="seconds to wait for the sidebar (default 10)")
    p = argparse.ArgumentParser(prog="herdr-group", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="op", required=True)
    cmd = lambda name: sub.add_parser(name, parents=[common])
    cmd("list").add_argument("--all", action="store_true", help="every space")
    s = cmd("new")
    s.add_argument("name")
    s.add_argument("terminals", nargs="*")
    s.add_argument("--color")
    s = cmd("move")
    s.add_argument("group")
    s.add_argument("terminals", nargs="+")
    cmd("remove").add_argument("terminals", nargs="+")
    s = cmd("rename")
    s.add_argument("name")
    s.add_argument("to")
    s = cmd("color")
    s.add_argument("name")
    s.add_argument("color")
    cmd("ungroup").add_argument("name")
    a = vars(p.parse_args(argv))
    timeout = a.pop("timeout")
    req = {k: v for k, v in a.items() if v is not None and v is not False}
    req["caller"] = os.environ.get("HC_TERMINAL_ID")
    req["id"] = f"{uuid.uuid4().hex}.json"

    home = Path(os.environ.get("HERDR_APP_HOME") or Path.home() / ".config" / "herdr-app")
    inbox, outbox = home / "groups" / "requests", home / "groups" / "results"
    inbox.mkdir(parents=True, exist_ok=True)
    outbox.mkdir(parents=True, exist_ok=True)
    request, answer = inbox / req["id"], outbox / req["id"]
    # Written whole, then renamed in, so the sidebar never reads half a request.
    tmp = inbox / f".{req['id']}.tmp"
    tmp.write_text(json.dumps(req, ensure_ascii=False))
    tmp.rename(request)
    deadline, unread = time.monotonic() + timeout, None
    while True:
        if answer.exists():
            try:
                result = json.loads(answer.read_text())
                break
            except json.JSONDecodeError as e:  # caught mid-write: read again
                unread = e
        if time.monotonic() >= deadline:
            request.unlink(missing_ok=True)
            answer.unlink(missing_ok=True)
            if unread:
                sys.exit(f"herdr-group: the sidebar's answer {answer} is not JSON: {unread}")
            sys.exit(f"herdr-group: no answer from Herdr's sidebar in {timeout:g} s. It answers while Herdr is open "
                     "with the Herdr-Custom layout and its sidebar shown (the sheet-side-custom mod).")
        time.sleep(0.05)
    answer.unlink(missing_ok=True)
    request.unlink(missing_ok=True)
    if not result.pop("ok"):
        sys.exit(f"herdr-group: {result['error']}")
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main(sys.argv[1:])
