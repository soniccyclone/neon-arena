#!/usr/bin/env python3
"""LAN multiplayer, tried for real: a headless host and headless clients on 127.0.0.1, each played by a bot.

    tools/heavy.sh python3 tools/net_test.py            (about 50 s; --keep prints where the logs and reports are)

First they run about. Every one of them writes down where it was itself and where it saw the others (tests/net/net_probe.gd). This script compares: did
everybody (the host drawing at 30 fps, one client as fast as it can without a window, one at 60) see everybody move, how far in the past, and how far off. On the way the host starts a second match, one client leaves, a
player with another build is refused, and in the end the host quits.

Then they fight until the clock runs out: Cid and the host shoot at Bea and she at them, Bob only sits there with his pause menu open, and Cid leaves in the middle of it. Every
machine must tell the same story: each hit with the health it left, each death, the score, the table and the winner. Not part of tests/run_tests.gd, because it needs real time.
"""
import bisect
import json
import math
import random
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIMIT_SEC = 60
# Metres between where a player was and where others saw them, after taking out the delay, and the delay itself in seconds.
MEAN_OFF, WORST_OFF = 0.15, 0.6
MOST_DELAY = {"host": 0.12, "client": 0.2}

out = Path(tempfile.mkdtemp(prefix="neon-net-"))
port = 0
running = {}
problems = []


def check(ok, what):
    print(("ok    " if ok else "FAIL  ") + what)
    if not ok:
        problems.append(what)


def start(name, *args, player="--autotest"):
    log = open(out / f"{name}.log", "w")
    running[name] = subprocess.Popen(
        ["godot", "--headless", "--path", str(ROOT), "res://tests/net/net_probe.tscn", "--", player, f"--name={name}",
         f"--port={port}", "--no-announce", f"--probe-out={out / name}.json", *args], stdout=log, stderr=subprocess.STDOUT)


def wait_for_text(name, text, limit):
    end = time.time() + limit
    while time.time() < end:
        if text in (out / f"{name}.log").read_text():
            return True
        time.sleep(0.05)
    return False


def interpolate(track, times, at):
    i = bisect.bisect_left(times, at)
    if i == 0 or i == len(track):
        return None
    a, b = track[i - 1], track[i]
    if b[0] - a[0] > 0.1:
        return None  # Between two matches.
    f = (at - a[0]) / (b[0] - a[0])
    return [a[k] + (b[k] - a[k]) * f for k in (1, 2, 3)]


def compare(own, seen):
    """The delay with the smallest mean error: (delay, mean, 99th percentile). The first moments of a life are left out."""
    times = [row[0] for row in own]
    starts = [own[0][0]] + [b[0] for a, b in zip(own, own[1:]) if b[0] - a[0] > 0.1 or math.dist(a[1:4], b[1:4]) > 2]
    rows = [r for r in seen if not any(-0.1 < r[0] - s < 0.6 for s in starts)][::2]
    best = None
    for step in range(0, 80):
        delay = step * 0.005
        off = []
        for row in rows:
            at = interpolate(own, times, row[0] - delay)
            if at is not None:
                off.append(math.dist(at, row[1:4]))
        if len(off) < 60:
            continue
        off.sort()
        result = (delay, sum(off) / len(off), off[int(len(off) * 0.99)])
        if best is None or result[1] < best[1]:
            best = result
    return best


def path_length(track):
    return sum(d for d in (math.dist(a[1:4], b[1:4]) for a, b in zip(track, track[1:])) if d < 2)


def run(launch, limit):
    """Starts the machines of one match, waits for all of them to end and returns their reports by name."""
    global port
    began = time.time()
    port = random.randint(30000, 60000)
    running.clear()
    try:
        launch()
        for process in running.values():
            process.wait(max(1, limit - (time.time() - began)))
    except subprocess.TimeoutExpired:
        problems.append("still running after %d s" % limit)
    finally:
        for process in running.values():
            if process.poll() is None:
                process.kill()
    found = {}
    for name in running:
        log = (out / f"{name}.log").read_text()
        errors = [line for line in log.splitlines() if "ERROR" in line and "still in use at exit" not in line]
        check(not errors, f"{name}: no errors in the log {errors[:3] if errors else ''}")
        path = out / f"{name}.json"
        if path.exists():
            found[name] = json.loads(path.read_text())
        else:
            check(False, f"{name}: wrote a report")
    return found


def run_about():
    start("Host", "--host", "--team=cyan", "--probe-restart=4", "--probe-fps=30", "--probe-quit=9")
    check(wait_for_text("Host", "Net: hosting", 20), f"the host opens port {port}")
    start("Ann", "--join=127.0.0.1", "--team=amber", "--probe-leave=7", "--probe-fps=300")
    start("Bob", f"--join=127.0.0.1:{port}")
    start("Old", "--join=127.0.0.1", "--probe-protocol=999")


def fight():
    start("Hal", "--host", "--team=cyan", "--probe-fight", "--probe-fps=30", "--time-limit=17", "--kill-limit=100")
    check(wait_for_text("Hal", "Net: hosting", 20), f"the host of the fight opens port {port}")
    start("Bea", "--join=127.0.0.1", "--team=amber", "--probe-fight", "--probe-fps=300")
    start("Bob", "--join=127.0.0.1", "--team=amber", "--probe-fight", "--probe-menu", player="--scripted")
    start("Cid", "--join=127.0.0.1", "--team=cyan", "--probe-fight", "--probe-leave=6")


def is_end_of(part, whole):
    """A client has seen everything from some moment on."""
    return part == whole[len(whole) - len(part):]


began = time.time()
reports = run(run_about, LIMIT_SEC)


def events(name):
    return [e[1] for e in reports[name]["events"]]


