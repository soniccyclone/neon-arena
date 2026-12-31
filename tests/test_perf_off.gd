extends ControllerTestBase
## Nothing of the measuring runs in a match that nobody asked to measure, and everything that needs it switches it on.


func _start(ticks: int = 8) -> void:
	await _open_app()
	app.start_match()
	app.session.warmup_left = 0.001
	await _ticks(ticks)


## Nodes in the tree whose only work is to mark a time.
func _count_marks() -> int:
	return get_tree().root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.is_class("NeonPerfMark") or n.is_class("NeonPerfPump")).size()


func _is_quiet() -> bool:
	return not (Perf.recording or Perf.on or Perf.counting or Perf.deep or Perf.asks or app.perf.recording or app.perf.is_processing() or app.perf.is_physics_processing() or (Perf.core != null and Perf.core.is_helping()))


func test_an_ordinary_match_does_no_timing_work() -> void:
	Perf.prepare() # So that there is a clock to count, whatever ran before.
	await _start()
	check(_is_quiet(), "nothing is switched on")
	check(_count_marks() == 0, "no marks in the tree: %d" % _count_marks())
	var before: int = Perf.get_clock_reads()
	await _ticks(128)
	check(Perf.get_clock_reads() == before, "not one look at the clock in 128 ticks: %d" % (Perf.get_clock_reads() - before))
	check(app.perf.recorded_frames == 0 and app.perf.get_played_ticks() == 0, "no frame, no tick recorded")
	UserSettings.set_value(&"fps_counter", true)
	await _ticks(16)
	check(_is_quiet() and Perf.get_clock_reads() == before, "nor for the FPS counter, which counts by itself")
	UserSettings.set_value(&"fps_counter", false)
	if not Perf.is_available():
		check(Perf.core == null, "there is nothing here that could")
		await _done()
		return
	Perf.asked = true
	app.update_perf()
	await _ticks(16)
	check(Perf.get_clock_reads() > before + 100 and _count_marks() > 5, "it would have been seen: %d looks, %d marks" % [Perf.get_clock_reads() - before, _count_marks()])
	Perf.asked = false
	app.update_perf()
	await _ticks(2)
	before = Perf.get_clock_reads()
	await _ticks(32)
	check(_is_quiet() and _count_marks() == 0 and Perf.get_clock_reads() == before, "and off again, it is gone")
	for file: String in PerfReport.list():
		PerfReport.remove(PerfReport.FOLDER.path_join(file))
	await _done()


func test_whatever_needs_it_switches_it_on() -> void:
	if not Perf.is_available():
		check(true, "this build can not")
		return
	UserSettings.developer_tools = true
	await _start()
	for pair: Array in [["perf 1", "perf 0"], ["perf_record 1", "perf_record 0"], ["perf_level slow 1", "perf_level slow 0"], ["perf_level detail 1", "perf_level detail 0"]]:
		check(_is_quiet(), "off before " + pair[0])
		_good(pair[0])
		await _ticks(2)
		check(app.perf.recording and Perf.recording, "on by " + pair[0])
		_good(pair[1])
		await _ticks(2)
	check(_is_quiet(), "off after them")
	Perf.disabled = true
	Perf.asked = true
	check(not app.wants_perf(), "--no-perf has the last word")
	Perf.disabled = false
	Perf.asked = false
	await _done()


## The build that players get. In the dev build `--no-native` and a missing library say the same.
func test_a_build_without_it_says_so() -> void:
	UserSettings.developer_tools = true
	if Perf.is_available():
		check(Perf.get_flavour().begins_with("dev") and Native.describe().contains(", dev, works"), "the dev build says what it is: " + Native.describe())
		return
	await _start()
	check(not Perf.why_not().is_empty() and (not Native.is_available() or Perf.why_not() == Perf.NOTHING), "why not: " + Perf.why_not())
	for line: String in ["perf_level slow 1", "perf_level", "perf_tour"]:
		_bad(line, Perf.why_not())
	Perf.switches = 0
	for line: String in ["perf 2", "perf_record 1"]:
		var result: DevConsole.Result = app.console.execute(line)
		check(result.ok and result.text.contains(Perf.why_not()), "%s: %s" % [line, result.text])
	UserSettings.set_value(&"fps_counter", true)
	await _ticks(64)
	check(app.perf.recording and app.perf.is_basic and Perf.core == null and not Perf.recording, "frame times only")
	var overlay: Node = app.find_children("*", "PerfOverlay", true, false)[0]
	check(overlay.get_node("LiveNumbers").text.contains(Perf.why_not()) and overlay.get_node("LiveNumbers").text.contains(" ms"), "on the screen: " + overlay.get_node("LiveNumbers").text)
	check(overlay.get_node("FpsCounter").visible and not overlay.get_node("Budget").visible, "with the counter and without empty bars")
	var report: PerfReport = PerfReport.from_recorder(app.perf)
	check(report.data.main.fps > 0.0 and report.text.contains("NOT IN THIS REPORT"), "a report of the frames")
	UserSettings.set_value(&"fps_counter", false)
	UserSettings.set_value(&"perf_overlay", 0)
	Perf.asked = false
	app.update_perf()
	await _done()


## Each class with zones has flags of its own; one that `PerfSites` does not know would never be timed.
func test_every_class_with_zones_is_known() -> void:
	Perf.prepare()
	var flags: Dictionary[String, Array] = {"perf_on": PerfSites._on, "perf_deep": PerfSites._deep, "perf_counting": PerfSites._counting, "perf_asks": PerfSites._asks}
	var found: Dictionary[String, int] = {"perf_on": 0, "perf_deep": 0, "perf_counting": 0, "perf_asks": 0}
	for path: String in _find_scripts("res://game"):
		var text: String = FileAccess.get_file_as_string(path)
		if not path.begins_with("res://game/perf/"):
			check(not RegEx.create_from_string("\\bif (not )?Perf\\.(on|deep|counting|asks)\\b").search(text), "%s asks its own flags" % path)
		for flag: String in flags:
			if text.contains("\nstatic var %s: bool" % flag):
				found[flag] += 1
				check(flags[flag].any(func(site: GDScript) -> bool: return site.resource_path == path), "%s is among the sites for %s" % [path, flag])
	for flag: String in flags:
		check(found[flag] == flags[flag].size() and found[flag] > 5, "%s: %d classes" % [flag, found[flag]])


func _find_scripts(folder: String) -> PackedStringArray:
	var all: PackedStringArray = []
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			all.append(folder.path_join(file))
	for inner: String in DirAccess.get_directories_at(folder):
		all.append_array(_find_scripts(folder.path_join(inner)))
	return all
