class_name PerfTour
extends Node
## Switch off and look: plays the same seeded stretch of a match over and over, with one thing taken out at a time (`PerfTourItems`), and tells what each of
## them costs in a frame and in a tick. `--perf-tour[=long][,6s][,ITEM,...]`, `perf_tour` in the console. In the idea of the budget tools of the Source engine.
##
## The stretch with everything comes before and after every few others. How far those lie apart is the noise: a machine that warms up shows there too.
## The way to the stretch is played at four times the speed. While the tour lasts there is no vsync and no frame limit, so it is not for net matches.

signal ended()

const SPEED: int = 4
## Ticks of the match before the stretch: at SPEED, then in real time so that things settle.
const RUSH_TICKS: int = 512
const SETTLE_TICKS: int = 32
const STRETCH_SEC: float = 4.0
const LONG_STRETCH_SEC: float = 10.0
const ROUNDS: int = 2
const LONG_ROUNDS: int = 4
## So many things between two stretches with everything.
const BETWEEN: int = 3
## Loading, warm-up and the way to the stretch, for the forecast.
const APPROACH_SEC: float = 4.5
const KEEP: int = 10
const MEASURES: Array[String] = ["frame", "processor", "tick", "gpu", "draw_calls"]
const FOLDER: String = "user://perf"
const EVERYTHING: String = "everything"

var items: PackedStringArray = []
var rounds: int = ROUNDS
var stretch_sec: float = STRETCH_SEC
var text: String = ""
## What was found, and the same as saved: {items: [{name, frame, ..., noise...}], ...}.
var data: Dictionary = {}
var file_path: String = ""
var cancelled: bool = false

var _app: App
var _parts: PerfTourItems
var _session: MatchSession
var _out: String = ""
var _recorded: int = 0
var _sums: PackedFloat64Array = []
var _frames: int = 0
var _first_tick: int = 0
var _phase: int = 0
var _done_at: int = 0
## [round, name, values by MEASURES, fingerprint]
var _stretches: Array[Array] = []
var _pacing: Array[int] = [0, 0]


## `spec`: "" or "long", a length like "6s", item names, with commas. Read `get_error(spec)` first.
func _init(app: App, spec: String = "") -> void:
	name = "PerfTour"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_app = app
	_parts = PerfTourItems.new(app)
	for word: String in spec.split(",", false):
		if word == "long":
			rounds = LONG_ROUNDS
			stretch_sec = LONG_STRETCH_SEC
		elif word.trim_suffix("s").is_valid_int():
			stretch_sec = clampf(word.to_float(), 1.0, 60.0)
		elif word != "short":
			items.append(word)
	if items.is_empty():
		for item: String in PerfTourItems.LIST:
			if PerfTourItems.LIST[item][1] or DisplayServer.get_name() != "headless":
				items.append(item)


## Why there can be no such tour now, or "".
static func get_error(spec: String) -> String:
	if Net.is_active():
		return "not in a net match: the tour changes the match and lifts vsync"
	for word: String in spec.split(",", false):
		if not word in ["long", "short"] and not word.trim_suffix("s").is_valid_int() and not PerfTourItems.has(word):
			return "the tour knows no %s, only long, a stretch like 6s, %s and the names of perf_switch" % [word, ", ".join(PerfTourItems.LIST.keys())]
	return ""


## The names in the order they are played, one round.
func get_plan() -> PackedStringArray:
	var plan: PackedStringArray = [EVERYTHING]
	for i: int in items.size():
		plan.append(items[i])
		if i % BETWEEN == BETWEEN - 1 or i == items.size() - 1:
			plan.append(EVERYTHING)
	return plan


func get_forecast_sec() -> float:
	return get_plan().size() * rounds * (APPROACH_SEC + stretch_sec)


func get_announcement() -> String:
	var sec: float = get_forecast_sec()
	return "tour: %d stretches of %.0f s (%d things to take out, %d rounds), about %s, longer on a machine that struggles. Esc ends it." % [get_plan().size() * rounds, stretch_sec, items.size(), rounds,
			"%.0f minutes" % (sec / 60.0) if sec >= 100.0 else "%.0f s" % sec]


## Plays it all. The caller adds it to the tree first and awaits this.
func run() -> void:
	var headless: bool = DisplayServer.get_name() == "headless"
	var autotest: bool = CmdArgs.autotest
	CmdArgs.autotest = true
	if not headless:
		_pacing = [DisplayServer.window_get_vsync_mode(), Engine.max_fps]
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	for number: int in rounds:
		for item: String in get_plan():
			if not cancelled:
				await _play(number, item)
	_set_speed(1)
	CmdArgs.autotest = autotest
	if not headless:
		DisplayServer.window_set_vsync_mode(_pacing[0] as DisplayServer.VSyncMode)
		Engine.max_fps = _pacing[1]
	if not cancelled:
		_sum_up()
		_write()
		_save()
	ended.emit()


