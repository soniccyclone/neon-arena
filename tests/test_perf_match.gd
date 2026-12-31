extends TestBase
## Measuring changes nothing, and the match of a performance run is the same one every time. Each run is a process of its own, as it would be started.


func _run(args: PackedStringArray) -> String:
	var output: Array = []
	var all: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://")]
	all.append_array(args)
	if OS.get_cmdline_user_args().has("--no-native"):
		all.append("--no-native")
	OS.execute(OS.get_executable_path(), all, output, true)
	return "".join(output)


func _find(text: String, pattern: String) -> String:
	var found: RegExMatch = RegEx.create_from_string(pattern).search(text)
	return found.get_string(1) if found != null else ""


## Every place, view, shot, step, sound and pose of 16 bots, tick for tick: with nothing measured, and with everything.
func test_all_levels_play_the_same_match() -> void:
	var play: PackedStringArray = ["--fixed-fps", "64", "-s", "tools/match_fingerprint.gd", "--", "--charted", "--map=arena", "--seeds=5", "--seconds=12"]
	const PRINT: String = "ticks: (play .*)"
	var bare: String = _find(_run(play), PRINT)
	play.append_array(["--measure", "--perf-levels=all"])
	var said: String = _run(play)
	var measured: String = _find(said, PRINT)
	check(not bare.is_empty() and bare == measured, "tick for tick the same: %s and %s" % [bare, measured])
	check(Perf.is_available() == (said.contains("measured 7") and said.contains("levels coarse, detail, queries")), "and it was measured: %s" % _find(said, "(measured .*)"))
	check(not said.contains("SCRIPT ERROR"), "without errors")


## In real time, at another frame rate, and with all levels on.
func test_a_performance_run_repeats() -> void:
	const PRINT: String = "fingerprint: (.*)"
	var plain: String = _find(_run(["--", "--perf-run=6", "--max-seconds=60"]), PRINT)
	var other: String = _find(_run(["--fixed-fps", "23", "--", "--perf-run=6", "--max-seconds=60", "--perf-levels=all"]), PRINT)
	check(plain.ends_with("after 384 ticks") and plain == other, "the same match: %s and %s" % [plain, other])
	var another: String = _find(_run(["--fixed-fps", "64", "--", "--perf-run=6", "--perf-seed=2", "--max-seconds=60"]), PRINT)
	check(another.ends_with("after 384 ticks") and another != plain, "another seed is another match: %s" % another)
	for file: String in PerfReport.list():
		PerfReport.remove(PerfReport.FOLDER.path_join(file))
