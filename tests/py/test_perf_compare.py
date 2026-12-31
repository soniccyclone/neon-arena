"""tools/perf_compare.py on made-up reports. Run from the repository: python3 -m unittest discover tests/py"""
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import perf_compare  # noqa: E402


def report(move, sense, fingerprint="abcd after 64 ticks", power="mains"):
    main = {"fps": 60.0, "low_1": 50.0, "low_01": 40.0, "median": 16.0, "p95": 18.0, "p99": 20.0, "worst": 30.0}
    return {"main": main, "ticks": 640, "zones": [{"path": "frame/tick/world/character/move", "ms": move}, {"path": "frame/tick/bots/bot/sense", "ms": sense}],
            "counters": [{"name": "rays", "mean": 12.0}], "run": {"fingerprint": fingerprint, "seed": 1, "levels": "coarse", "label": "x"},
            "match": {"map": "arena", "bots": 15}, "hardware": {"power source": power}, "settings": {"vsync": "on"}}


def line_of(text, name):
    return next((line for line in text.splitlines() if name in line), "")


class PerfCompareTest(unittest.TestCase):
    def test_a_change_beyond_the_noise_is_flagged(self):
        before = [report(1.0, 0.50), report(1.02, 0.55), report(0.99, 0.45)]
        after = [report(0.5, 0.52), report(0.52, 0.47), report(0.51, 0.54)]
        text = perf_compare.make_text(before, after)
        self.assertIn("**", line_of(text, "character/move"))
        self.assertEqual("", line_of(text, "bot/sense"), "within the noise, so left out")
        self.assertIn("bot/sense", perf_compare.make_text(before, after, show_all=True))
        self.assertNotIn("WARNING", text)

    def test_one_run_a_side_proves_nothing(self):
        text = perf_compare.make_text([report(1.0, 0.5)], [report(0.5, 0.5)])
        self.assertIn("WARNING: fewer than 3 runs", text)
        self.assertIn("?", line_of(text, "character/move"))
        self.assertNotIn("**  ", text)

    def test_what_should_be_the_same_is_checked(self):
        text = perf_compare.make_text([report(1.0, 0.5)] * 3, [report(1.0, 0.5, "ffff after 64 ticks", "BATTERY")] * 3)
        self.assertIn("not the same fingerprint", text)
        self.assertIn("not the same power", text)

    def test_reads_folders_and_texts(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)
            for i in range(3):
                (path / f"perf_{i}.json").write_text(json.dumps(report(1.0, 0.5)))
            (path / "perf_0_slow.json").write_text("{}")
            (path / "perf_0_trace.json").write_text("{}")
            self.assertEqual(3, len(perf_compare.load([folder])))
            self.assertEqual(1, len(perf_compare.load([str(path / "perf_1.txt")])))


if __name__ == "__main__":
    unittest.main()
