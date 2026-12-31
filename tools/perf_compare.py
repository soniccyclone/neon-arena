#!/usr/bin/env python3
"""Two sets of performance reports side by side: what got dearer, what got cheaper, and what is only noise.

  tools/perf_compare.py --before a1.json a2.json a3.json --after b1.json b2.json b3.json
  tools/perf_compare.py --before folder_a --after folder_b      all perf_*.json in them (never slow frames, traces or tours)
       [--all]        also what does not differ
       [--least=0.01] leaves out zones below this many ms on both sides

The files are the .json beside the reports in user://perf (a .txt is taken for its .json). Three runs a side make a comparison: without the spread between runs
of the same side nobody can tell a change from noise. A line counts as changed only if no run of one side reaches into the runs of the other and the means are
farther apart than either side is wide. By chance alone that still happens to about one line in thirty, so look for changes that make sense together.
"""
import argparse
import json
import statistics
import sys
from pathlib import Path

# What has to be the same on both sides for the times to be comparable: [label, path into the report].
SAME = [
    ("fingerprint of the match", ("run", "fingerprint")), ("map", ("match", "map")), ("seed", ("run", "seed")), ("bots", ("match", "bots")),
    ("build", ("hardware", "build")), ("flavour", ("hardware", "flavour")), ("power", ("hardware", "power source")), ("governor and profile", ("hardware", "processor speed")),
    ("renderer", ("hardware", "renderer")), ("window", ("settings", "window")), ("3D view", ("settings", "3D view drawn at")), ("vsync", ("settings", "vsync")),
    ("frame limit", ("settings", "frame limit")), ("observability levels", ("run", "levels")), ("label", ("run", "label")),
]
EXPECTED_TO_DIFFER = [("speed switches", ("settings", "speed switches")), ("game", ("hardware", "game"))]
RUNS_WANTED = 3


def look_up(data, path):
    for key in path:
        if not isinstance(data, dict) or key not in data:
            return None
        data = data[key]
    return data


def load(names):
    files = []
    for name in names:
        path = Path(name)
        if path.is_dir():
            files += sorted(f for f in path.glob("perf_*.json") if not f.stem.endswith(("_slow", "_trace")))
        else:
            files.append(path.with_suffix(".json") if path.suffix == ".txt" else path)
    reports = []
    for path in files:
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as error:
            sys.exit(f"{path.name}: {error.__class__.__name__}, not a report")
        if "main" not in data or "zones" not in data:
            sys.exit(f"{path.name}: not a performance report, or one from before the zones")
        reports.append(data)
    return reports


def numbers(report):
    """{section: {line: value}} of one report."""
    main = report["main"]
    ticks = max(1, report.get("ticks", 0))
    frame = {"fps": main["fps"], "1 % low, fps": main["low_1"], "0.1 % low, fps": main["low_01"], "median, ms": main["median"], "95 %, ms": main["p95"],
             "99 %, ms": main["p99"], "worst, ms": main["worst"]}
    if report.get("channels", {}).get("gpu", {}).get("worst", 0) > 0:
        frame["graphics card, ms"] = report["channels"]["gpu"]["mean"]
    clock = report.get("clock", {})
    if clock.get("samples"):
        frame["processor clock, GHz"] = clock["mean"]
    zones = {row["path"]: row["ms"] for row in report["zones"]}
    counters = {row["name"]: row["mean"] for row in report.get("counters", [])}
    counters["ticks"] = ticks
    return {"FRAMES": frame, "ZONES, ms per tick inside frame/tick, else per frame": zones, "COUNTERS, per tick or frame": counters}


def compare(before, after):
    """(mean, mean, noise, verdict) of two lists of numbers. The verdict is None with a single run on a side, for want of a spread."""
    a, b = statistics.fmean(before), statistics.fmean(after)
    noise = max(max(before) - min(before), max(after) - min(after))
    if min(len(before), len(after)) < 2:
        return a, b, noise, None
    apart = min(after) > max(before) or max(after) < min(before)
    return a, b, noise, bool(apart and abs(b - a) > noise)


def make_text(before, after, show_all=False, least=0.01):
    lines = [f"before: {len(before)} runs   after: {len(after)} runs"]
    if min(len(before), len(after)) < RUNS_WANTED:
        lines.append(f"WARNING: fewer than {RUNS_WANTED} runs on a side" + ("; with one there is no telling noise from change" if min(len(before), len(after)) < 2 else ""))
    for label, path in SAME:
        values = [{json.dumps(look_up(r, path)) for r in side} for side in (before, after)]
        if len(values[0] | values[1]) > 1:
            lines.append(f"WARNING: not the same {label}: {', '.join(sorted(values[0]))} / {', '.join(sorted(values[1]))}")
    for label, path in EXPECTED_TO_DIFFER:
        values = [sorted({str(look_up(r, path)) for r in side}) for side in (before, after)]
        if values[0] != values[1]:
            lines.append(f"{label}: {', '.join(values[0])} -> {', '.join(values[1])}")
    sides = [[numbers(r) for r in side] for side in (before, after)]
    changed = seen = 0
    for section in sides[0][0]:
        names = list(dict.fromkeys(name for side in sides for run in side for name in run[section]))
        rows = []
        for name in names:
            values = [[run[section].get(name, 0.0) for run in side] for side in sides]
            if section.startswith("ZONES") and max(map(max, values)) < least:
                continue
            a, b, noise, verdict = compare(*values)
            seen += 1
            changed += bool(verdict)
            mark = "?" if verdict is None else "**" if verdict else ""
            if show_all or verdict is not False:
                share = f"{100.0 * (b - a) / a:+.1f}%" if a else "new"
                rows.append((-abs(b - a), f"  {name:<58} {a:>11.4f} {b:>11.4f} {b - a:>+11.4f} {share:>8} {noise:>10.4f}  {mark}"))
        if section.startswith("ZONES"):
            rows.sort()
        lines += ["", section, f"  {'':<58} {'before':>11} {'after':>11} {'change':>11} {'':>8} {'noise':>10}"]
        lines += [row for _, row in rows] or ["  nothing beyond the noise"]
    lines += ["", f"{changed} of {seen} lines changed by more than the noise (**). Noise: the widest spread between runs of the same side."]
    if not show_all:
        lines.append("Lines within the noise are left out; --all shows them.")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--before", nargs="+", required=True)
    parser.add_argument("--after", nargs="+", required=True)
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--least", type=float, default=0.01)
    args = parser.parse_args()
    before, after = load(args.before), load(args.after)
    if not before or not after:
        sys.exit("no reports found")
    print(make_text(before, after, args.all, args.least))


if __name__ == "__main__":
    main()
