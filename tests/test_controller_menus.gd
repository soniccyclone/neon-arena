extends ControllerTestBase
## Every menu with nothing but a gamepad.

const DIRECTIONS: Array[JoyButton] = [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_LEFT]


func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func _is_shown() -> bool:
	return _focus() != null and _focus().has_focus(true)


func _find(text: String) -> Button:
	for node: Node in app._menu.find_children("*", "Button", true, false):
		if (node as Button).text == text and (node as Button).is_visible_in_tree():
			return node
	return null


## Every control of the menu on the screen that can be reached from the present focus with the D-pad, found the way a player would.
func _reach_all() -> Array[Control]:
	var reached: Array[Control] = [_focus()]
	var next: int = 0
	while next < reached.size():
		for direction: JoyButton in DIRECTIONS:
			if reached[next] is Slider and direction in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_LEFT]:
				continue # That moves the slider.
			reached[next].grab_focus()
			_button(direction, true)
			_button(direction, false)
			await get_tree().process_frame
			await get_tree().process_frame
			if not reached.has(_focus()):
				reached.append(_focus())
		next += 1
	return reached


func _check_all_reached(what: String) -> void:
	var reached: Array[Control] = await _reach_all()
	for node: Node in app._menu.find_children("*", "Control", true, false):
		var control: Control = node as Control
		if control.is_visible_in_tree() and (control is BaseButton or control is Slider):
			check(reached.has(control), "%s: the D-pad reaches %s" % [what, control.get(&"text") if control is Button else str(control.get_path())])


## Moves the focus there with the D-pad as `_reach_all` proved possible, then presses A.
func _press(text: String) -> void:
	var button: Button = _find(text)
	check(button != null, "%s is on screen %s" % [text, app.screen])
	if button != null:
		button.grab_focus()
		await _tap(JOY_BUTTON_A)


func test_focus_frame_always_shows() -> void:
	await _open_app()
	await _frames()
	check(_focus() != null and _is_shown(), "with a mouse the first button has the focus and its frame, as ever")
	_key(KEY_DOWN, true)
	_key(KEY_DOWN, false)
	await _frames()
	check(_is_shown(), "arrow keys move it")
	_mouse(Vector2(50, 0))
	await _frames()
	app.show_main()
	await _frames()
	check(_is_shown(), "shown in a fresh menu")
	_button(JOY_BUTTON_BACK, true)
	_button(JOY_BUTTON_BACK, false)
	await _frames()
	check(_is_shown(), "and with the pad")
	_mouse(Vector2(50, 0))
	await _frames()
	check(_is_shown(), "the mouse does not hide it")
	_left(0, -1)
	await _frames()
	_left(0, 0)
	await _frames()
	check(_is_shown(), "nor the stick")
	var from: Control = _focus()
	_left(0, -0.6)
	_left(0, -0.8)
	_left(0, -1)
	await _frames()
	check(_focus() != from and _is_shown(), "and moves it")
	from = _focus()
	_left(0, -0.95)
	await _frames()
	check(_focus() == from, "one step for one push")
	app.show_setup()
	await _frames()
	check(_is_shown(), "a menu opened by pad shows it from the start")
	await _done()


func test_the_pad_reaches_everything() -> void:
	UserSettings.developer_tools = true
	await _open_app()
	await _tap(JOY_BUTTON_BACK)
	await _check_all_reached("main")
	app.show_setup()
	await _frames()
	await _check_all_reached("setup")
	app.show_character_select()
	await _frames()
	await _check_all_reached("character")
	app.show_settings()
	for tab: String in SettingsMenu.TABS:
		await _frames()
		await _press(tab)
		await _check_all_reached("settings, " + tab)
	app.start_match()
	app.session.warmup_left = 0.001
	await _ticks(4)
	await _tap(JOY_BUTTON_START)
	check(app.screen == &"pause", "START pauses")
	await _check_all_reached("pause")
	app.show_perf()
	await _frames()
	await _check_all_reached("performance report")
	app.do_action(&"back")
	app.resume()
	Game.end_match()
	await _frames()
	await _tap(JOY_BUTTON_B)
	check(app.screen == &"results", "a late press of B does not leave the results")
	await get_tree().create_timer(1.0).timeout
	check(_is_shown(), "results: focus")
	await _check_all_reached("results")
	await _done()


func test_down_visits_every_row_in_order() -> void:
	await _open_app()
	await _tap(JOY_BUTTON_BACK)
	app.show_settings()
	await _frames()
	for page: int in 2:
		var menu: SettingsMenu = app._menu
		menu.show_tab(page)
		await _frames()
		var rows: Array[Node] = menu.pages[page].get_children()
		var first: Control = rows[0].get_children().filter(func(n: Node) -> bool: return n is Slider)[0]
		first.grab_focus()
		await _tap(JOY_BUTTON_DPAD_UP)
		check((_focus() as Button).text == SettingsMenu.TABS[page], "up from the first row: the open tab")
		first.grab_focus()
		for i: int in rows.size():
			check(rows[i].is_ancestor_of(_focus()), "page %d: row %d after %d presses" % [page, i, i])
			await _tap(JOY_BUTTON_DPAD_DOWN)
		check((_focus() as Button).text == "BACK", "then BACK")
	await _done()


