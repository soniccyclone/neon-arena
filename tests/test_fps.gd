extends ControllerTestBase
## The FPS counter in the top left corner: its setting, what it shows, where, and next to the live numbers.

const PATH: String = "user://test_fps_settings.cfg"


func _overlay() -> PerfOverlay:
	return app.find_children("*", "PerfOverlay", true, false)[0]


func _counter() -> Label:
	return _overlay().get_node("FpsCounter")


func _live() -> Label:
	return _overlay().get_node("LiveNumbers")


func _shown(label: Label) -> bool:
	return _overlay().visible and label.visible


## A match that has run for longer than the half second after which there is a number.
func _play(seconds_run: float = 0.8) -> void:
	await _open_app()
	app.start_match()
	app.session.warmup_left = 0.001
	await _wait(seconds_run)


func _wait(sec: float) -> void:
	var until: int = Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	await _frames()


func _has_counter_shape(text: String) -> bool:
	return RegEx.create_from_string("^\\d+ fps   1% low \\d+$").search(text) != null


func test_off_by_default_and_remembered() -> void:
	var fresh: Node = (load("res://game/match/user_settings.gd") as GDScript).new()
	check(fresh.fps_counter == false, "off unless switched on")
	fresh.free()
	var path: String = UserSettings.path
	var was: bool = UserSettings.fps_counter
	UserSettings.path = PATH
	UserSettings.set_value(&"fps_counter", true)
	UserSettings.save_settings()
	UserSettings.fps_counter = false
	UserSettings.load_settings()
	check(UserSettings.fps_counter, "on is remembered")
	UserSettings.set_value(&"fps_counter", false)
	UserSettings.save_settings()
	UserSettings.fps_counter = true
	UserSettings.load_settings()
	check(not UserSettings.fps_counter, "and so is off")
	DirAccess.remove_absolute(PATH)
	UserSettings.path = path
	UserSettings.fps_counter = was


func test_window_and_low() -> void:
	var window: FpsWindow = FpsWindow.new()
	check(window.get_low_fps() == 0.0, "nothing yet")
	for i: int in 198:
		window.add(10.0)
	window.add(40.0)
	window.add(60.0)
	check_near(window.get_low_fps(), 20.0, 0.001, "the mean of the slowest 1 %, here two frames")
	for i: int in 500:
		window.add(10.0)
	check_near(window.get_low_fps(), 100.0, 0.001, "a hitch leaves after 5 s")
	check(window.count == 500, "5 s are held: %d" % window.count)
	for i: int in FpsWindow.CAPACITY + 100:
		window.add(0.1)
	check(window.count == FpsWindow.CAPACITY, "no more than there is room for")
	check_near(window.get_low_fps(), 10000.0, 1.0, "right across the end of the ring")


func test_text_changes_twice_a_second() -> void:
	var overlay: PerfOverlay = PerfOverlay.new(PerfRecorder.new())
	add_child(overlay)
	overlay.set_process(false)
	var label: Label = overlay.get_node("FpsCounter")
	for i: int in 49:
		overlay.count_frame(10.0)
	check(label.text.is_empty(), "nothing is written before half a second")
	overlay.count_frame(10.0)
	check(label.text == "100 fps   1% low 100", "then both: %s" % label.text)
	for i: int in 20:
		overlay.count_frame(25.0)
	check(label.text == "40 fps   1% low 40", "the last half second, and the slow ones: %s" % label.text)
	check(label.mouse_filter == Control.MOUSE_FILTER_IGNORE, "takes no clicks")
	overlay._recorder.free()
	overlay.free()


func test_shows_in_a_match_and_goes() -> void:
	UserSettings.fps_counter = false
	UserSettings.perf_overlay = false
	await _play(0.1)
	check(not _overlay().visible, "off: nothing")
	UserSettings.set_value(&"fps_counter", true)
	await _wait(0.8)
	check(_shown(_counter()) and not _live().visible, "on: the counter alone")
	check(_has_counter_shape(_counter().text), "frame rate and 1 %% low: %s" % _counter().text)
	check(_counter().get_global_rect().position == PerfOverlay.COUNTER_PLACE, "in the top left corner")
	app.pause()
	await _frames()
	var paused: String = _counter().text
	await _wait(0.7)
	check(_counter().text == paused, "a paused game is not counted")
	app.resume()
	UserSettings.set_value(&"fps_counter", false)
	await _frames()
	check(not _overlay().visible and HudStyle.corner_taken == 0.0, "off again: gone")
	UserSettings.set_value(&"fps_counter", true)
	await _frames()
	app.show_main()
	await _frames()
	check(not _overlay().visible, "not in the menus")
	await _done()


