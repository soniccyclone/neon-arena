#!/usr/bin/env python3
"""The LAN server browser, tried for real: two headless hosts on one computer, one of them of "another build", and three who look for
them: one picks the match on the JOIN screen, one starts with `--join` and no address, one watches the list until the match is gone.

    tools/heavy.sh python3 tools/lan_test.py            (about 15 s; --keep prints where the logs and reports are)

tools/net_test.py runs it at its end. Ports are random, so that tests of several worktrees do not see each other. It uses the machines of
tests/net/net_probe.gd.
"""
import json
import random
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIMIT_SEC = 40

out = Path(tempfile.mkdtemp(prefix="neon-lan-"))
discovery = random.randint(20000, 29000)
port = random.randint(30000, 45000)
running = {}
problems = []


def check(ok, what):
    print(("ok    " if ok else "FAIL  ") + what)
    if not ok:
        problems.append(what)


def start(name, *args):
    log = open(out / f"{name}.log", "w")
    running[name] = subprocess.Popen(
        ["godot", "--headless", "--path", str(ROOT), "res://tests/net/net_probe.tscn", "--", f"--name={name}",
         f"--discovery-port={discovery}", f"--probe-out={out / name}.json", *args], stdout=log, stderr=subprocess.STDOUT)


def wait_for_text(name, text, limit):
    end = time.time() + limit
    while time.time() < end:
        if text in (out / f"{name}.log").read_text():
            return True
        time.sleep(0.05)
    return False


def report(name):
    path = out / f"{name}.json"
    return json.loads(path.read_text()) if path.exists() else None


began = time.time()
try:
    start("Host", "--autotest", "--host", "--map=rooftops", f"--port={port}", "--probe-quit=2.5")
    check(wait_for_text("Host", "visible on the local network", 20), "the host announces")
    start("Old", "--autotest", "--host", f"--port={port + 1}", "--probe-protocol=999")
    check(wait_for_text("Old", "visible on the local network", 20), "a second host on this computer announces too")
    start("Watch", "--scripted", "--probe-watch")
    start("Pick", "--scripted", "--probe-browse")
    start("Auto", "--autotest", "--join")
    for name in ("Host", "Watch", "Pick", "Auto"):
        running[name].wait(max(1, LIMIT_SEC - (time.time() - began)))
except subprocess.TimeoutExpired:
    problems.append("still running after %d s" % LIMIT_SEC)
finally:
    for process in running.values():
        if process.poll() is None:
            process.kill()
            process.wait()

for name in running:
    log = (out / f"{name}.log").read_text()
    errors = [line for line in log.splitlines() if "ERROR" in line and "still in use at exit" not in line]
    check(not errors, f"{name}: no errors in the log {errors[:3] if errors else ''}")

host, watch, pick, auto = (report(n) for n in ("Host", "Watch", "Pick", "Auto"))
if None in (host, watch, pick, auto):
    check(False, "everybody wrote a report")
else:
    def first_with(who, name):
        return next(((shown, row) for shown in who.get("lists", []) for row in shown["rows"] if row["name"] == name), (None, None))

    for who, label in ((pick, "Pick"), (watch, "Watch")):
        shown, row = first_with(who, "Host")
        check(row is not None and shown["after_ms"] < 3000, f"{label} finds the match in {shown['after_ms'] if shown else '-'} ms")
        if row: # The host has 15 bots, who are not people.
            check(row["map"] == "rooftops" and row["seats"] == 16 and 1 <= row["humans"] <= 3 and row["joinable"], f"{label} reads: {row['line']}")
    rows = [row for shown in watch.get("lists", []) for row in shown["rows"] if row["name"] == "Old" or "different version" in row["line"]]
    check(rows and not rows[0]["joinable"] and "theirs 999" in rows[0]["line"], "the other build is listed as not joinable" + (f": {rows[0]['line']}" if rows else ""))
    events = lambda who: [e[1] for e in who["events"]]
    for who, label in ((pick, "Pick"), (auto, "Auto")):
        check("new match" in events(who) and "sees Host" in events(who), f"{label} got into the host's match")
    check("joined Pick" in events(host) and "joined Auto" in events(host), "the host saw both come")
    quit_at = next((e[0] for e in host["events"] if e[1] == "end quit"), None)
    gone = watch["lists"][-1]["at"] if watch["ended"] == "gone" else None
    check(quit_at is not None and gone is not None and gone - quit_at < 5.0,
          "the match leaves the list %s s after the host has quit" % (f"{gone - quit_at:.1f}" if quit_at and gone else "-"))

print("\n%s in %.0f s%s" % ("%d problems" % len(problems) if problems else "all good", time.time() - began,
                            f", files in {out}" if problems or "--keep" in sys.argv else ""))
if not problems and "--keep" not in sys.argv:
    shutil.rmtree(out)
sys.exit(1 if problems else 0)