func test_settings_by_pad() -> void:
	await _open_app()
	await _tap(JOY_BUTTON_BACK)
	await _press("SETTINGS")
	check(app.screen == &"settings" and _focus() is Slider and _is_shown(), "settings, on the first slider")
	var before: float = UserSettings.mouse_sensitivity
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	check_near(UserSettings.mouse_sensitivity, before + 0.1, 0.001, "right moves the slider a step")
	_button(JOY_BUTTON_DPAD_LEFT, true)
	await get_tree().create_timer(1.0).timeout
	_button(JOY_BUTTON_DPAD_LEFT, false)
	await _frames()
	check(UserSettings.mouse_sensitivity < before - 0.25, "held, it runs: %.1f" % UserSettings.mouse_sensitivity)
	await _press("CONTROLLER")
	var menu: SettingsMenu = app._menu
	check(menu.pages[1].is_visible_in_tree() and not menu.pages[0].visible, "the controller's page")
	for key: StringName in [&"pad_invert_y", &"pad_sprint_toggle", &"pad_vibration"]:
		var on: bool = UserSettings.get(key)
		menu._toggles[key].grab_focus()
		await _tap(JOY_BUTTON_A)
		check(UserSettings.get(key) == not on and menu._toggles[key].text == ("OFF" if on else "ON"), "A switches %s" % key)
	var sliders: Array[Node] = menu.pages[1].find_children("*", "HSlider", true, false)
	for i: int in SettingsMenu.PAD_SLIDERS.size():
		var spec: Dictionary = SettingsMenu.PAD_SLIDERS[i]
		var value: float = UserSettings.get(spec.key)
		check(value >= spec.min and value <= spec.max and is_equal_approx(sliders[i].value, value), "%s: the default is on the slider" % spec.key)
		(sliders[i] as Control).grab_focus()
		await _tap(JOY_BUTTON_DPAD_RIGHT)
		check_near(UserSettings.get(spec.key), value + spec.step, 0.0001, "%s up a step" % spec.key)
	await _press("CONTROLS")
	var list: ControlsPage = menu.pages[2]
	check(list.get_shown("JUMP") == "A" and list.get_shown("MOVE LEFT") == "LEFT STICK" and list.get_shown("FIRE") == "RT", "the list names buttons")
	_key(KEY_SHIFT, true)
	_key(KEY_SHIFT, false)
	await _frames()
	check(list.get_shown("JUMP") == "SPACE" and list.get_shown("MOVE LEFT") == "A" and list.get_shown("FIRE") == "LEFT MOUSE", "or keys")
	for row: Array in ControlsPage.ROWS:
		check(not list.get_shown(row[0]).is_empty(), "%s has a key" % row[0])
	await _tap(JOY_BUTTON_B)
	check(app.screen == &"main", "B goes back")
	await _done()


func test_menus_fit_the_screen() -> void:
	await _open_app()
	app.show_settings()
	for i: int in SettingsMenu.TABS.size():
		(app._menu as SettingsMenu).show_tab(i)
		await _frames(3)
		var height: float = (app._menu as MenuScreen).body.get_combined_minimum_size().y
		check(height <= 700.0, "%s fits 720 rows: %.0f" % [SettingsMenu.TABS[i], height])
	await _done()


func test_back_and_start() -> void:
	await _open_app()
	await _tap(JOY_BUTTON_B)
	check(app.screen == &"main", "nothing behind the main menu")
	await _press("PLAY")
	await _tap(JOY_BUTTON_START)
	check(app.screen == &"setup", "START is only for pausing")
	await _press("CHOOSE CHARACTER")
	await _tap(JOY_BUTTON_B)
	check(app.screen == &"setup", "B from the characters to the setup")
	app.start_match()
	app.session.warmup_left = 0.001
	await _ticks(4)
	await _tap(JOY_BUTTON_B)
	await _ticks(3)
	check(app.screen == &"match" and app.session.player.crouching, "B in the match crouches")
	await _tap(JOY_BUTTON_START)
	check(app.screen == &"pause", "START pauses")
	await _tap(JOY_BUTTON_START)
	check(app.screen == &"match", "and goes on")
	await _tap(JOY_BUTTON_START)
	await _press("SETTINGS")
	await _tap(JOY_BUTTON_B)
	check(app.screen == &"pause", "B from the settings to the pause menu")
	var crouched: bool = app.session.player.crouching
	await _tap(JOY_BUTTON_B)
	await _ticks(3)
	check(app.screen == &"match" and app.session.player.crouching == crouched, "and on into the match, without crouching")
	await _tap(JOY_BUTTON_START)
	await _press("RESUME")
	await _ticks(3)
	check(app.screen == &"match" and app.session.player.velocity.y <= 0.0 and app.session.player.is_on_floor(), "A on RESUME does not jump")
	await _done()