func test_with_and_without_live_numbers() -> void:
	UserSettings.fps_counter = false
	UserSettings.perf_overlay = true
	await _play()
	check(_shown(_live()) and not _counter().visible, "live numbers alone")
	check(_live().position == PerfOverlay.PLACE and _live().text.contains(" fps "), "where and as they were: %s" % _live().text)
	UserSettings.set_value(&"fps_counter", true)
	await _wait(0.8)
	check(_shown(_counter()) and _shown(_live()), "both")
	check(_live().text.begins_with("frame ") and not _live().text.contains("fps"), "one frame rate only: %s" % _live().text)
	var counter: Rect2 = _counter().get_global_rect()
	check(_live().get_global_rect().position.y >= counter.end.y and _live().position.x == counter.position.x, "the lines under it")
	await _done()


## Nothing of the HUD is where the counter is, at the smallest layout there is (1280x720; larger windows stretch or widen it).
func test_clear_of_the_hud() -> void:
	UserSettings.fps_counter = true
	UserSettings.perf_overlay = false
	await _play()
	_counter().text = PerfOverlay.get_counter_text(9999, 9999)
	await _frames()
	var box: Rect2 = _counter().get_global_rect().grow(4.0)
	var view: Vector2 = Vector2(1280, 720)
	check(box.end.x < view.x * 0.5 - SandboxNotice.MAX_WIDTH * 0.5, "left of the notes of a recipe: %s" % box)
	check(box.end.y < 58.0, "over the scoreboard, which starts at 58: %s" % box)
	check(box.end.x < view.x * 0.5 - ScoreBar.MIDDLE * 0.5 - ScoreBar.SIDE - 4.0, "left of the score")
	await _done()


func test_by_the_settings_row() -> void:
	UserSettings.fps_counter = false
	await _open_app()
	app.show_settings()
	await _frames()
	var menu: SettingsMenu = app._menu
	var row: Button = menu._toggles[&"fps_counter"]
	check(menu.pages[0].is_ancestor_of(row) and row.is_visible_in_tree() and row.text == "OFF", "on the first page, off")
	row.grab_focus()
	await _tap(JOY_BUTTON_A)
	check(UserSettings.fps_counter and row.text == "ON", "a pad switches it on")
	row.button_pressed = false
	check(not UserSettings.fps_counter and row.text == "OFF", "a click off")
	app.start_match()
	app.session.warmup_left = 0.001
	await _frames(4)
	app.pause()
	app.do_action(&"settings")
	await _frames()
	row = (app._menu as SettingsMenu)._toggles[&"fps_counter"]
	row.grab_focus()
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await _frames()
	check(app.screen == &"pause_settings" and UserSettings.fps_counter, "and the keyboard, from the pause menu")
	app.do_action(&"back")
	app.resume()
	await _wait(0.8)
	check(_has_counter_shape(_counter().text) and _shown(_counter()), "shows in the match: %s" % _counter().text)
	await _done()


func test_command_line_and_console() -> void:
	UserSettings.fps_counter = false
	UserSettings.perf_overlay = false
	CmdArgs.extra["fps"] = ""
	await _play()
	check(_shown(_counter()) and _has_counter_shape(_counter().text), "--fps: %s" % _counter().text)
	CmdArgs.extra.erase("fps")
	await _frames()
	check(not _overlay().visible, "only for that run")
	UserSettings.set_value(&"developer_tools", true)
	_good("fps 1")
	check(UserSettings.fps_counter, "fps 1")
	_good("fps 0")
	check(not UserSettings.fps_counter, "fps 0")
	await _done()


func test_sandbox_and_net_match() -> void:
	UserSettings.fps_counter = true
	UserSettings.perf_overlay = false
	await _open()
	await _wait(0.8)
	check(_shown(_counter()) and _has_counter_shape(_counter().text), "in the sandbox: %s" % _counter().text)
	app.net_role = &"host"
	CmdArgs.extra["port"] = str(find_free_port())
	app.start_match()
	await _wait(0.8)
	check(app.session is NetSession and _shown(_counter()) and _has_counter_shape(_counter().text), "in a net match: %s" % _counter().text)
	var line: Label = (app.session as NetSession)._address_line
	check(line.position.y >= _counter().get_global_rect().end.y, "the host's address is under it: %s" % line.position)
	UserSettings.set_value(&"perf_overlay", true)
	await _wait(0.5)
	await _ticks(2)
	check(line.position.y >= _live().get_global_rect().end.y, "and under the live numbers: %s" % line.position)
	UserSettings.set_value(&"fps_counter", false)
	await _ticks(3)
	check(line.position.y == NetSession.ADDRESS_PLACE.y, "back up without the counter")
	Net.close()
	app.show_main()
	CmdArgs.extra.erase("port")
	await _done()