if len(reports) == 4:
    players = ["Host", "Ann", "Bob"]
    for seer in players:
        for other in players:
            if seer == other:
                continue
            seen = reports[seer]["seen"].get(other, [])
            if not seen:
                check(False, f"{seer} sees {other}")
                continue
            moved = path_length(seen)
            found = compare(reports[other]["own"], seen)
            text = f"{seer} sees {other} run {moved:.0f} m"
            if found is None:
                check(False, text + ": too little to compare")
                continue
            most = MOST_DELAY["host" if seer == "Host" else "client"]
            check(moved > 5 and found[1] < MEAN_OFF and found[2] < WORST_OFF and found[0] < most,
                  f"{text}, {found[0] * 1000:.0f} ms late, off by {found[1] * 100:.1f} cm (99 %: {found[2] * 100:.1f} cm)")
    for name in players:
        print("      %s: %s" % (name, reports[name]["stats"].replace("\n", "\n      " + " " * (len(name) + 2))))
    check(reports["Host"]["team"] == 0 and reports["Ann"]["team"] == 1, "teams as wished")
    for name, fps in (("Host", (25, 35)), ("Ann", (100, 310)), ("Bob", (50, 63))):
        # Without the gap between two matches. The ticks must not follow the pictures.
        times = [row[0] for row in reports[name]["own"]]
        steps = [b - a for a, b in zip(times, times[1:]) if b - a < 0.1]
        ticks = len(steps) / sum(steps)
        check(abs(ticks - 64) < 3 and fps[0] <= reports[name]["fps"] <= fps[1],
              f"{name} draws {reports[name]['fps']:.0f} fps and runs {ticks:.1f} ticks a second")
    check(not any(reports[n]["paused"] for n in players), "nobody ever froze")
    for name in ("Ann", "Bob"):
        check(events(name).count("new match") == 2, f"{name} was taken along into the second match")
    check(reports["Ann"]["ended"] == "main", "Ann is back in the main menu")
    check("left Ann" in events("Host") and "left Ann" in events("Bob"), "the host and Bob saw Ann leave")
    check("closed Host left" in events("Bob") and reports["Bob"]["ended"] == "main", "the host quit: Bob is told and back in the main menu")
    check(any(e.startswith("closed Different game versions") for e in events("Old")), "another build is refused, with the reason")

print("\nThe fight")
reports = run(fight, LIMIT_SEC)
if len(reports) == 4 and all("table" in reports[n] for n in ("Hal", "Bea", "Bob")):
    host = reports["Hal"]
    print("      table: %s" % host["table"])
    check(len(host["hits"]) >= 10 and len(host["kills"]) >= 3, f"{len(host['hits'])} hits and {len(host['kills'])} deaths on the host")
    check(any(h[0] == "Hal" for h in host["hits"]) and any(h[1] == "Hal" for h in host["hits"]), "clients hurt the host and the host hurts clients")
    for name in ("Bea", "Bob"):
        mine = reports[name]
        check(len(mine["hits"]) >= 5 and is_end_of(mine["hits"], host["hits"]), f"{name} saw the same hits, with the same health after each ({len(mine['hits'])})")
        check(mine["kills"] and is_end_of(mine["kills"], host["kills"]), f"{name} saw the same deaths ({len(mine['kills'])})")
        check(mine["table"] == host["table"], f"{name} has the same score, table and winner {mine['table'] if mine['table'] != host['table'] else ''}")
        check(mine["ended"] == "results", f"{name} came to the results")
    for name in ("Hal", "Bea", "Bob"):
        deaths = reports[name]["own_deaths"]
        rows = [row for row in host["table"][2:] if row[0] == name]
        lives = [d[0] for d in deaths]
        check(len(rows) == 1 and rows[0][2] == len(deaths) and len(set(lives)) == len(lives), f"{name} died {len(deaths)} times, each life once")
    bob = reports["Bob"]["own_deaths"]
    check(bob and all(d[1] == "pause" for d in bob), "Bob was killed with his pause menu open")
    check(not any(reports[n]["paused"] for n in reports), "and nothing stopped for it")
    for seer, shooter in (("Bea", "Hal"), ("Bob", "Hal"), ("Hal", "Bea"), ("Bob", "Bea")):
        fired, seen = reports[shooter]["shots"].get(shooter, 0), reports[seer]["shots"].get(shooter, 0)
        check(fired > 10 and 0.8 * fired <= seen <= fired, f"{seer} saw {seen} of the {fired} shots of {shooter}")
    waits = sorted(reports["Bea"]["confirmed_ms"])
    if waits:
        middle = waits[len(waits) // 2]
        check(middle < 80, f"Bea's hit marker comes {middle:.0f} ms after the shot (worst {waits[-1]:.0f} ms), with a host that draws 30 fps")
    check(reports["Cid"]["ended"] == "main" and all("left Cid" in events(n) for n in ("Hal", "Bea", "Bob")), "Cid left in the middle of it, and all saw it")
    check(not any(row[0] == "Cid" for row in host["table"][2:]) and len(host["seats"]) == 3, "his seat is free")
elif not problems:
    check(False, "everybody but Cid came to the results: %s" % {n: r["ended"] for n, r in reports.items()})

print("\nThe list of matches")
check(subprocess.call([sys.executable, str(ROOT / "tools" / "lan_test.py")]) == 0, "tools/lan_test.py")

print("\n%s in %.0f s%s" % ("%d problems" % len(problems) if problems else "all good", time.time() - began,
                            f", files in {out}" if problems or "--keep" in sys.argv else ""))
if not problems and "--keep" not in sys.argv:
    shutil.rmtree(out)
sys.exit(1 if problems else 0)