func _play(number: int, item: String) -> void:
	_app.start_match()
	_session = _app.session
	_out = item
	_phase = 0
	_recorded = 0
	_frames = 0
	_sums.resize(0)
	_sums.resize(MEASURES.size())
	_set_speed(SPEED)
	while _phase < 3 and not cancelled:
		await get_tree().process_frame
		if not cancelled:
			_step()
	_set_speed(1)
	_parts.put_back()
	if cancelled:
		return
	var values: Array[float] = []
	for i: int in MEASURES.size():
		values.append(_sums[i] / maxf(1.0, _done_at - _first_tick if MEASURES[i] == "tick" else _frames))
	_stretches.append([number, item, values, _app.perf.fingerprint.steps.slice(0, floori(get_end_tick() / float(MatchPrint.EVERY)))])
	print("  %2d of %d  %-12s %6.2f ms a frame, %.2f ms a tick" % [_stretches.size(), get_plan().size() * rounds, item, values[0], values[2]])


## Ticks of the match when a stretch is over.
func get_end_tick() -> int:
	return RUSH_TICKS + SETTLE_TICKS + int(stretch_sec * 64.0)


## After each frame.
func _step() -> void:
	if _app.session != _session or get_tree().paused or Net.is_active():
		cancelled = true
		return
	var perf: PerfRecorder = _app.perf
	var ticks: int = perf.fingerprint.ticks
	if ticks == 0:
		return
	if _phase == 0:
		_phase = 1
		if _out != EVERYTHING:
			_parts.take_out(_out)
	_parts.keep_out()
	if ticks >= RUSH_TICKS and Engine.physics_ticks_per_second != 64:
		_set_speed(1)
	var recorded: int = perf.recorded_frames
	if _phase == 1 and ticks >= RUSH_TICKS + SETTLE_TICKS:
		_phase = 2
		_first_tick = ticks
	elif _phase == 2 and recorded != _recorded:
		_add(perf.values, perf)
		if ticks >= get_end_tick():
			_done_at = ticks
			_phase = 3
	_recorded = recorded


func _add(values: PackedFloat64Array, perf: PerfRecorder) -> void:
	var waiting: float = values[PerfRecorder.Channel.OUTSIDE] + maxf(0.0, values[PerfRecorder.Channel.DRAW] - values[PerfRecorder.Channel.DRAW_SETUP] - values[PerfRecorder.Channel.DRAW_CPU])
	_sums[0] += values[PerfRecorder.Channel.FRAME]
	_sums[1] += values[PerfRecorder.Channel.FRAME] - waiting
	_sums[2] += values[PerfRecorder.Channel.PHYSICS]
	_sums[3] += values[PerfRecorder.Channel.GPU]
	_sums[4] += perf.get_draw_calls()
	_frames += 1


## Ticks as long as ever, only more of them in a second: the match stays the same.
static func _set_speed(times: int) -> void:
	Engine.physics_ticks_per_second = 64 * times
	Engine.time_scale = times


# --- Results ------------------------------------------------------------------------------------

## Each thing against the stretches with everything before and after it, over all rounds.
func _sum_up() -> void:
	var rows: Array[Dictionary] = []
	var spread: Array[float] = _get_spread()
	var with_all: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	var bases: Array = _stretches.filter(func(s: Array) -> bool: return s[1] == EVERYTHING)
	for i: int in MEASURES.size():
		for base: Array in bases:
			with_all[i] += base[2][i] / bases.size()
	for item: String in items:
		var row: Dictionary = {"name": item, "what": PerfTourItems.get_help(item), "same_match": true, "saves": {}, "noise": {}}
		var saved: Array[Array] = [[], [], [], [], []]
		for at: int in _stretches.size():
			if _stretches[at][1] != item:
				continue
			var before: Array = _find_base(at, -1)
			var after: Array = _find_base(at, 1)
			for i: int in MEASURES.size():
				saved[i].append((before[2][i] + after[2][i]) * 0.5 - _stretches[at][2][i])
			row.same_match = row.same_match and _stretches[at][3] == before[3]
		for i: int in MEASURES.size():
			var most: float = saved[i].max()
			var least: float = saved[i].min()
			row.saves[MEASURES[i]] = saved[i].reduce(func(sum: float, value: float) -> float: return sum + value, 0.0) / saved[i].size()
			row.noise[MEASURES[i]] = maxf(2.0 * spread[i] * sqrt(1.5 / rounds), (most - least) * 0.5)
		rows.append(row)
	# Without a picture a frame takes as long as the main loop sleeps.
	var by: String = "processor" if DisplayServer.get_name() == "headless" else "frame"
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.saves[by] > b.saves[by])
	var same: bool = bases.all(func(base: Array) -> bool: return base[3] == bases[0][3])
	data = {"made": Time.get_datetime_string_from_system(false, true), "map": String(Game.config.map), "seed": CmdArgs.get_perf_seed(), "label": Perf.label,
			"rounds": rounds, "stretch_sec": stretch_sec, "drawn": DisplayServer.get_name() != "headless", "repeats": same,
			"everything": _by_measure(with_all), "spread": _by_measure(spread), "items": rows, "machine": {}}
	for row: Array in PerfHardware.get_rows():
		data.machine[row[0]] = row[1]


