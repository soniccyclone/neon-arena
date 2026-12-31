extends TestBase
## Keeps a tick cheap: how often sixteen fighting bots ask the engine for the dear things, per tick on average. Numbers of calls and not
## times, so that it says the same on a slow or a busy machine; the match has a fixed seed. If this fails, something new asks in every
## tick what it could ask now and then: `--perf-run --perf-levels=queries` tells what (see "Where the time goes" in docs/ARCHITECTURE.md).

## About half as many again as in ticket #64.
const LIMITS: Dictionary[String, float] = {
	"body moves (move_and_slide)": 16.5,
	"shape tests": 22.5,
	"rays": 50.0,
	"bots that decided": 2.0,
}
## What asks the engine, wherever it stands in the game: right before it `Perf` has to be told, or it is counted nowhere.
const QUESTIONS: String = "\\b(intersect_ray|intersect_shape|cast_motion|collide_shape|get_rest_info|intersect_point|test_move|move_and_slide|move_and_collide"\
		+ "|map_get_closest_point|get_next_path_position)\\("
## Not part of a match, or asked once, inside a question that is counted as a whole (`BotWorld.prepare`).
const EXCEPT: Array[String] = ["/debug/", "/sandbox/", "/perf/", "bot_world.gd", "viewer.gd"]


func test_a_tick_asks_the_engine_little() -> void:
	if not ClassDB.class_exists(&"NeonPerf"):
		check(not Perf.is_available(), "only the dev build counts")
		return
	# In the scripts, which ask for everything one by one; C++ goes the same way with less.
	var output: Array = []
	check(OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "64", "--path", ProjectSettings.globalize_path("res://"), "--", "--perf-run=15",
			"--perf-off=native_motor,native_bots", "--max-seconds=120"], output, true) == 0, "the match runs")
	var said: String = "".join(output)
	check(not said.contains("SCRIPT ERROR"), "without errors")
	var files: PackedStringArray = PerfReport.list()
	check(files.size() > 0, "to its end")
	if files.is_empty():
		return
	var path: String = PerfReport.FOLDER.path_join(files[-1])
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.trim_suffix(".txt") + ".json"))
	PerfReport.remove(path)
	var counts: Dictionary[String, float] = {}
	for row: Dictionary in data.counters:
		counts[row.name] = row.mean
	for what: String in LIMITS:
		check(counts.has(what) and counts[what] > 0.1, "%s are counted" % what)
		check(counts.get(what, 0.0) <= LIMITS[what], "%s: %.2f a tick, no more than %.2f" % [what, counts.get(what, 0.0), LIMITS[what]])


func test_every_question_to_the_engine_is_counted() -> void:
	var asks: RegEx = RegEx.create_from_string(QUESTIONS)
	var seen: int = 0
	for path: String in _find_scripts("res://game"):
		if EXCEPT.any(func(part: String) -> bool: return path.contains(part)):
			continue
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for i: int in lines.size():
			if lines[i].strip_edges().begins_with("#") or asks.search(lines[i]) == null:
				continue
			seen += 1
			if _is_wrapped(lines, i):
				continue
			check(i > 0 and lines[i - 1].contains("if perf_counting: perf_core.ask("), "%s:%d asks without telling `Perf`" % [path, i + 1])
			check(i + 1 < lines.size() and lines[i + 1].contains("if perf_asks: perf_core.leave()"), "%s:%d does not end its question" % [path, i + 1])
	check(seen > 12, "and they are found: %d" % seen)


## The question is the last line of a function that, when it is counted, first calls itself between `ask` and `leave`, so that nobody pays for a variable otherwise.
func _is_wrapped(lines: PackedStringArray, at: int) -> bool:
	var first: int = at
	while first > 0 and not lines[first].begins_with("func "):
		first -= 1
	var body: String = "\n".join(lines.slice(first, at))
	var own_name: String = lines[first].get_slice("(", 0).trim_prefix("func ")
	return lines[at].begins_with("\treturn ") and body.contains("\tif perf_counting:") and body.contains("\t\tperf_core.ask(") and body.contains(" = %s(" % own_name)\
			and body.contains("if perf_asks: perf_core.leave()")


func _find_scripts(folder: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			found.append(folder.path_join(file))
	for inner: String in DirAccess.get_directories_at(folder):
		found.append_array(_find_scripts(folder.path_join(inner)))
	return found
