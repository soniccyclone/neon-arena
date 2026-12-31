extends ControllerTestBase
## The tour that switches off one thing at a time: its plan, its sums, one of its own, how it ends early, and where there is none.


func test_plan_and_words() -> void:
	if not Perf.is_available():
		check(true, "this build can not")
		return
	var tour: PerfTour = PerfTour.new(app, "long,6s,hud,sky,audio,bots")
	check(tour.rounds == PerfTour.LONG_ROUNDS and tour.stretch_sec == 6.0, "long, and as long as said")
	check(tour.get_plan() == PackedStringArray(["everything", "hud", "sky", "audio", "everything", "bots", "everything"]), "everything in between: %s" % [tour.get_plan()])
	check(tour.get_announcement().contains("28 stretches") and tour.get_announcement().contains("minutes"), "says how long first: %s" % tour.get_announcement())
	tour.free()
	check(PerfTour.get_error("hud,native_bots").is_empty() and PerfTour.get_error("hat").contains("knows no hat"), "names")


## Known numbers: 10 ms a frame with everything, a machine that gets slower by 1 ms, and 3 ms for the HUD.
func test_sums_and_noise() -> void:
	var tour: PerfTour = PerfTour.new(app, "hud,sky")
	var same: PackedStringArray = ["a", "b"]
	for number: int in 2:
		var base: float = 10.0 + number
		tour._stretches.append([number, "everything", [base, base, 1.0, 0.0, 100.0], same])
		tour._stretches.append([number, "hud", [base - 3.0, base - 3.0, 1.0, 0.0, 60.0], same])
		tour._stretches.append([number, "sky", [base - 0.1, base - 0.1, 1.0, 0.0, 99.0], PackedStringArray(["a", "c"])])
		tour._stretches.append([number, "everything", [base, base, 1.0, 0.0, 100.0], same])
	tour._sum_up()
	tour._write()
	check(tour.data["items"][0].name == "hud", "the dearest first")
	check_near(tour.data["items"][0].saves.frame, 3.0, 0.001, "saves")
	check_near(tour.data["items"][0].saves.draw_calls, 40.0, 0.001, "draw calls")
	check(tour.data["items"][0].same_match and not tour.data["items"][1].same_match, "knows which one changes the match")
	check(tour.data["items"][1].noise.frame > 0.1, "0.1 ms is lost in the noise: %.2f" % tour.data["items"][1].noise.frame)
	check(tour.text.contains("(0.10)") and tour.text.contains("CHANGES THE MATCH"), "and says both: %s" % tour.text)
	tour.free()


func test_a_short_tour() -> void:
	if not Perf.is_available():
		check(true, "this build can not")
		return
	await _open_app()
	var tour: PerfTour = PerfTour.new(app, "1s,hud")
	tour.rounds = 1
	app.perf_tour = tour
	app.add_child(tour)
	await tour.run()
	app.perf_tour = null
	check(not tour.cancelled and tour._stretches.size() == 3, "three stretches: %d" % tour._stretches.size())
	check(tour.data.get("repeats", false) and tour.data["items"][0].same_match, "the same match each time, with and without the HUD")
	check(tour.data.everything.frame > 0.0 and tour.data.everything.tick > 0.0, "measured: %s" % tour.data.everything)
	check(FileAccess.file_exists(tour.file_path) and not PerfReport.list().has(tour.file_path.get_file()), "saved, and no report by its name")
	for private: String in [OS.get_environment("USER"), OS.get_environment("HOME"), OS.get_environment("HOSTNAME")]:
		check(private.length() < 3 or not tour.text.contains(private), "nothing personal")
	check(Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 64 and not CmdArgs.autotest, "all as it was")
	check(Fx.visible and Fx.is_processing(), "the effects too")
	PerfReport.remove(tour.file_path)
	tour.queue_free()
	await _done()


func test_everything_comes_back() -> void:
	if not Perf.is_available():
		check(true, "this build can not")
		return
	await _open_app()
	app.start_match()
	app.session.warmup_left = 0.001
	await _frames(4)
	var scale: float = app.get_window().scaling_3d_scale
	for item: String in PerfTourItems.LIST:
		var parts: PerfTourItems = PerfTourItems.new(app)
		parts.take_out(item)
		await _frames(2)
		parts.keep_out()
		parts.put_back()
	check(Fx.visible and Fx.is_processing() and Fx.sounds.process_mode == Node.PROCESS_MODE_INHERIT, "effects and sounds")
	check(app.get_window().scaling_3d_scale == scale, "pixels")
	check(Fx.get_children().all(func(n: Node) -> bool: return n.process_mode != Node.PROCESS_MODE_DISABLED), "all their parts")
	var was: bool = PerfSwitches.is_on("native_bots")
	var one: PerfTourItems = PerfTourItems.new(app)
	one.take_out("native_bots")
	check(PerfSwitches.is_on("native_bots") != was, "a speed switch, over")
	one.put_back()
	check(PerfSwitches.is_on("native_bots") == was, "and back")
	await _done()


func test_ends_early_and_by_the_console() -> void:
	if not Perf.is_available():
		check(true, "this build can not")
		return
	UserSettings.developer_tools = true
	await _open_app()
	_bad("perf_tour hat", "knows no hat")
	check(_good("perf_tour list").contains("shadows"), "lists")
	_good("perf_tour hud 1s")
	await _frames(3)
	check(app.perf_tour != null and app.session != null, "it runs")
	_bad("perf_tour", "a tour is running")
	app.do_action(&"back")
	await _frames(4)
	check(app.perf_tour == null and app.screen == &"main" and not get_tree().paused, "Esc ends it: %s" % app.screen)
	check(Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 64, "at the usual speed")
	await _done()


func test_not_in_a_net_match() -> void:
	if not Perf.is_available():
		check(true, "this build can not")
		return
	await _open_app()
	app.net_role = &"host"
	CmdArgs.extra["port"] = "47391"
	app.start_match()
	await _frames(2)
	check(Net.is_active() and app.start_perf_tour("").contains("not in a net match"), "refused")
	check(app.perf_tour == null and app.session is NetSession, "and the match goes on")
	Net.close()
	app.show_main()
	CmdArgs.extra.erase("port")
	await _done()