static func _by_measure(values: Array[float]) -> Dictionary:
	var named: Dictionary = {}
	for i: int in MEASURES.size():
		named[MEASURES[i]] = values[i]
	return named


func _find_base(at: int, step: int) -> Array:
	while _stretches[at][1] != EVERYTHING:
		at += step
	return _stretches[at]


## How far one stretch with everything is from the next, as the deviation of a single one, by measure.
func _get_spread() -> Array[float]:
	var spread: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	var bases: Array = _stretches.filter(func(s: Array) -> bool: return s[1] == EVERYTHING)
	for i: int in MEASURES.size():
		var sum: float = 0.0
		for n: int in range(1, bases.size()):
			sum += pow(bases[n][2][i] - bases[n - 1][2][i], 2.0)
		spread[i] = sqrt(sum / (2.0 * maxi(1, bases.size() - 1)))
	return spread


func _write() -> void:
	var lines: PackedStringArray = ["NEON ARENA PERFORMANCE TOUR   %s" % data.made, "",
			"What a frame and a tick cost less without it, in ms, the dearest first (by the frame, or by the processor where nothing is drawn). After +-: the noise; ( ) = no more than that.", ""]
	for key: String in data.machine:
		lines.append("  %-18s %s" % [key, data.machine[key]])
	lines.append("  %-18s %s" % ["label", Perf.label if not Perf.label.is_empty() else "none"])
	lines.append("  %-18s %s, seed %d, %d stretches of %.0f s, no vsync" % ["match", data.map, data.seed, _stretches.size(), stretch_sec])
	lines.append("  %-18s %s" % ["repeats", "yes, tick for tick" if data.repeats else "NO: the same match went differently, so take the numbers with care"])
	lines.append("")
	lines.append("  %-14s %18s %18s %18s %18s %14s" % ["", "frame", "processor", "one tick", "graphics card", "draw calls"])
	lines.append("  %-14s %18s %18s %18s %18s %14s" % [EVERYTHING, "%.2f" % data.everything.frame, "%.2f" % data.everything.processor, "%.3f" % data.everything.tick,
			"%.2f" % data.everything.gpu if data.everything.gpu > 0.0 else PerfHardware.NOT_AVAILABLE, "%.0f" % data.everything.draw_calls])
	for row: Dictionary in data["items"]:
		var cells: PackedStringArray = []
		for key: String in MEASURES:
			cells.append(_to_cell(row.saves[key], row.noise[key], 3 if key == "tick" else (0 if key == "draw_calls" else 2)))
		if data.everything.gpu <= 0.0:
			cells[3] = "-"
		lines.append("  %-14s %18s %18s %18s %18s %14s" % ["- " + row.name.left(20), cells[0], cells[1], cells[2], cells[3], cells[4]])
	lines.append("")
	for row: Dictionary in data["items"]:
		lines.append("  %-14s %s%s" % [row.name.left(22), row.what, "" if row.same_match else ". CHANGES THE MATCH: the bots did other things, which is part of these numbers"])
	if not data.drawn:
		lines.append("\n  Nothing was drawn: these are the costs of the scripts and the ticks only.")
	else:
		lines.append("\n  Processor and graphics card work at the same time: a frame gets shorter only by what the slower of the two is spared.")
	text = "\n".join(lines) + "\n"


static func _to_cell(value: float, noise: float, digits: int) -> String:
	var number: String = ("%." + str(digits) + "f") % value
	var around: String = ("+-%." + str(digits) + "f") % noise
	return "(%s) %s" % [number, around] if absf(value) <= noise or number.to_float() == 0.0 else "%s %s" % [number, around]


## Not named like the reports, so that `tools/perf_compare.py` does not take it for one.
func _save() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	file_path = FOLDER.path_join("tour_%s_%s.txt" % [str(data.made).replace(" ", "_").replace(":", "-"), data.map])
	for ending: String in [".txt", ".json"]:
		var file: FileAccess = FileAccess.open(file_path.trim_suffix(".txt") + ending, FileAccess.WRITE)
		if file != null:
			file.store_string(text if ending == ".txt" else JSON.stringify(PerfReport._rounded(data), " ", false) + "\n")
	var old: Array = Array(DirAccess.get_files_at(FOLDER)).filter(func(f: String) -> bool: return f.begins_with("tour_") and f.ends_with(".txt"))
	old.sort()
	for i: int in maxi(0, old.size() - KEEP):
		PerfReport.remove(FOLDER.path_join(old[i]))
