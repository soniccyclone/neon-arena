#!/usr/bin/env python3
"""A net match over a bad connection, in numbers: a headless host and headless friends on 127.0.0.1, with tools/bad_net.py between them.

    tools/heavy.sh python3 tools/net_link_test.py                 one connection, 100 ms and 2 % loss, about 40 s
    tools/heavy.sh python3 tools/net_link_test.py --all           40, 100 and 200 ms with 0, 2 and 5 % loss each, and three with uneven delay (+: jitter, ^: spikes), about 7 min
    tools/heavy.sh python3 tools/net_link_test.py --friends       how much a host with 1 and with 7 friends sends and receives
    tools/heavy.sh python3 tools/net_link_test.py --cut           the line goes dead in the middle of a match

    --ping N --loss N --jitter N --spike N     another connection than the usual one      --keep     keep logs and reports

Three matches run at once for each connection. In the first two friends and the bots play as usual, all over the map; it shows how well others are
seen. In the second they fight at close range, and all machines must tell the same story. In the third two of them reach for every weapon on
the map in the same moment.

    off     metres between where somebody was and where others saw them, after taking out the delay: mean and 99th percentile
    back    how long ago what is seen was, on average, the way through the network included
    rough   share of the ticks in which somebody who moves was drawn a step more than 6 cm too short or too long: freezing and jumping
"""
import bisect
import difflib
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
TICK = 1 / 64
out = Path(tempfile.mkdtemp(prefix="neon-link-"))
problems = []


def option(name, fallback):
    return type(fallback)(sys.argv[sys.argv.index(name) + 1]) if name in sys.argv else fallback


def check(ok, what):
    print(("ok    " if ok else "FAIL  ") + what, flush=True)
    if not ok:
        problems.append(what)


class Match:
    """A host, a proxy in front of it, and those who join through it."""

    def __init__(self, name, ping, loss, jitter, spike, *more):
        self.name = name
        self.dir = out / name
        self.dir.mkdir()
        self.running = {}
        self.port = random.randint(30000, 58000)
        self.proxy = subprocess.Popen([sys.executable, str(ROOT / "tools" / "bad_net.py"), f"--ping={ping}", f"--loss={loss}", f"--jitter={jitter}",
                                       "--double=0.5", "--swap=0.5", "--seed=9", f"--to=127.0.0.1:{self.port}", f"--listen={self.port + 1}",
                                       f"--spike={spike}", f"--report={self.dir / 'proxy.report'}", *more], stdout=subprocess.DEVNULL)

    def start(self, name, *args, player="--autotest"):
        log = open(self.dir / f"{name}.log", "w")
        self.running[name] = subprocess.Popen(
            ["godot", "--headless", "--path", str(ROOT), "res://tests/net/net_probe.tscn", "--", player, f"--name={name}", "--no-announce",
             "--probe-tracks", f"--probe-out={self.dir / name}.json", *args], stdout=log, stderr=subprocess.STDOUT)

    def host(self, *args, **more):
        self.start("Hal", "--host", f"--port={self.port}", "--team=cyan", *args, **more)
        end = time.time() + 25
        while time.time() < end and "Net: hosting" not in (self.dir / "Hal.log").read_text():
            time.sleep(0.05)

    def join(self, name, *args, **more):
        self.start(name, f"--join=127.0.0.1:{self.port + 1}", *args, **more)

    def finish(self, limit=70):
        end = time.time() + limit
        for name, process in self.running.items():
            try:
                process.wait(max(1, end - time.time()))
            except subprocess.TimeoutExpired:
                process.kill()
                problems.append(f"{self.name}: {name} was still running")
        self.proxy.terminate()
        self.proxy.wait()
        self.traffic = json.loads((self.dir / "proxy.report").read_text())
        self.reports = {}
        for name in self.running:
            log = (self.dir / f"{name}.log").read_text()
            errors = [line for line in log.splitlines() if "ERROR" in line and "still in use at exit" not in line]
            if errors:
                check(False, f"{self.name}, {name}: no errors in the log {errors[:3]}")
            path = self.dir / f"{name}.json"
            if path.exists():
                self.reports[name] = json.loads(path.read_text())
        return self.reports


