extends ControllerTestBase
## The performance report: its numbers, what is in it, what must never be, and the ways to it.

const FOLDER: String = "user://test_perf"


func _stats_of(times: Array[float]) -> PerfStats:
	var stats: PerfStats = PerfStats.new(1)
	for ms: float in times:
		stats.add(PackedFloat64Array([ms]))
	return stats


func _fake_hardware() -> Array[Array]:
	return [["processor", "4 threads"], ["renderer", "test"]]


func _report_of(snapshot: Dictionary, refresh: float = 60.0, vsync: String = "on") -> PerfReport:
	var settings: Array[Array] = [["vsync", vsync]]
	return PerfReport.new(snapshot, _fake_hardware(), settings, refresh)


## Runs a match for a few real frames and leaves it running.
func _play(frames: int = 40) -> void:
	await _open_app()
	app.start_match()
	app.session.warmup_left = 0.001
	await _frames(frames)


func _clean() -> void:
	for folder: String in [FOLDER, PerfReport.FOLDER]:
		for file: String in PerfReport.list(folder):
			PerfReport.remove(folder.path_join(file))


func test_statistics() -> void:
	var times: Array[float] = []
	for i: int in 1000:
		times.append(10.0 if i < 980 else (20.0 if i < 990 else 40.0))
	times[999] = 120.0
	var stats: PerfStats = _stats_of(times)
	check(stats.frames == 1000, "all counted")
	check_near(stats.get_mean(0), (980 * 10.0 + 10 * 20.0 + 9 * 40.0 + 120.0) / 1000.0, 0.001, "mean")
	check_near(stats.get_percentile(0, 0.5), 10.0, 0.05, "median")
	check_near(stats.get_percentile(0, 0.95), 10.0, 0.05, "95th")
	check_near(stats.get_percentile(0, 0.99), 20.0, 0.05, "99th")
	check_near(stats.get_worst(0), 120.0, 0.001, "worst")
	check_near(stats.get_slowest_mean(0, 0.01), 48.0, 0.1, "slowest 1 %")
	check_near(stats.get_slowest_mean(0, 0.001), 120.0, 0.6, "slowest 0.1 %")
	check(stats.count_above(0, 16.7) == 20 and stats.count_above(0, 33.3) == 10 and stats.count_above(0, 50.0) == 1, "too long ones")
	stats.clear()
	check(stats.frames == 0 and stats.get_mean(0) == 0.0 and stats.get_percentile(0, 0.99) == 0.0, "empty after clear")


func test_recorder_counts_steps_and_long_frames() -> void:
	await _play(4)
	var perf: PerfRecorder = app.perf
	check(perf.recording, "a match is measured by itself")
	app.process_mode = Node.PROCESS_MODE_DISABLED
	perf.process_mode = Node.PROCESS_MODE_DISABLED
	perf.start(app.session)
	for i: int in 400:
		perf.values[PerfRecorder.Channel.FRAME] = 200.0 if i == 390 else 25.0
		perf.values[PerfRecorder.Channel.DRAW] = 150.0 if i == 390 else 1.0
		perf._steps = 8 if i == 390 else (2 if i % 2 == 0 else 1)
		perf._record()
	var shot: Dictionary = perf.snapshot()
	check(shot.steps[1] == 200 and shot.steps[2] == 199 and shot.steps[8] == 1, "ticks per frame: %s" % [shot.steps])
	check(shot.max_step_hits == 1, "one frame at the limit")
	check(absi(shot.opening.frames - 200) <= 1 and shot.opening.frames + shot.main.frames == 400, "the first 5 s are kept apart")
	check_near(shot.main.worst, 200.0, 0.001, "longest")
	check(shot.moments.size() == PerfRecorder.KEPT[1], "keeps the longest frames")
	check_near(shot.moments[0].frame, 200.0, 0.001, "the longest first")
	check_near(shot.moments[0].at, 9.75, 0.05, "and when it was")
	check(int(shot.moments[0].steps) == 8, "and its ticks")
	check(shot.timeline.size() == 3 and absi(shot.timeline[0][0] - 200) <= 1, "one row for every 5 s: %d" % shot.timeline.size())
	check_near(shot.speed, (99 * 2 + 100 + 8) / (199 * 0.025 + 0.2) / 64.0, 0.02, "share of the ticks that were due")
	perf.start(app.session)
	shot = perf.snapshot()
	check(shot.recorded_sec == 0.0 and shot.moments.is_empty() and shot.timeline.is_empty() and shot.main.frames == 0 and shot.ticks == 0,
			"a new match starts from nothing: %s" % [[shot.recorded_sec, shot.moments, shot.timeline, shot.main.frames, shot.ticks]])
	await _done()


