extends ControllerTestBase
## The closer levels in a match: slow frames and what they keep, the trace, the table of all frames. They are in C++ only.

const FOLDER: String = "user://test_perf_closer"


## A match with these switches of `Perf`, which goes on for a moment and once stands still for 60 ms.
func _play(switches: int, stand_still: bool = true) -> void:
	Perf.switches = switches
	await _open_app()
	app.start_match()
	app.session.warmup_left = 0.001
	await _wait(0.8)
	if stand_still:
		app.perf._events.note_first(&"test thing")
		if Perf.on: Perf.core.enter(PerfZones.Id.FX)
		OS.delay_msec(60)
		if Perf.on: Perf.core.leave()
	await _wait(0.3)


func _wait(sec: float) -> void:
	var until: int = Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame


func _finish() -> void:
	Perf.switches = 0
	Perf.trace_sec = Perf.TRACE_SEC
	if DirAccess.dir_exists_absolute(FOLDER):
		for file: String in DirAccess.get_files_at(FOLDER):
			DirAccess.remove_absolute(FOLDER.path_join(file))
		DirAccess.remove_absolute(FOLDER)
	await _done()


func _save() -> PerfReport:
	var report: PerfReport = PerfReport.from_recorder(app.perf)
	check(report.save(FOLDER) == OK, "saved")
	report.set_meta(&"beside", app.perf.store_beside(report))
	return report


## The events of a trace file, after a look at each: names, kinds, times.
func _read_trace(report: PerfReport, ending: String) -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(report.file_path.trim_suffix(".txt") + ending))
	check(data is Dictionary and data.has("traceEvents"), ending + " is JSON as a trace viewer wants it")
	if not data is Dictionary:
		return []
	var wrong: int = 0
	var before: float = -INF
	for event: Dictionary in data.traceEvents:
		var good: bool = event.name is String and event.ph in ["X", "M", "i"] and event.has("pid") and event.has("tid")
		if event.ph == "X":
			good = good and event.ts is float and event.dur is float and event.dur >= 0.0 and event.ts >= before
			before = event.ts
		wrong += int(not good)
	check(wrong == 0, "%s: %d events, %d of them wrong" % [ending, data.traceEvents.size(), wrong])
	return data.traceEvents


func test_a_slow_frame_is_kept() -> void:
	await _play(Perf.Switch.SLOW)
	var report: PerfReport = _save()
	if not Perf.has_ring():
		check(report.data.slow.is_empty(), "not without the C++ part")
		await _finish()
		return
	var ours: Array = report.data.slow.filter(func(one: Dictionary) -> bool: return one.firsts.has("test thing"))
	check(ours.size() >= 1, "kept, with what was new: %s" % [report.data.slow.map(func(one: Dictionary) -> String: return "%.1f %s" % [one.ms, one.firsts])])
	if not ours.is_empty():
		check(ours[0].ms >= 60.0 and ours[0].frames.size() >= 3, "60 ms, and the frames before it: %.1f ms, %d" % [ours[0].ms, ours[0].frames.size()])
		var ms: float = 0.0
		for place: Dictionary in ours[0].frames[-1].places:
			ms = maxf(ms, place.ms if place.depth > 0 else 0.0)
		check(ms >= 55.0, "its tree says where: %.1f ms in one place" % ms)
	check(report.text.contains("*test thing"), "in the text too")
	check((report.get_meta(&"beside") as PackedStringArray).has("_slow.json"), "and a file for a trace viewer")
	var events: Array = _read_trace(report, "_slow.json")
	check(events.any(func(e: Dictionary) -> bool: return e.name == "first test thing" and e.ph == "i"), "with what happened marked in it")
	check(events.any(func(e: Dictionary) -> bool: return e.name == "tick"), "and ticks")
	await _finish()


func test_trace_and_table() -> void:
	if not Perf.has_ring():
		Perf.prepare()
	if not Perf.has_ring():
		check(true, "both need the C++ part")
		return
	Perf.trace_sec = 0.4
	await _play(Perf.Switch.TRACE | Perf.Switch.TABLE | Perf.Switch.DETAIL | Perf.Switch.QUERIES, false)
	var report: PerfReport = _save()
	var events: Array = _read_trace(report, "_trace.json").filter(func(e: Dictionary) -> bool: return e.ph == "X")
	var last: float = 0.0
	for event: Dictionary in events:
		last = maxf(last, event.ts + event.dur)
	check(not events.is_empty() and last - events[0].ts < 700000.0, "as long as asked, and a frame: %.0f us" % (last - events[0].ts))
	for wanted: String in ["frame", "tick", "bot", "character", "move_and_slide"]:
		check(events.any(func(e: Dictionary) -> bool: return e.name == wanted), "%s is in it" % wanted)
	var table: PackedStringArray = FileAccess.get_file_as_string(report.file_path.trim_suffix(".txt") + "_frames.tsv").split("\n", false)
	check(table[0] == "frame\tzone\tusec\tcalls", "the table has its heading")
	check(table.size() > 200 and table[-1].split("\t").size() == 4, "and lines: %d" % table.size())
	for ending: String in PerfReport.COMPANIONS:
		var path: String = report.file_path.trim_suffix(".txt") + ending
		if FileAccess.file_exists(path):
			var text: String = FileAccess.get_file_as_string(path)
			for private: String in [OS.get_environment("USER"), OS.get_environment("HOME"), OS.get_environment("HOSTNAME")]:
				check(private.length() < 3 or not text.contains(private), "nothing personal in *%s" % ending)
	PerfReport.remove(report.file_path)
	check(DirAccess.get_files_at(FOLDER).is_empty(), "all of it goes with the report")
	await _finish()


## By the console in the middle of a match: from then on.
func test_trace_by_the_console() -> void:
	if not Perf.has_ring():
		Perf.prepare()
	await _play(0, false)
	check(not Perf.has_ring() or Perf.core.get_trace_size() == 0, "none yet")
	Perf.turn(Perf.Switch.TRACE, true)
	await _wait(0.3)
	check(not Perf.has_ring() or Perf.core.get_trace_size() > 100, "and then there is one")
	await _finish()