def steady(track):
    """Rows of a track with the time of their tick: several ticks run at once between two pictures, and would all bear the time of that moment."""
    ahead = [row[1] - row[0] * TICK for row in track]
    total, sums = 0.0, [0.0]
    for a in ahead:
        total += a - ahead[0]
        sums.append(total)
    rows = []
    for i, row in enumerate(track):
        a, b = max(0, i - 32), min(len(track), i + 33)
        rows.append([row[0] * TICK + ahead[0] + (sums[b] - sums[a]) / (b - a)] + row[2:])
    return rows


def look(own, seen):
    """What one machine saw of somebody, against where they were: (delay, [errors], ticks compared, rough ticks), or None."""
    own, seen = steady(own), steady(seen)
    times = [r[0] for r in own]
    # Around a new life and a sudden change of place nothing can be compared.
    cuts = [own[0][0], seen[0][0]] + [b[0] for a, b in zip(own, own[1:]) if math.dist(a[1:4], b[1:4]) > 1 or a[5] != b[5] or a[4] != b[4]]
    cuts.sort()

    def usable(t):
        i = bisect.bisect_left(cuts, t - 1.2)
        return i == len(cuts) or cuts[i] > t + 0.8 # The host knows of a death or a new life, and shows it, before the one it happens to.

    def place(t):
        i = bisect.bisect_left(times, t)
        if i == 0 or i == len(own):
            return None
        a, b = own[i - 1], own[i]
        f = (t - a[0]) / max(1e-6, b[0] - a[0])
        return [a[k] + (b[k] - a[k]) * f for k in (1, 2, 3)]

    rows = [(i, r) for i, r in enumerate(seen) if i and r[4] and usable(r[0])]
    if len(rows) < 100:
        return None

    def errors(delay, some):
        return [math.dist(p, r[1:4]) for p, r in ((place(r[0] - delay), r) for _i, r in some) if p is not None]

    best = min((sum(e) / max(1, len(e)), d) for d, e in ((s * 0.005, errors(s * 0.005, rows[::5])) for s in range(4, 120)) if len(e) > 15)
    delay = best[1]
    off = errors(delay, rows)
    rough = moving = 0
    for i, r in rows:
        a, b = place(seen[i - 1][0] - delay), place(r[0] - delay)
        if a is None or b is None or r[0] - seen[i - 1][0] > 0.03:
            continue
        true, shown = math.dist(a, b), math.dist(seen[i - 1][1:4], r[1:4])
        if true > 0.05:
            moving += 1
            rough += abs(true - shown) > 0.06
    return delay, off, moving, rough


def sum_up(looks):
    looks = [x for x in looks if x is not None]
    off = sorted(e for x in looks for e in x[1])
    moving = sum(x[2] for x in looks)
    if not off or not moving:
        return None
    return {"back": 1000 * sum(x[0] for x in looks) / len(looks), "mean": 100 * sum(off) / len(off), "worst": 100 * off[int(len(off) * 0.99)],
            "rough": 100 * sum(x[3] for x in looks) / moving}


def is_end_of(part, whole):
    return part == whole[len(whole) - len(part):]


def count_missing(part, whole):
    """How many of the later entries of `whole` are not in `part`, which began later."""
    part, whole = [tuple(x) for x in part], [tuple(x) for x in whole]
    blocks = difflib.SequenceMatcher(None, part, whole, autojunk=False).get_matching_blocks()
    first = blocks[0].b - blocks[0].a
    return len(whole) - first - sum(b.size for b in blocks)