func test_parts_add_up_to_the_frame() -> void:
	await _play(20)
	var values: PackedFloat64Array = app.perf.values
	var sum: float = 0.0
	for channel: int in range(PerfRecorder.Channel.OWN_SCRIPTS, PerfRecorder.Channel.TICK_ENGINE + 1):
		check(values[channel] >= 0.0, "%s is not negative: %f" % [PerfRecorder.Channel.find_key(channel), values[channel]])
		sum += values[channel]
	check(values[PerfRecorder.Channel.FRAME] > 0.0, "a frame takes time")
	check_near(sum, values[PerfRecorder.Channel.FRAME], 0.01, "the parts make up the whole frame")
	var paused_before: int = app.perf.paused_frames
	var frames_before: int = app.perf.recorded_frames
	app.pause()
	await _frames(5)
	check(app.perf.paused_frames > paused_before, "paused frames are noticed")
	check(app.perf.recorded_frames <= frames_before + 1, "and left out")
	await _done()


func test_recording_reserves_nothing_per_frame() -> void:
	await _play(4)
	BotWorld.acquire().ground.is_ready(true) # Else its worker thread is still reserving memory.
	var perf: PerfRecorder = app.perf
	perf._sample()
	var objects: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	var memory: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	for i: int in 5000:
		perf._measure(Perf.core.end_frame(false))
		perf._record()
	check(Performance.get_monitor(Performance.OBJECT_COUNT) == objects, "no objects")
	check(Performance.get_monitor(Performance.MEMORY_STATIC) - memory < 1024.0,
			"no memory: %d bytes in 5000 frames" % int(Performance.get_monitor(Performance.MEMORY_STATIC) - memory))
	await _done()


func test_report_has_everything_and_nobody_in_it() -> void:
	await _play()
	var report: PerfReport = PerfReport.from_recorder(app.perf)
	for section: String in PerfReport.SECTIONS:
		check(("\n" + report.text).contains("\n%s" % section), "section %s" % section)
	for part: Array in PerfReport.PARTS:
		check(report.text.contains(part[1]), "row %s" % part[1])
	check(report.text.contains("graphics card, at the same time          not available"), "says so when the graphics card cannot be timed")
	check(report.text.contains("nothing was drawn"), "and that nothing was drawn")
	check(report.save(FOLDER) == OK, "saved")
	var written: String = FileAccess.get_file_as_string(report.file_path.trim_suffix(".txt") + ".json")
	var json: Variant = JSON.parse_string(written)
	check(json is Dictionary and json.main.has("fps") and json.match.map == "arena" and int(json.match.bots) == 15 and json.zones.size() > 20, "the data beside it")
	_check_private(report.text, "text")
	_check_private(written, "data")
	_clean()
	await _done()


