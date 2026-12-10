#!/usr/bin/env python3
"""Tests for herdr-group.py against a stand-in for the sidebar: python3 herdr-group.test.py"""
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path

CLIENT = Path(__file__).resolve().parent / "herdr-group.py"


class Sidebar(threading.Thread):
    """Answers each request file with reply(request), as the sidebar mod does."""

    def __init__(self, home, reply):
        super().__init__(daemon=True)
        self.inbox, self.outbox, self.reply, self.seen = home / "groups/requests", home / "groups/results", reply, []
        self.stop = threading.Event()

    def run(self):
        while not self.stop.is_set():
            for p in sorted(self.inbox.glob("*.json")) if self.inbox.exists() else []:
                if p.name in [s[0] for s in self.seen]:
                    continue
                req = json.loads(p.read_text())
                self.seen.append((p.name, req))
                (self.outbox / p.name).write_text(json.dumps(self.reply(req)))
            time.sleep(0.02)


class HerdrGroup(unittest.TestCase):
    def setUp(self):
        self.home = Path(tempfile.mkdtemp())
        self.env = {**os.environ, "HERDR_APP_HOME": str(self.home), "HC_TERMINAL_ID": "t7"}

    def run_client(self, *args, timeout="5"):
        return subprocess.run([sys.executable, str(CLIENT), *args, "--timeout", timeout],
                              env=self.env, capture_output=True, text=True, timeout=30)

    def serve(self, reply):
        s = Sidebar(self.home, reply)
        s.start()
        self.addCleanup(s.stop.set)
        return s

    def test_sends_the_request_and_prints_the_answer(self):
        s = self.serve(lambda req: {"ok": True, "spaces": [{"id": "S", "groups": []}]})
        r = self.run_client("move", "의존성 크기", "t13h", "t12x", "--space", "erp")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(json.loads(r.stdout), {"spaces": [{"id": "S", "groups": []}]})
        req = s.seen[0][1]
        self.assertEqual({k: req[k] for k in ("op", "group", "terminals", "space", "caller")},
                         {"op": "move", "group": "의존성 크기", "terminals": ["t13h", "t12x"], "space": "erp", "caller": "t7"})

    def test_each_command_sends_its_fields(self):
        s = self.serve(lambda req: {"ok": True})
        cases = [
            (["list", "--all"], {"op": "list", "all": True}),
            (["new", "A", "t1", "--color", "#abc"], {"op": "new", "name": "A", "terminals": ["t1"], "color": "#abc"}),
            (["remove", "t1"], {"op": "remove", "terminals": ["t1"]}),
            (["rename", "A", "B"], {"op": "rename", "name": "A", "to": "B"}),
            (["color", "A", "ansi3"], {"op": "color", "name": "A", "color": "ansi3"}),
            (["ungroup", "A"], {"op": "ungroup", "name": "A"}),
        ]
        for args, want in cases:
            r = self.run_client(*args)
            self.assertEqual(r.returncode, 0, r.stderr)
            req = s.seen[-1][1]
            self.assertEqual({k: req.get(k) for k in want}, want, args)
        self.run_client("new", "B")
        self.assertNotIn("color", s.seen[-1][1], "without --color the sidebar picks one")

    def test_a_refused_request_fails_with_the_sidebars_reason(self):
        self.serve(lambda req: {"ok": False, "error": 'this space already has a group "A"'})
        r = self.run_client("new", "A")
        self.assertEqual(r.returncode, 1)
        self.assertIn('this space already has a group "A"', r.stderr)
        self.assertEqual(r.stdout, "")

    def test_no_answer_fails_and_says_why(self):
        r = self.run_client("list", timeout="0.5")
        self.assertEqual(r.returncode, 1)
        self.assertIn("no answer from Herdr's sidebar", r.stderr)

    def test_it_leaves_no_files_behind(self):
        self.serve(lambda req: {"ok": True})
        self.assertEqual(self.run_client("list").returncode, 0)
        self.assertEqual(list((self.home / "groups/requests").glob("*")), [])
        self.assertEqual(list((self.home / "groups/results").glob("*")), [])

    def test_a_timed_out_request_is_taken_back(self):
        r = self.run_client("list", timeout="0.3")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(list((self.home / "groups/requests").glob("*")), [])


if __name__ == "__main__":
    unittest.main()
