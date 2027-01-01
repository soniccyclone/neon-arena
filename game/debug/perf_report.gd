class_name PerfReport
extends RefCounted
## Turns what `PerfRecorder` measured into text that reads well in a chat, and into the same as JSON for `tools/perf_compare.py`, and keeps the last few as
## files. Nothing personal and no model of a processor or graphics card may get in: see `PerfHardware`.

const FOLDER: String = "user://perf"
const KEEP: int = 10
const MISSING: String = PerfHardware.NOT_AVAILABLE
const SECTIONS: Array[String] = ["SUMMARY", "MACHINE", "SETTINGS", "MATCH", "FRAME TIMES", "WHERE THE TIME GOES", "TICKS", "ZONES", "COUNTS",
		"MEASURING", "DRAWING", "MEMORY", "LONGEST FRAMES", "SLOW FRAMES", "THE FIRST 5 SECONDS", "OVER TIME"]
## All there is of them in a build without the instrumentation.
const BASIC_SECTIONS: Array[String] = ["SUMMARY", "MACHINE", "SETTINGS", "MATCH", "FRAME TIMES", "DRAWING", "MEMORY"]
## What may lie beside a report: the same as data, the slow frames and the trace for a trace viewer, and the table of all frames.
const COMPANIONS: Array[String] = [".json", "_slow.json", "_trace.json", "_frames.tsv"]
## [channel, label]. An indented one is part of the one before it that is not.
const PARTS: Array[Array] = [
	["own_scripts", "scripts: player, HUD, effects"],
	["other_scripts", "scripts: other characters, animation"],
	["deferred", "skeleton poses, HUD drawing, timers"],
	["tick_bots", "ticks: bot brains, player input"],
	["tick_characters", "ticks: characters, weapons, pickups"],
	["tick_engine", "ticks: physics engine, navigation"],
	["draw", "drawing, may include waiting"],
	["draw_setup", "  preparing the scene"],
	["draw_cpu", "  handing it to the graphics driver"],
	["wait", "  the rest: driver, graphics card, screen"],
	["outside", "waiting for the screen, input, sound"],
]
## What each part is called when it is the biggest.
const SINKS: Dictionary[String, String] = {
	"own_scripts": "scripts of the player, HUD and effects", "other_scripts": "scripts and animation of the other characters",
	"deferred": "skeleton poses and HUD drawing", "tick_bots": "bot brains", "tick_characters": "movement and weapons of the characters",
	"tick_engine": "the physics engine", "draw_setup": "preparing the scene for drawing", "draw_cpu": "handing the picture to the graphics driver",
	"gpu": "the graphics card"}
## The average frame may be this much longer than a picture of the screen while the game still counts as keeping up with it. The median
## alone does not tell: every third frame can be late without moving it.
const KEEPS_UP: float = 1.08
## A frame with this many ticks makes up for a late one before it. Two are normal now and then: there are 64 a second.
const CATCHING_UP: int = 3
const USUAL_REFRESH_RATES: Array[float] = [60.0, 75.0, 90.0, 120.0, 144.0, 165.0, 240.0]

var text: String = ""
var data: Dictionary = {}
## "limit" and "sink" in words, for the screen of the game.
var limit: String = ""
var sink: String = ""
var file_path: String = ""
var _lines: PackedStringArray = []


## `snapshot` as made by `PerfRecorder.snapshot`, the rest as made by `PerfHardware`.
func _init(snapshot: Dictionary, hardware: Array[Array], settings: Array[Array], refresh_rate: float) -> void:
	data = snapshot.duplicate()
	data["hardware"] = _to_dictionary(hardware)
	data["settings"] = _to_dictionary(settings)
	data["refresh_rate"] = refresh_rate
	data["made"] = Time.get_datetime_string_from_system(false, true)
	_judge()
	_write(hardware, settings)
	text = "\n".join(_lines) + "\n"


static func from_recorder(recorder: PerfRecorder) -> PerfReport:
	var measured: Dictionary = recorder.snapshot()
	return PerfReport.new(measured, PerfHardware.get_rows(),
			PerfHardware.get_settings(recorder.get_window(), measured.vsync_mode, measured.max_fps), PerfHardware.get_refresh_rate())