## Nothing in it may tell whose machine it was, nor which: reports get published.
func _check_private(text: String, what: String) -> void:
	var home: String = OS.get_environment("HOME") + OS.get_environment("USERPROFILE")
	check(home.is_empty() or not text.contains(home), "no home folder in the " + what)
	check(not text.contains(ProjectSettings.globalize_path("user://")), "no path of this computer in the " + what)
	var host: PackedStringArray = []
	OS.execute("hostname", [], host)
	var names: PackedStringArray = [OS.get_environment("USER"), OS.get_environment("USERNAME"), OS.get_environment("LOGNAME"),
			OS.get_environment("HOSTNAME"), OS.get_environment("COMPUTERNAME"), home.get_file(), "".join(host).strip_edges()]
	for who: String in names:
		if who.length() < 2:
			continue
		var word: RegEx = RegEx.create_from_string("(?i)(?<![a-z0-9])\\Q%s\\E(?![a-z0-9])" % who)
		check(word.search(text) == null, "a name of the user or the computer is in the %s" % what)
	check(RegEx.create_from_string("([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}").search(text) == null, "no hardware address in the " + what)
	for model: String in [OS.get_processor_name(), RenderingServer.get_video_adapter_name(), OS.get_model_name()]:
		check(model.length() < 4 or model == "GenericDevice" or not text.contains(model), "no model of a processor or graphics card in the " + what)
	var makers: RegEx = RegEx.create_from_string("(?i)\\b(ryzen|radeon|geforce|nvidia|intel|amd|iris|threadripper|core i\\d|mesa|snapdragon|qualcomm|apple m\\d)\\b")
	check(makers.search(text) == null, "nor its maker in the " + what)


func test_clock_of_the_processor() -> void:
	var now: float = PerfHardware.read_clock()
	check(now == 0.0 or (now > 0.1 and now < 10.0), "GHz, or nothing at all: %f" % now)
	await _play(4)
	var perf: PerfRecorder = app.perf
	app.process_mode = Node.PROCESS_MODE_DISABLED
	perf.process_mode = Node.PROCESS_MODE_DISABLED
	perf.start(app.session)
	check(_report_of(perf.snapshot()).text.contains("clock while playing      not available"), "says so when the system does not tell")
	for ghz: float in [2.0, 0.0, 1.0, 3.0]:
		perf._sample_clock(ghz)
	var clock: Dictionary = perf.snapshot().clock
	check(clock.samples == 3, "what is not known does not count")
	check_near(clock.mean, 2.0, 0.001, "average")
	check_near(clock.lowest, 1.0, 0.001, "lowest")
	check_near(clock.highest, 3.0, 0.001, "highest")
	check(_report_of(perf.snapshot()).text.contains("2.00 GHz on average (lowest 1.00, highest 3.00)"), "and it is in the report")
	await _done()


func test_verdict() -> void:
	await _play(10)
	var shot: Dictionary = app.perf.snapshot()
	shot.drawn = true
	for part: String in shot.channels:
		shot.channels[part].mean = 0.0
	shot.main.median = 40.0
	shot.channels.frame.mean = 40.0
	shot.channels.tick_bots.mean = 25.0
	shot.channels.other_scripts.mean = 12.0
	shot.channels.outside.mean = 3.0
	shot.channels.gpu.mean = 6.0
	var report: PerfReport = _report_of(shot)
	check(report.limit.begins_with("the processor") and report.sink.begins_with("bot brains"), "processor: %s / %s" % [report.limit, report.sink])
	shot.channels.tick_bots.mean = 2.0
	shot.channels.outside.mean = 26.0
	shot.channels.gpu.mean = 38.0
	report = _report_of(shot)
	check(report.limit.begins_with("the graphics card") and report.sink.begins_with("the graphics card"), "graphics: %s / %s" % [report.limit, report.sink])
	shot.channels.gpu.mean = 0.0
	shot.channels.draw_cpu.worst = 1.0
	report = _report_of(shot)
	check(report.limit.begins_with("probably the graphics card"), "when it cannot be timed: %s" % report.limit)
	shot.main.median = 16.7
	shot.channels.frame.mean = 16.7
	check(_report_of(shot).limit.begins_with("the screen"), "vsync")
	check(_report_of(shot, 0.0).limit.begins_with("the screen"), "vsync where the system does not say how fast the screen is")
	check(not _report_of(shot, 60.0, "off").limit.begins_with("the screen"), "not without vsync")
	# A laptop on battery: more than half of the frames in time, the others so late that it made 42 of 60 pictures a second.
	shot.main.median = 17.3
	shot.channels.frame.mean = 23.7
	shot.channels.gpu.mean = 7.4
	shot.channels.draw.mean = 2.6
	shot.channels.tick_characters.mean = 12.5
	shot.channels.tick_bots.mean = 3.9
	shot.channels.outside.mean = 0.3
	report = _report_of(shot)
	check(report.limit.begins_with("the processor"), "late frames count, not only the usual one: %s" % report.limit)
	shot.steps = [0, 700, 200, 60, 20, 0, 0, 0, 20]
	check(_report_of(shot).text.contains("100 frames (10.0 %) ran 3 or more ticks"), "and it says that late frames made others late")
	shot.steps = [0, 900, 100]
	check(_report_of(shot).text.contains("never: no frame had to run 3 ticks"), "or that they did not")
	await _done()