def try_connection(ping, loss, jitter, spike):
    name = f"{ping:g} ms, {loss:g} %" + (f", +{jitter:g} ms" if jitter != 10 else "") + (f", ^{spike:g} ms" if spike else "")
    roam, fight, grab = (Match(f"{what}-{ping:g}-{loss:g}-{jitter:g}-{spike:g}", ping, loss, jitter, spike) for what in ("roam", "fight", "grab"))
    roam.host("--difficulty=hard", "--probe-quit=20")
    fight.host("--difficulty=hard", "--probe-fight", "--probe-bots", "--time-limit=22", "--kill-limit=500", player="--scripted")
    grab.host("--no-bots", "--probe-fight", "--probe-grab", "--time-limit=24", "--kill-limit=100")
    fight.join("Ann", "--team=amber", "--probe-fight", "--probe-bots")
    fight.join("Ben", "--team=cyan", "--probe-fight", "--probe-bots")
    grab.join("Ann", "--team=amber", "--probe-fight", "--probe-grab")
    grab.join("Ben", "--team=cyan", "--probe-fight", "--probe-grab")
    roam.join("Ann", "--team=amber", "--probe-leave=18")
    roam.join("Ben", "--team=cyan", "--probe-leave=18")
    f, g, r = fight.finish(), grab.finish(), roam.finish()
    if len(f) < 3 or len(g) < 3 or not all("table" in r for r in list(f.values()) + list(g.values())):
        check(False, f"{name}: everybody came to the results: {[(n, r['ended'], [e[1] for e in r['events'] if 'closed' in e[1]]) for n, r in list(f.items()) + list(g.items())]}")
        return None
    hal, ann, ben = r["Hal"], r["Ann"], r["Ben"]
    truth = {**hal["tracks"], **ann["tracks"], **ben["tracks"]}

    def seen_by(who, whom):
        return sum_up([look(truth[n], who["views"][n]) for n in whom if n in who["views"] and n in truth])

    row = {"name": name, "bots": seen_by(ann, [n for n in hal["tracks"] if n != "Hal"]), "friend": sum_up([
        look(truth["Ben"], ann["views"]["Ben"]), look(truth["Ann"], ben["views"]["Ann"])]), "host": seen_by(hal, ["Ann", "Ben"])}
    row["shown"] = 1000 * sum(r[-1] for v in ann["views"].values() for r in v) / sum(len(v) for v in ann["views"].values())
    row["shown_host"] = 1000 * sum(r[-1] for v in hal["views"].values() for r in v) / sum(len(v) for v in hal["views"].values())
    hal, ann, ben = f["Hal"], f["Ann"], f["Ben"]
    sent = ann["claims_sent"] + ben["claims_sent"]
    got = sum(hal["claims_got"].values())
    row["claims"] = (sent, got, sum(1 for h in hal["hits"] if h[1] in ("Ann", "Ben")))
    waits = sorted(ann["confirmed_ms"] + ben["confirmed_ms"])
    row["marker"] = (waits[len(waits) // 2], waits[int(len(waits) * 0.95)]) if waits else (0, 0)
    row["missing"] = sum(count_missing(r["hits"], hal["hits"]) for r in (ann, ben))
    row["overtaken"] = ann["overtaken"] + ben["overtaken"]
    same = all(r["kills"] and is_end_of(r["kills"], hal["kills"]) and r["table"] == hal["table"] and r["items"] == hal["items"] for r in (ann, ben))
    same_grab = all(r["kills"] == g["Hal"]["kills"] and r["table"] == g["Hal"]["table"] and r["items"] == g["Hal"]["items"] for r in (g["Ann"], g["Ben"]))
    pairs = {x[0]: x for x in g["Ann"]["grabs"]}
    pairs = [(pairs[x[0]], x) for x in g["Ben"]["grabs"] if x[0] in pairs]
    answers = sorted(g["Ann"]["answer_ms"] + g["Ben"]["answer_ms"])
    row["grabs"] = (len(pairs), g["Ann"]["taken_back"] + g["Ben"]["taken_back"], answers[len(answers) // 2], answers[-1])
    row["up"] = sum(p["up"]["bytes_per_sec"] for p in fight.traffic) / len(fight.traffic) / 1000
    row["down"] = sum(p["down"]["bytes_per_sec"] for p in fight.traffic) / len(fight.traffic) / 1000
    check(same, f"{name}: the same deaths ({len(hal['kills'])}), table and weapons on all three machines")
    # On the worst lines the news of a hit may be sent three times and come after the death has been shown.
    check(row["missing"] <= max(4, 0.03 * (len(ann["hits"]) + len(ben["hits"]))), f"{name}: {row['missing']} of {len(ann['hits']) + len(ben['hits'])} hits not shown, {row['overtaken']} of {len(ann['kills']) + len(ben['kills'])} dead lay there before the news of it")
    check(same_grab, f"{name}: the same in the match for the weapons")
    open_still = sum(a[2] and b[2] for a, b in pairs)
    check(all(a[2] or b[2] for a, b in pairs), f"{name}: of {len(pairs)} weapons reached for at once none went to nobody, {row['grabs'][1]} were shown and taken back, "
          f"{open_still} of them later than 0.25 s")
    check(sent - 4 <= got <= sent, f"{name}: {sent} hits claimed, {got} arrived, each once; {row['claims'][2]} counted")
    return row


def show(rows):
    print("\n%-19s | %-29s | %-29s | %-29s | %-11s | %-15s | %s" % ("", "bots, seen by a friend", "a friend, seen by another", "friends, seen by the host", "buffer ms", "hit marker ms",
                                                         "weapon answer ms"))
    print("%-19s | %s | %-11s | %-15s | %s" % ("round trip, loss", " | ".join(["%5s %6s %6s %8s " % ("back", "off cm", "99 %", "rough %")] * 3), "friend host", "middle    95 %", "middle  worst"))
    for r in rows:
        cells = ["%5.0f %6.1f %6.1f %8.2f " % (c["back"], c["mean"], c["worst"], c["rough"]) if c else "%-29s" % "-" for c in (r["bots"], r["friend"], r["host"])]
        print("%-19s | %s | %5.0f %5.0f | %6.0f %8.0f | %6.0f %6.0f" % (r["name"], " | ".join(cells), r["shown"], r["shown_host"], *r["marker"], *r["grabs"][2:]))


def try_friends(count, *connection):
    match = Match(f"friends-{count}", *connection)
    match.host("--probe-quit=20", "--difficulty=hard")
    for i in range(count):
        match.join(f"Friend{i + 1}")
    match.finish()
    up, down = [[p[way]["bytes_per_sec"] / 1000 for p in match.traffic] for way in ("up", "down")]
    biggest = max(p["down"]["biggest"] for p in match.traffic)
    check(len(up) == count, f"{count + 1} people: each friend sends {sum(up) / len(up):.1f} kB/s and gets {sum(down) / len(down):.1f} kB/s; the host sends {sum(down):.0f} kB/s "
          f"= {sum(down) * 8 / 1000:.2f} Mbit/s and gets {sum(up):.0f} kB/s. Biggest packet {biggest} bytes")


def try_cut(*connection):
    match = Match("cut", *connection, "--cut=12")
    match.host("--probe-quit=30")
    match.join("Ann")
    reports = match.finish()
    for name in ("Ann", "Hal"):
        print("      %s: %s" % (name, [e[1] for e in reports.get(name, {"events": []})["events"]]))
    check("left Ann" in [e[1] for e in reports["Hal"]["events"]], "the host lets go of who is not heard any more")
    check(reports["Ann"]["ended"] in ("main", "disconnected") and any("closed" in e[1] for e in reports["Ann"]["events"]), "she is told")


began = time.time()
usual = (option("--ping", 100.0), option("--loss", 2.0), option("--jitter", 10.0), option("--spike", 0.0))
if "--friends" in sys.argv:
    try_friends(1, *usual)
    try_friends(7, *usual)
elif "--cut" in sys.argv:
    try_cut(*usual)
else:
    table = [(p, l, 10.0, 0.0) for p in (40.0, 100.0, 200.0) for l in (0.0, 2.0, 5.0)] + [(60.0, 1.0, 40.0, 0.0), (60.0, 1.0, 10.0, 100.0), (100.0, 2.0, 10.0, 200.0)] if "--all" in sys.argv else [usual]
    show([row for row in (try_connection(*c) for c in table) if row])
print("\n%s in %.0f s%s" % ("%d problems" % len(problems) if problems else "all good", time.time() - began, f", files in {out}" if problems or "--keep" in sys.argv else ""))
if not problems and "--keep" not in sys.argv:
    shutil.rmtree(out)
sys.exit(1 if problems else 0)