# --- Files --------------------------------------------------------------------------------------

## Writes the report into `folder` and removes the oldest ones there. Saving again replaces its own file.
func save(folder: String = FOLDER) -> Error:
	DirAccess.make_dir_recursive_absolute(folder)
	if file_path.is_empty():
		var stem: String = "perf_%s_%s" % [str(data.made).replace(" ", "_").replace(":", "-"), data.match.map]
		file_path = folder.path_join(stem + ".txt")
		var copy: int = 2
		while FileAccess.file_exists(file_path):
			file_path = folder.path_join("%s_%d.txt" % [stem, copy])
			copy += 1
	var file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.close()
	store(".json", (JSON.stringify(_rounded(data), " ", false) + "\n").to_utf8_buffer())
	var files: PackedStringArray = list(folder)
	for i: int in maxi(0, files.size() - KEEP):
		remove(folder.path_join(files[i]))
	return OK


## One of the COMPANIONS of a saved report.
func store(ending: String, bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(file_path.trim_suffix(".txt") + ending, FileAccess.WRITE)
	if file != null:
		file.store_buffer(bytes)


## A report and all that lies beside it.
static func remove(path: String) -> void:
	DirAccess.remove_absolute(path)
	for ending: String in COMPANIONS:
		if FileAccess.file_exists(path.trim_suffix(".txt") + ending):
			DirAccess.remove_absolute(path.trim_suffix(".txt") + ending)


## The saved reports, oldest first.
static func list(folder: String = FOLDER) -> PackedStringArray:
	var files: PackedStringArray = []
	if DirAccess.dir_exists_absolute(folder):
		for file: String in DirAccess.get_files_at(folder):
			if file.begins_with("perf_") and file.ends_with(".txt"):
				files.append(file)
	files.sort()
	return files


# --- Judgement ----------------------------------------------------------------------------------

func _mean(channel: String) -> float:
	return data.channels[channel].mean


func _wait_ms() -> float:
	return maxf(0.0, _mean("draw") - _mean("draw_setup") - _mean("draw_cpu"))


## What the frame rate hangs on, and the most expensive part of that.
func _judge() -> void:
	if data.basic:
		limit = Perf.why_not()
		sink = limit
		data["limit"] = limit
		data["sink"] = sink
		return
	var frame: float = maxf(0.001, _mean("frame"))
	var gpu: float = _mean("gpu")
	var busy: float = frame - _wait_ms() - _mean("outside")
	var interval: float = 1000.0 / data.refresh_rate if data.refresh_rate > 0.0 else 0.0
	var synced: bool = data.settings.get("vsync", "off") not in ["off", MISSING]
	if interval == 0.0: # Not every system tells. A screen gives itself away: frames take just as long as one of its pictures.
		for rate: float in USUAL_REFRESH_RATES:
			if absf(data.main.median * rate / 1000.0 - 1.0) < 0.04:
				interval = 1000.0 / rate
	if not data.drawn:
		limit = "nothing was drawn, so only the processor's share is real"
	elif data.max_fps > 0 and data.main.median <= 1050.0 / data.max_fps:
		limit = "the frame limit of %d: the processor needs %.1f ms of each %.1f ms" % [data.max_fps, busy, frame]
	elif synced and interval > 0.0 and data.main.median <= interval * 1.05 and frame <= interval * KEEPS_UP:
		limit = "the screen: the game keeps up with it (vsync), the processor needs %.1f ms of each %.1f ms" % [busy, frame]
	elif data.channels.draw_cpu.worst <= 0.0 and _mean("draw") > frame * 0.2:
		limit = "not known: drawing takes %.1f ms of each %.1f ms frame, and how much of that is waiting cannot be measured here" % [_mean("draw"), frame]
	elif gpu >= frame * 0.8:
		limit = "the graphics card: busy %.1f ms of each %.1f ms frame" % [gpu, frame]
	elif busy >= frame * 0.8:
		limit = "the processor: busy %.1f ms of each %.1f ms frame" % [busy, frame]
	elif gpu <= 0.0:
		limit = "probably the graphics card, which cannot be timed here: the processor waits %.1f ms of each %.1f ms frame" % [frame - busy, frame]
	else:
		limit = "no single one: processor %.1f ms, graphics card %.1f ms of each %.1f ms frame%s" % [busy, gpu, frame,
				"; vsync rounds up to the next picture of the screen" if synced else ""]
	var most: float = 0.0
	var biggest: String = ""
	for part: String in SINKS:
		if (part != "gpu" or gpu >= busy) and _mean(part) > most:
			most = _mean(part)
			biggest = part
	sink = "%s, %.1f ms a frame" % [SINKS.get(biggest, MISSING), most]
	data["limit"] = limit
	data["sink"] = sink


# --- Text ---------------------------------------------------------------------------------------

func _write(hardware: Array[Array], settings: Array[Array]) -> void:
	_lines.append("NEON ARENA PERFORMANCE REPORT   %s" % data.made)
	_section("SUMMARY")
	_row("frame rate", get_rate_line())
	_row("limited by", limit)
	_row("biggest cost", sink)
	_row("hitches", _get_hitch_line())
	_row("catching up", _get_catch_up_line())
	_row("game speed", "%.0f %% of real time%s" % [100.0 * data.speed, "" if data.speed > 0.97 else ": too slow to run every tick"])
	_section("MACHINE", "no models and no names: call it something with --perf-label=NAME")
	_row("label", data.run.label if not data.run.label.is_empty() else "none")
	for row: Array in hardware:
		_row(row[0], row[1])
	_row("clock while playing", _get_clock_line())
	if data.plugged.has(0) and data.plugged.has(1):
		_row("power", "CHANGED during the run: battery and mains")
	_section("SETTINGS")
	for row: Array in settings:
		_row(row[0], row[1])
	_write_match()
	_write_frames()
	if data.basic:
		_write_drawing()
		_write_memory()
		_section("NOT IN THIS REPORT", "where the time goes, ticks, zones, slow frames, traces: " + Perf.why_not())
		return
	_write_parts()
	_write_ticks()
	_section("ZONES", "after the first 5 s; the dearest first, each with what is inside it")
	_lines.append_array(PerfReportZones.get_zone_lines(data))
	_section("COUNTS")
	_lines.append_array(PerfReportZones.get_count_lines(data))
	_section("MEASURING", "what looking took, by the cost of an empty zone")
	_lines.append_array(PerfReportZones.get_overhead_lines(data))
	_write_drawing()
	_write_memory()
	_section("LONGEST FRAMES", "after the first 5 s; ms")
	_write_moments(data.moments)
	_section("SLOW FRAMES", "with the switch `slow`: all zones of a frame over its limit; the .json for a trace viewer has the frames before it too")
	_lines.append_array(PerfReportZones.get_slow_lines(data))
	_section("THE FIRST 5 SECONDS", "kept apart: shaders compile when something is first seen")
	_row("start of the game", "%s to the first menu" % _seconds(data.launch_ms))
	_row("loading the match", "%s to the end of its first frame%s" % [_seconds(data.load_ms),
			", %.0f ms of it drawing everything once" % data.draw_ahead_ms if data.get("draw_ahead_ms", 0.0) > 0.0 else ""])
	_row("frames", "%d, %.1f fps, %d over 33.3 ms, %d over 50 ms" % [data.opening.frames, data.opening.fps, data.opening.above["33.3"], data.opening.above["50"]])
	_write_moments(data.opening_moments)
	_write_timeline()


func get_rate_line() -> String:
	return "%.1f fps average, %.1f fps 1 %% low, %.1f fps 0.1 %% low" % [data.main.fps, data.main.low_1, data.main.low_01]


## A game can keep up on average and still stutter.
func _get_hitch_line() -> String:
	var count: int = data.main.above["50"]
	if count == 0:
		return "none (frames over 50 ms after the first 5 s)"
	var parts: Dictionary[String, float] = {"scripts": 0.0, "deferred": 0.0, "physics": 0.0, "draw": 0.0, "outside": 0.0}
	for moment: Dictionary in data.moments:
		if moment.frame > 50.0:
			for part: String in parts:
				parts[part] += moment[part]
	var most: String = parts.keys().reduce(func(a: String, b: String) -> String: return a if parts[a] >= parts[b] else b)
	var names: Dictionary[String, String] = {"scripts": "scripts", "deferred": "skeleton poses and HUD drawing", "physics": "ticks",
			"draw": "drawing", "outside": "waiting, input or sound"}
	return "%d frames over 50 ms after the first 5 s, up to %.0f ms, mostly in %s" % [count, data.main.worst, names[most]]


## What the processor really did, next to what it could do.
func _get_clock_line() -> String:
	var clock: Dictionary = data.clock
	if clock.samples == 0:
		return MISSING
	return "%.2f GHz on average (lowest %.2f, highest %.2f) on the core of the game, looked at %d times" % [
			clock.mean, clock.lowest, clock.highest, clock.samples]


## Late frames that make the next ones late: whether that happens, and what it costs.
func _get_catch_up_line() -> String:
	var frames: int = 0
	var late: int = 0
	for count: int in data.steps.size():
		frames += data.steps[count]
		if count >= CATCHING_UP:
			late += data.steps[count]
	if late == 0:
		return "never: no frame had to run %d ticks or more" % CATCHING_UP
	return "%d frames (%.1f %%) ran %d or more ticks to make up for a late one, about %.0f ms of work each time" % [
			late, 100.0 * late / frames, CATCHING_UP, CATCHING_UP * _get_tick_ms()]


func _get_tick_ms() -> float:
	return _mean("physics") / maxf(0.001, float(data.ticks) / _count_frames())


func _count_frames() -> int:
	return maxi(1, data.main.frames + data.opening.frames if data.main.frames != data.opening.frames else data.main.frames)


func _write_match() -> void:
	var info: Dictionary = data.match
	_section("MATCH")
	_row("map", "%s (%s, %s)" % [info.map, info.kind, str(info.difficulty).to_lower() + " bots" if info.bots > 0 else "no bots"])
	_row("characters", "%d, %.1f alive on average, %d bots%s" % [info.characters, data.alive, info.bots,
			", and a bot plays for the player" if info.played_by_bot else ""])
	if data.began_sec > 0.0:
		_row("began", "%.0f s into the match, when measuring was switched on" % data.began_sec)
	_row("measured", "%.0f s, %d frames while paused left out, %d frames without the focus" % [data.recorded_sec, data.paused_frames, data.unfocused_frames])
	if data.unwatched_frames > 0:
		_row("in the background", "%d of these frames without vsync, because a net match has to go on" % data.unwatched_frames)
	_row("dice", "seed %d" % data.run.seed if data.run.seed != 0 else "not seeded: another match every time")
	_row("fingerprint", data.run.fingerprint)
	_row("view", "third person %.0f %% of the time" % (100.0 * info.third_person_share))
	_row("network", info.net)


func _write_frames() -> void:
	var main: Dictionary = data.main
	var share: float = 100.0 / maxi(1, main.frames)
	_section("FRAME TIMES", "after the first 5 s" if data.main.frames != data.opening.frames else "of the first 5 s, there is no more")
	_row("frames", "%d in %.0f s" % [main.frames, main.seconds])
	_row("ms", "median %.1f   95%% %.1f   99%% %.1f   worst %.1f" % [main.median, main.p95, main.p99, main.worst])
	_row("too long", "over 16.7 ms: %d (%.1f %%)   over 33.3 ms: %d (%.1f %%)   over 50 ms: %d (%.1f %%)" % [
			main.above["16.7"], main.above["16.7"] * share, main.above["33.3"], main.above["33.3"] * share, main.above["50"], main.above["50"] * share])
	var parts: PackedStringArray = []
	var from: float = 0.0
	for bar: Array in main.histogram:
		if bar[1] > 0:
			parts.append("%s: %.1f%%" % ["%.0f-%.0f" % [from, bar[0]] if bar[0] > 0.0 else "over %.0f" % from, bar[1] * share])
		from = bar[0]
	_row("spread, ms", "   ".join(parts))


func _write_parts() -> void:
	_section("WHERE THE TIME GOES", "ms per frame, processor")
	_lines.append("  %-40s %8s %8s %8s %7s" % ["", "average", "95%", "worst", "share"])
	var frame: float = maxf(0.001, _mean("frame"))
	for part: Array in PARTS:
		var in_drawing: bool = part[0] in ["draw", "draw_setup", "draw_cpu", "wait"]
		if in_drawing and not data.drawn:
			_lines.append("  %-40s %s" % [part[1], MISSING])
		elif part[0] in ["draw_setup", "draw_cpu", "wait"] and data.channels.draw_cpu.worst <= 0.0:
			_lines.append("  %-40s %s" % [part[1], MISSING])
		elif part[0] == "wait":
			_lines.append("  %-40s %8.2f %8s %8s %6.0f%%" % [part[1], _wait_ms(), "", "", 100.0 * _wait_ms() / frame])
		else:
			var row: Dictionary = data.channels[part[0]]
			_lines.append("  %-40s %8.2f %8.2f %8.2f %6.0f%%" % [part[1], row.mean, row.p95, row.worst, 100.0 * row.mean / frame])
	var whole: Dictionary = data.channels.frame
	_lines.append("  %-40s %8.2f %8.2f %8.2f %6.0f%%" % ["whole frame", whole.mean, whole.p95, whole.worst, 100.0])
	var gpu: Dictionary = data.channels.gpu
	if gpu.worst > 0.0:
		_lines.append("  %-40s %8.2f %8.2f %8.2f %6.0f%%" % ["graphics card, at the same time", gpu.mean, gpu.p95, gpu.worst, 100.0 * gpu.mean / frame])
	else:
		_lines.append("  %-40s %s" % ["graphics card, at the same time", MISSING])


func _write_ticks() -> void:
	var steps: Array = data.steps
	var frames: int = _count_frames()
	var physics: Dictionary = data.channels.physics
	_section("TICKS", "%d a second are due; a slow machine runs several per frame" % data.tick_rate)
	_row("all ticks, ms/frame", "average %.2f   95%% %.2f   worst %.2f" % [physics.mean, physics.p95, physics.worst])
	_row("one tick, ms", "%.2f on average, %.1f %% of all time" % [_get_tick_ms(), 100.0 * physics.mean / maxf(0.001, _mean("frame"))])
	var parts: PackedStringArray = []
	var many: int = 0
	for count: int in steps.size():
		if count >= 4:
			many += steps[count]
		else:
			parts.append("%d: %.1f%%" % [count, 100.0 * steps[count] / frames])
	parts.append("4 or more: %.1f%%" % (100.0 * many / frames))
	_row("ticks in a frame", "   ".join(parts))
	_row("limit of %d reached" % data.max_steps, "%d times%s" % [data.max_step_hits, ": what more was due then was let go, and the game ran slower for a moment" if data.max_step_hits > 0 else ""])
	_row("navigation, ms", "%.2f, worst of each second on average" % data.navigation_ms if data.navigation_ms > 0.0 else MISSING)


func _write_drawing() -> void:
	_section("DRAWING", "per frame")
	if not data.drawn:
		_row("everything", MISSING)
		return
	for row: Array in [["draw calls", "draw_calls"], ["triangles, lines, points", "primitives"], ["objects", "objects"]]:
		_row(row[0], "%.0f average, %.0f peak" % [data[row[1]].mean, data[row[1]].peak])
	_row("draw calls by kind", "3D view %.0f, shadows %.0f, HUD %.0f" % [data.calls_3d, data.calls_shadow, data.calls_2d])
	if data.basic:
		_row("graphics card, ms", "%.2f average" % _mean("gpu") if _mean("gpu") > 0.0 else MISSING)
		return
	_lines.append("  %-16s %8s %10s %18s %14s" % ["draw calls", "frames", "ms/frame", "processor drawing", "graphics card"])
	for row: Dictionary in data.by_load:
		_lines.append("  %-16s %8d %10.2f %18.2f %14s" % ["%d to %d" % [row.from, row.from + PerfRecorder.LOAD_STEP - 1], row.frames, row.ms,
				row.draw_cpu_ms, "%.2f" % row.gpu_ms if row.gpu_ms > 0.0 else MISSING])


func _write_memory() -> void:
	_section("MEMORY")
	var peak: float = PerfHardware.get_process_peak_mb()
	_row("whole game, peak", "%.0f MB" % peak if peak > 0.0 else MISSING)
	_row("video memory, peak", _megabytes(data.video_bytes))
	_row("textures, peak", _megabytes(data.texture_bytes))
	_row("engine's own count", _megabytes(data.static_bytes) + (" (only in debug builds)" if data.static_bytes <= 0.0 else ""))
	_row("nodes, peak", "%.0f" % data.nodes)
	_row("orphan nodes", "%.0f" % data.orphans if OS.is_debug_build() else MISSING + " (only in debug builds)")


func _write_moments(moments: Array) -> void:
	if moments.is_empty():
		_lines.append("  none")
		return
	_lines.append("  %7s %7s %8s %6s %6s %6s %8s %6s %6s %6s %6s  %s" % ["at", "frame", "scripts", "poses", "ticks", "draw", "outside", "gpu", "ticks",
			"calls", "alive", "just before, * = for the first time"])
	_lines.append("  %7s %7s %8s %6s %6s %6s %8s %6s %6s" % ["s", "ms", "ms", "ms", "ms", "ms", "ms", "ms", "count"])
	for m: Dictionary in moments:
		_lines.append("  %7.1f %7.1f %8.1f %6.1f %6.1f %6.1f %8.1f %6s %6d %6d %6d  %s" % [m.at, m.frame, m.scripts, m.deferred, m.physics, m.draw,
				m.outside, "%.1f" % m.gpu if m.gpu > 0.0 else "-", m.steps, m.draw_calls, m.alive, PerfEvents.describe(int(m.events), m.firsts)])


## Down the page one line per measure, across one number for every 5 s, so that ten minutes still fit.
func _write_timeline() -> void:
	_section("OVER TIME", "one number for every %.0f s; ms are averages per frame" % PerfRecorder.SLICE_SEC)
	var names: Dictionary[String, String] = {"fps": "fps", "low": "slowest frame, fps", "scripts_ms": "scripts, poses", "physics_ms": "ticks",
			"draw_ms": "drawing and wait", "gpu_ms": "graphics card", "draw_calls": "draw calls", "ghz": "clock, GHz"}
	for key: String in names:
		var values: PackedStringArray = []
		var empty: bool = true
		for slice: Array in data.timeline:
			var value: float = 0.0
			match key:
				"fps": value = 1000.0 / slice[1] if slice[1] > 0.0 else 0.0
				"low": value = 1000.0 / slice[2] if slice[2] > 0.0 else 0.0
				_: value = slice[PerfRecorder.SLICE_FIELDS.find(StringName(key))]
			empty = empty and value <= 0.0
			values.append(("%.2f" if key == "ghz" else "%.1f" if key.ends_with("_ms") else "%.0f") % value)
		_row(names[key], " ".join(values) if not empty else MISSING)


func _section(title: String, note: String = "") -> void:
	_lines.append("")
	_lines.append(title + ("  (%s)" % note if not note.is_empty() else ""))


func _row(label: String, value: String) -> void:
	_lines.append("  %-24s %s" % [label, value])


static func _seconds(ms: float) -> String:
	return "%.1f s" % (ms / 1000.0) if ms >= 0.0 else MISSING


static func _megabytes(bytes: float) -> String:
	return "%.0f MB" % (bytes / 1048576.0) if bytes > 0.0 else MISSING


static func _to_dictionary(rows: Array[Array]) -> Dictionary:
	var found: Dictionary = {}
	for row: Array in rows:
		found[row[0]] = row[1]
	return found


## So many digits are plenty.
static func _rounded(value: Variant) -> Variant:
	if value is float:
		return 0.0 if not is_finite(value) else snappedf(value, 0.00001 if absf(value) < 1.0 else 0.001) if absf(value) < 1000.0 else roundf(value)
	if value is Array:
		return (value as Array).map(_rounded)
	if value is Dictionary:
		var copy: Dictionary = {}
		for key: Variant in value:
			copy[key] = _rounded(value[key])
		return copy
	return value