func test_files_are_kept_and_pruned() -> void:
	_clean()
	await _play(6)
	var last: PerfReport
	for i: int in PerfReport.KEEP + 3:
		last = PerfReport.from_recorder(app.perf)
		last.data.made = "2026-01-%02d 10:00:00" % (i + 1)
		check(last.save(FOLDER) == OK, "saved")
	var files: PackedStringArray = PerfReport.list(FOLDER)
	check(files.size() == PerfReport.KEEP, "keeps the last ones: %d" % files.size())
	check(files[0].contains("2026-01-04") and files[-1].contains("2026-01-13"), "the oldest go: %s" % files[0])
	check(FileAccess.get_file_as_string(last.file_path) == last.text, "the whole text is in the file")
	last.save(FOLDER)
	check(PerfReport.list(FOLDER).size() == PerfReport.KEEP and FileAccess.file_exists(last.file_path), "saving again replaces it")
	_clean()
	await _done()


func test_screen_from_pause_results_and_settings() -> void:
	_clean()
	await _open_app()
	app.show_settings()
	await _frames()
	await _press_button("PERFORMANCE REPORT")
	check(app.screen == &"perf" and _button_of("COPY") == null and _is_focused("BACK"), "nothing measured yet, but a way back")
	app.do_action(&"back")
	check(app.screen == &"settings", "back to the settings")
	app.start_match()
	app.session.warmup_left = 0.001
	await _frames(10)
	app.pause()
	await _frames()
	await _press_button("PERFORMANCE REPORT")
	var screen: PerfScreen = app._menu as PerfScreen
	check(screen != null and screen.text.begins_with("NEON ARENA PERFORMANCE REPORT"), "shows the match so far")
	check(_button_of("COPY") != null and _button_of("OPEN FOLDER") != null and _is_focused("COPY"), "copy and the folder")
	check(PerfReport.list().size() == 1, "and has saved it")
	var shown: String = "\n".join(app._menu.find_children("*", "Label", true, false).map(func(node: Node) -> String: return (node as Label).text))
	check(shown.contains("fps 1 % low") and shown.contains(ProjectSettings.globalize_path("user://perf")), "says how fast and where the file is")
	await _press_button("TIMING ON SCREEN: OFF")
	check(UserSettings.perf_overlay == 1 and _button_of("TIMING ON SCREEN: NUMBERS") != null, "goes to the next level")
	app.do_action(&"back")
	check(app.screen == &"pause" and get_tree().paused, "back to the pause menu")
	app.resume()
	await _frames(4)
	check(app.find_children("*", "PerfOverlay", true, false)[0].visible, "live numbers show in the match")
	Game.end_match()
	await _frames()
	check(app.screen == &"results" and not app.perf.recording, "measuring ends with the match")
	app.do_action(&"perf")
	await _frames()
	check(PerfReport.list().size() == 1, "one file for one match")
	app.do_action(&"back")
	check(app.screen == &"results" and app.session != null, "back to the results")
	_clean()
	await _done()


func test_net_match() -> void:
	await _open_app()
	app.net_role = &"host"
	CmdArgs.extra["port"] = str(find_free_port())
	CmdArgs.extra["name"] = "Zebulon"
	app.start_match()
	await _frames(20)
	check(app.session is NetSession and app.perf.recording, "a net match is measured")
	var report: PerfReport = PerfReport.from_recorder(app.perf)
	check(report.text.contains("host, players at most: 1"), "says which side this is: %s" % report.data.match.net)
	check(report.text.contains("15 bots") and report.data.match.bots == 15, "and how many bots it runs")
	check(not report.text.contains("Zebulon"), "not what the player is called")
	for address: String in Net.get_addresses():
		check(not report.text.contains(address), "nor the address")
	app.pause()
	await _frames()
	await _press_button("PERFORMANCE REPORT")
	check(app.screen == &"perf" and not get_tree().paused, "the report opens and the match goes on")
	app.do_action(&"back")
	check(app.screen == &"pause", "back to the menu of the match")
	# The connection goes first and the session after it.
	Net.close()
	app.show_main()
	check(app.perf.snapshot().match.net.begins_with("host"), "still known when the connection is gone")
	CmdArgs.extra.erase("port")
	CmdArgs.extra.erase("name")
	_clean()
	await _done()


func test_pacing_is_that_of_the_match() -> void:
	await _play(6)
	var perf: PerfRecorder = app.perf
	var limit: int = Engine.max_fps
	Engine.max_fps = 50
	perf._sample()
	Engine.max_fps = limit
	check(perf.snapshot().max_fps == 50, "the limit during the match, not the one afterwards")
	UserSettings._unwatched = true
	Engine.max_fps = 64
	perf._sample()
	Engine.max_fps = limit
	UserSettings._unwatched = false
	check(perf.snapshot().max_fps == 50, "a moment in the background does not count")
	perf.unwatched_frames = perf.recorded_frames
	check(perf.snapshot().max_fps == 64, "most of the match does")
	check(PerfReport.from_recorder(perf).text.contains("without vsync, because a net match"), "and the report says so")
	await _done()


func test_overlay_text_and_console() -> void:
	UserSettings.developer_tools = true
	await _open_app()
	_good("perf 3")
	check(UserSettings.perf_overlay == 3, "perf 3")
	_bad("perf 4", "0 to 3")
	_good("perf 0")
	check(UserSettings.perf_overlay == 0, "perf 0")
	_good("perf_level detail 1")
	check(Perf.has(Perf.Switch.DETAIL), "a closer level by the console")
	_good("perf_level detail 0")
	check(Perf.switches == 0, "and off again")
	var sums: PackedFloat64Array = []
	sums.resize(PerfRecorder.CHANNELS)
	sums[PerfRecorder.Channel.FRAME] = 80.0
	sums[PerfRecorder.Channel.PHYSICS] = 20.0
	check(PerfOverlay.get_text(sums, 4) == "50 fps   20.0 ms\nticks 5.0", "averages, and nothing for what is not measured")
	await _done()


## The one line for a player: a process of its own, as it would be started.
func test_perf_run_ends_by_itself() -> void:
	_clean()
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--",
			"--perf-run=3", "--map=rooftops", "--max-seconds=60"], output, true)
	var said: String = "".join(output)
	check(code == 0, "ends well: %d" % code)
	check(said.contains("NEON ARENA PERFORMANCE REPORT") and said.contains("frame rate") and said.contains("full report: "), "prints the summary and the path")
	check(not said.contains("SCRIPT ERROR"), "without errors")
	var files: PackedStringArray = PerfReport.list()
	check(files.size() == 1 and files[0].ends_with("_rooftops.txt"), "one report: %s" % [files])
	if files.size() == 1:
		var text: String = FileAccess.get_file_as_string(PerfReport.FOLDER.path_join(files[0]))
		check(text.contains("a bot plays for the player") and text.contains("\nZONES") and text.contains("seed 1"), "complete")
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PerfReport.FOLDER.path_join(files[0]).trim_suffix(".txt") + ".json"))
		check(int(data.run.seed) == 1 and data.run.fingerprint.ends_with("after 192 ticks"), "the same match, as many ticks long as asked: %s" % data.run.fingerprint)
	_clean()


func _button_of(title: String) -> Button:
	for node: Node in app._menu.find_children("*", "Button", true, false):
		if (node as Button).text == title:
			return node
	return null


func _is_focused(title: String) -> bool:
	return get_viewport().gui_get_focus_owner() == _button_of(title)


func _press_button(title: String) -> void:
	var button: Button = _button_of(title)
	check(button != null, "%s on screen %s" % [title, app.screen])
	if button != null:
		button.grab_focus()
		await _tap(JOY_BUTTON_A)
