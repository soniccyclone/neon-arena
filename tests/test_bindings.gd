extends ControllerTestBase
## Rebinding: the input map, what is saved, the CONTROLS page with its questions, and the texts that name keys.

const KEYS: int = Bindings.KEYS
const PAD: int = Bindings.PAD
const RANGE: Dictionary = {"player": {"at": "lane_0", "yaw": 0, "weapons": ["smg", "pistol", "katana"], "hold": "smg"},
		"cheats": {"infinite_stamina": true}}
## As the game has always come.
const KEY_DEFAULTS: Dictionary[StringName, String] = {&"move_forward": "W", &"move_left": "A", &"move_back": "S", &"move_right": "D",
		&"jump": "SPACE", &"sprint": "SHIFT", &"crouch_toggle": "C", &"crouch": "CTRL", &"dodge": "V", &"fire": "LEFT MOUSE",
		&"aim": "RIGHT MOUSE", &"reload": "R", &"use": "E", &"last_weapon": "Q", &"weapon_next": "WHEEL DOWN", &"weapon_prev": "WHEEL UP",
		&"slot_1": "1", &"slot_2": "2", &"slot_3": "3", &"scoreboard": "TAB", &"toggle_third_person": "P", &"dev_console": "`",
		&"dev_menu": "G", &"pause": "ESCAPE"}


func setup() -> void:
	await super()
	UserSettings.set_value(&"key_bindings", {})
	UserSettings.set_value(&"pad_bindings", {})


func _bind(device: int, changes: Dictionary) -> void:
	var key: StringName = &"key_bindings" if device == KEYS else &"pad_bindings"
	UserSettings.set_value(key, Bindings.with_changes(device, UserSettings.get(key), changes))


func _code(key: Key) -> String:
	return "key:%d" % key


func _tap_key(code: Key) -> void:
	_key(code, true)
	await _frames()
	_key(code, false)
	await _frames()


func _tap_mouse(index: MouseButton) -> void:
	for down: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = index
		event.pressed = down
		event.position = Vector2(5, 5)
		Input.parse_input_event(event)
		await _frames()


func _pull(axis: JoyAxis) -> void:
	_axis(axis, 0.9)
	await _frames()
	_axis(axis, 0.0)
	await _frames()


## The whole input map, order included.
func _get_map() -> Dictionary:
	var map: Dictionary = {}
	for action: StringName in InputMap.get_actions():
		map[action] = InputMap.action_get_events(action).map(func(e: InputEvent) -> String: return "%s dev %d" % [var_to_str(e.as_text()) + e.to_string(), e.device])
	return map


func _open_page() -> ControlsPage:
	if app == null:
		await _open_app()
	app.show_settings()
	(app._menu as SettingsMenu).show_tab(2)
	await _frames()
	return (app._menu as SettingsMenu).pages[2]


## Presses the cell of an action as a player would.
func _pick(page: ControlsPage, device: int, action: StringName) -> void:
	(page.cells[device][action] as Button).grab_focus()
	await _tap_key(KEY_ENTER)
	check(Bindings.capturing, "waits for %s" % action)


func _answer(button: Button) -> void:
	check(button.is_visible_in_tree(), "%s is offered" % button.text)
	button.grab_focus()
	await _tap_key(KEY_ENTER)


# --- The input map ------------------------------------------------------------------------------

func test_nothing_moves_without_saved_bindings() -> void:
	var before: Dictionary = _get_map()
	check(not Bindings.apply({}, {}), "nothing to do")
	UserSettings.set_value(&"key_bindings", {})
	check(_get_map() == before, "the same map")
	for action: StringName in Bindings.ACTIONS[KEYS]:
		var project: Array = ProjectSettings.get_setting("input/" + action).events
		check(project.size() == 1 and InputMap.action_get_events(action)[0].is_match(project[0]), "%s is that of project.godot" % action)
	for action: StringName in KEY_DEFAULTS:
		check(InputDevice.get_key_name(action) == KEY_DEFAULTS[action], "%s: %s" % [action, InputDevice.get_key_name(action)])
	for action: StringName in PadLayout.TRIGGERS:
		check(Bindings.triggers[PadLayout.TRIGGERS[action]] == action, "%s on its trigger" % action)
	_bind(KEYS, {&"jump": _code(KEY_F), &"dodge": "mouse:8"})
	_bind(PAD, {&"jump": "button:3", &"last_weapon": "button:0"})
	check(_get_map() != before, "changed")
	UserSettings.set_value(&"key_bindings", {})
	UserSettings.set_value(&"pad_bindings", {})
	var after: Dictionary = _get_map()
	for action: StringName in before:
		check(after[action] == before[action], "%s is back: %s, was %s" % [action, after[action], before[action]])
	await _done()


func test_restart_brings_them_back() -> void:
	var path: String = UserSettings.path
	UserSettings.path = "user://test_bindings.cfg"
	_bind(KEYS, {&"jump": _code(KEY_F), &"fire": "", &"weapon_next": "mouse:9"})
	_bind(PAD, {&"fire": "button:10", &"pad_next_weapon": "axis:5"})
	UserSettings.set_value(&"pad_southpaw", true)
	var map: Dictionary = _get_map()
	UserSettings.save_settings()
	UserSettings.set_value(&"key_bindings", {})
	UserSettings.set_value(&"pad_bindings", {})
	UserSettings.pad_southpaw = false
	check(_get_map() != map, "gone")
	UserSettings.load_settings()
	UserSettings.changed.emit()
	check(_get_map() == map and UserSettings.pad_southpaw, "the same map as before the restart")
	check(Bindings.triggers.get(JOY_AXIS_TRIGGER_RIGHT) == &"pad_next_weapon", "and trigger")
	# A file of an older version has none of it.
	var file: ConfigFile = ConfigFile.new()
	file.set_value(UserSettings.SECTION, "fov", 70.0)
	file.save(UserSettings.path)
	UserSettings.set_value(&"key_bindings", {})
	UserSettings.set_value(&"pad_bindings", {})
	UserSettings.load_settings()
	UserSettings.changed.emit()
	check(UserSettings.fov == 70.0 and InputDevice.get_key_name(&"jump") == "SPACE", "an old file loads, with the defaults")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(UserSettings.path))
	UserSettings.path = path
	await _done()


func test_nonsense_in_the_file_falls_back() -> void:
	UserSettings.set_value(&"key_bindings", {"no_such_action": _code(KEY_F), "jump": "banana", "dodge": 7, "reload": "button:1", "use": _code(KEY_ESCAPE),
			"sprint": "mouse:4", "dev_console": _code(KEY_ENTER), "aim": "mouse:77", "last_weapon": _code(KEY_F)})
	UserSettings.set_value(&"pad_bindings", {"fire": _code(KEY_F), "jump": "button:6", "aim": "axis:0"})
	for action: StringName in [&"jump", &"dodge", &"reload", &"use", &"sprint", &"dev_console", &"aim"]:
		check(Bindings.get_bound(KEYS, action) == Bindings.get_default(KEYS, action), "%s has its default" % action)
	check(InputDevice.get_key_name(&"last_weapon") == "F", "what is right counts")
	for action: StringName in [&"fire", &"jump", &"aim"]:
		check(Bindings.get_bound(PAD, action) == Bindings.get_default(PAD, action), "pad: %s has its default" % action)
	await _done()


# --- Playing ------------------------------------------------------------------------------------

func test_new_keys_act_on_the_tick_and_old_ones_do_not() -> void:
	_bind(KEYS, {&"jump": _code(KEY_F), &"dodge": "mouse:8", &"fire": _code(KEY_K), &"crouch": "mouse:9", &"last_weapon": "mouse:4", &"weapon_prev": _code(KEY_Q)})
	await _open(RANGE)
	var me: Character = app.session.player
	await _ticks(10)
	_key(KEY_SPACE, true)
	await _ticks(2)
	check(me.is_on_floor(), "Space does nothing")
	_key(KEY_SPACE, false)
	_key(KEY_F, true)
	await _ticks(2)
	check(not me.is_on_floor() and me.velocity.y > 5.0, "F jumps at once")
	_key(KEY_F, false)
	await _tap_mouse(MOUSE_BUTTON_XBUTTON1)
	check(me.dodging, "a side button of the mouse dodges")
	await _ticks(100)
	var rounds: int = me.weapons.current.magazine
	_key(KEY_K, true)
	await _ticks(20)
	_key(KEY_K, false)
	check(me.weapons.current.magazine < rounds - 1, "K fires, and goes on while held")
	await _tap_mouse(MOUSE_BUTTON_WHEEL_UP)
	await _ticks(40)
	check(not app.session.controller.selector.is_open, "the wheel no longer opens the selector")
	await _tap_key(KEY_Q)
	check(app.session.controller.selector.is_open, "Q does")
	await _done()


func test_the_pad_can_be_rearranged() -> void:
	_bind(PAD, {&"fire": "button:0", &"jump": "axis:5", &"pad_sprint": "axis:4", &"aim": "button:7", &"pad_slot_3": "button:8", &"toggle_third_person": "button:12"})
	await _open(RANGE)
	var me: Character = app.session.player
	var rig: PlayerController = app.session.controller
	await _ticks(10)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	await _ticks(2)
	check(not me.is_on_floor(), "RT jumps")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _ticks(70)
	var rounds: int = me.weapons.current.magazine
	_button(JOY_BUTTON_A, true)
	await _ticks(20)
	_button(JOY_BUTTON_A, false)
	check(me.weapons.current.magazine < rounds - 1 and me.is_on_floor(), "A fires and does not jump")
	_left(0, 1)
	await _ticks(3)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.9)
	await _ticks(3)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check(me.intent.sprint, "LT sprints: what only a pad has works on a trigger too")
	_left(0, 0)
	await _ticks(60)
	_button(JOY_BUTTON_LEFT_STICK, true)
	await _ticks(3)
	check(me.intent.aim, "L3 aims while held")
	_button(JOY_BUTTON_LEFT_STICK, false)
	await _ticks(3)
	check(not me.intent.aim, "and no longer")
	await _tap(JOY_BUTTON_RIGHT_STICK)
	await _ticks(5)
	check(me.weapons.current.def.id == &"katana", "R3 draws the blade")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	check(rig.third_person, "third person from the pad")
	await _done()


func test_southpaw_swaps_the_sticks() -> void:
	await _open(RANGE)
	var me: Character = app.session.player
	var rig: PlayerController = app.session.controller
	await _ticks(10)
	UserSettings.set_value(&"pad_southpaw", true)
	_right(0, 1)
	await _ticks(20)
	check(me.velocity.z < -2.0 and rig.get_view() == Vector2.ZERO, "the right stick walks")
	_right(0, 0)
	_left(1, 0)
	await _ticks(20)
	check(rig.get_view().x < -0.1 and absf(me.intent.move.x) < 0.01, "the left one looks")
	await _done()


func test_reload_and_take_stay_together_or_part() -> void:
	var recipe: Dictionary = RANGE.duplicate(true)
	recipe.pickups = [{"weapon": "sniper", "at": [0, 0, 0.6]}]
	_bind(PAD, {&"pad_use_or_reload": "button:12"})
	await _open(recipe)
	var me: Character = app.session.player
	var rig: PlayerController = app.session.controller
	await _ticks(10)
	me.weapons.current.magazine = 10
	if WeaponPickup.find_usable(me) == null:
		check(false, "the rifle is in reach")
	await _tap(JOY_BUTTON_X)
	await _ticks(5)
	check(me.weapons.get_weapon(&"sniper") == null and not me.weapons.is_reloading(), "X does nothing now")
	check(rig.hud.use_prompt._key == "D-PAD DOWN", "the prompt names the new button: %s" % rig.hud.use_prompt._key)
	check(rig.hud.use_prompt.get_key_width() > 60.0, "in a box wide enough")
	_bind(PAD, {&"use": "button:3", &"last_weapon": ""})
	check(rig.hud.use_prompt._key == "Y", "a button of its own goes first, at once: %s" % rig.hud.use_prompt._key)
	_bind(PAD, {&"use": ""})
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _ticks(5)
	check(me.weapons.get_weapon(&"sniper") != null, "it takes with a prompt")
	me.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -20)))
	await _ticks(60)
	me.weapons.current.magazine = 1
	await _tap(JOY_BUTTON_DPAD_DOWN)
	check(me.weapons.is_reloading(), "and reloads without one")
	# Apart: X reloads, Y takes.
	_bind(PAD, {&"pad_use_or_reload": "", &"reload": "button:2", &"use": "button:3"})
	check(PadLayout.get_label(&"reload") == "X" and PadLayout.get_label(&"use") == "Y", "two buttons")
	me.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -20)))
	await _ticks(60)
	me.weapons.current.magazine = 1
	await _tap(JOY_BUTTON_Y)
	check(not me.weapons.is_reloading(), "Y does not reload")
	await _tap(JOY_BUTTON_X)
	check(me.weapons.is_reloading(), "X does")
	await _done()


# --- The page -----------------------------------------------------------------------------------

func test_page_fits_and_names_everything() -> void:
	var page: ControlsPage = await _open_page()
	var body: Vector2 = (app._menu as MenuScreen).body.get_combined_minimum_size()
	check(body.x <= 1240.0 and body.y <= 700.0, "fits 1280x720: %s" % body)
	for label: Label in page.find_children("*", "Label", true, false):
		if label != page.message:
			check(label.get_minimum_size().x <= label.custom_minimum_size.x + 0.5, "\"%s\" has room: %.0f" % [label.text, label.get_minimum_size().x])
	check(HudStyle.text_width(ControlsPage.HINT, 14) < 1150.0, "the hint: %.0f" % HudStyle.text_width(ControlsPage.HINT, 14))
	for text: String in ["RIGHT MOUSE", "MIDDLE MOUSE", "D-PAD RIGHT", "BACKSPACE", "WHEEL RIGHT"]:
		check(HudStyle.text_width(text, ControlsPage.FONT_SIZE) <= ControlsPage.CELL_WIDTH - 6.0, "%s has room" % text)
	for device: int in 2:
		for action: StringName in Bindings.ACTIONS[device]:
			check(page.cells[device].has(action) and not page.get_title(device, action).is_empty(), "%s can be changed" % action)
	check((page.cells[PAD][&"reload"] as Button).text == "(X)" and (page.cells[PAD][&"pad_use_or_reload"] as Button).text == "X", "reload on the shared button")
	check((page.cells[KEYS][&"weapon_prev"] as Button).text == "WHEEL UP", "the wheel")
	await _done()


func test_press_a_new_key() -> void:
	var page: ControlsPage = await _open_page()
	await _pick(page, KEYS, &"jump")
	_key(KEY_F, true)
	await _frames()
	check(InputDevice.get_key_name(&"jump") == "SPACE", "counts when it is let go")
	_key(KEY_F, false)
	await _frames()
	check(not Bindings.capturing and InputDevice.get_key_name(&"jump") == "F" and page.cells[KEYS][&"jump"].text == "F", "F")
	check(UserSettings.key_bindings == {"jump": _code(KEY_F)}, "only the change is saved: %s" % UserSettings.key_bindings)
	await _pick(page, KEYS, &"use")
	await _tap_mouse(MOUSE_BUTTON_XBUTTON2)
	check(InputDevice.get_key_name(&"use") == "MOUSE 5", "a mouse button")
	await _pick(page, KEYS, &"sprint")
	await _tap_mouse(MOUSE_BUTTON_WHEEL_LEFT)
	check(Bindings.capturing and page.message.text.contains("CANNOT BE HELD"), "sprint not on the wheel: %s" % page.message.text)
	await _tap_key(KEY_SHIFT)
	check(not Bindings.capturing and InputDevice.get_key_name(&"sprint") == "SHIFT" and not Input.is_action_pressed(&"sprint"), "its own key again")
	await _pick(page, PAD, &"scoreboard")
	await _tap(JOY_BUTTON_RIGHT_STICK)
	check(PadLayout.get_label(&"scoreboard") == "R3", "a stick click")
	await _pick(page, PAD, &"scoreboard")
	await _tap(JOY_BUTTON_BACK)
	check(UserSettings.pad_bindings.is_empty(), "back to the default leaves nothing to save")
	await _done()


func test_fixed_keys_are_refused() -> void:
	UserSettings.developer_tools = true
	var page: ControlsPage = await _open_page()
	var before: Dictionary = _get_map()
	await _pick(page, KEYS, &"jump")
	await _tap_key(KEY_ESCAPE)
	check(not Bindings.capturing and app.screen == &"settings", "Escape cancels, and stays on the page")
	await _pick(page, KEYS, &"jump")
	await _tap_key(KEY_F11)
	check(Bindings.capturing and page.message.text.contains("F11") and not UserSettings.fullscreen, "F11 is refused: %s" % page.message.text)
	await _tap(JOY_BUTTON_START)
	check(not Bindings.capturing and app.screen == &"settings", "Start cancels")
	await _pick(page, PAD, &"jump")
	await _tap(JOY_BUTTON_START)
	check(not Bindings.capturing and app.screen == &"settings", "Start cancels for the pad too")
	for key: Key in [KEY_ENTER, KEY_SPACE, KEY_UP, KEY_TAB]:
		await _pick(page, KEYS, &"dev_console")
		await _tap_key(key)
		check(Bindings.capturing and page.message.text.contains("WORKS THE MENUS"), "the console not on %s" % OS.get_keycode_string(key))
		page.stop()
	check(not Bindings.why_not(&"dev_menu", "mouse:1").is_empty() and Bindings.why_not(&"dev_menu", "mouse:8").is_empty(), "nor on the left mouse button")
	check(not Bindings.ACTIONS[KEYS].has(&"pause") and not Bindings.ACTIONS[PAD].has(&"pause"), "pause is not to be had")
	await _pick(page, KEYS, &"jump")
	await _tap_key(KEY_QUOTELEFT)
	check(not app.dev_ui.is_open() and page.is_asking(), "the console stays shut while a key is awaited")
	page.stop()
	check(_get_map() == before, "nothing changed")
	await _done()


func test_a_taken_key_asks() -> void:
	var page: ControlsPage = await _open_page()
	var before: Dictionary = _get_map()
	await _pick(page, KEYS, &"jump")
	await _tap_key(KEY_V)
	check(page.is_asking() and page.message.text.contains("DODGE ROLL") and _get_map() == before, "asks first: %s" % page.message.text)
	await _answer(page.cancel)
	check(not page.is_asking() and _get_map() == before, "cancel leaves all as it was")
	await _pick(page, KEYS, &"jump")
	await _tap_key(KEY_V)
	await _tap(JOY_BUTTON_B)
	check(not page.is_asking() and _get_map() == before and app.screen == &"settings", "B is cancel")
	await _pick(page, KEYS, &"jump")
	await _tap_key(KEY_V)
	await _answer(page.swap)
	check(InputDevice.get_key_name(&"jump") == "V" and InputDevice.get_key_name(&"dodge") == "SPACE", "swapped")
	await _pick(page, KEYS, &"jump")
	await _tap_key(KEY_R)
	await _answer(page.replace)
	check(InputDevice.get_key_name(&"jump") == "R" and InputDevice.get_key_name(&"reload").is_empty(), "replaced")
	check(page.message.text.contains("RELOAD: NONE") and page.cells[KEYS][&"reload"].text == "NONE", "and says who has none now: %s" % page.message.text)
	check(InputDevice.get_prompt(&"reload") == "NONE", "a prompt too")
	await _pick(page, KEYS, &"weapon_next")
	await _tap_key(KEY_SHIFT)
	check(page.is_asking() and not page.swap.visible and page.replace.visible, "no swap that would put sprint on the wheel")
	page.stop()
	await _done()


func test_a_key_held_for_the_question_does_not_stick() -> void:
	var page: ControlsPage = await _open_page()
	await _pick(page, KEYS, &"jump")
	await _tap_key(KEY_SHIFT)
	await _answer(page.swap)
	check(not Input.is_action_pressed(&"sprint") and not Input.is_action_pressed(&"jump"), "nobody sprints")
	await _pick(page, PAD, &"jump")
	await _pull(JOY_AXIS_TRIGGER_RIGHT)
	check(page.is_asking(), "RT is taken")
	await _answer(page.swap)
	check(PadLayout.get_label(&"fire") == "A" and PadLayout.get_label(&"jump") == "RT", "swapped")
	check(not Input.is_action_pressed(&"fire") and not Input.is_action_pressed(&"jump") and InputDevice._pulled.is_empty(), "nothing is held")
	await _done()


func test_reset_one_and_all() -> void:
	var before: Dictionary = _get_map()
	_bind(KEYS, {&"jump": _code(KEY_F), &"dodge": _code(KEY_SPACE), &"reload": _code(KEY_T)})
	_bind(PAD, {&"jump": "button:8"})
	var page: ControlsPage = await _open_page()
	var line: Node = page.cells[KEYS][&"reload"].get_parent()
	var reset: Button = line.get_child(page.cells[PAD][&"reload"].get_index() + 1)
	reset.grab_focus()
	await _tap_key(KEY_ENTER)
	check(InputDevice.get_key_name(&"reload") == "R" and InputDevice.get_key_name(&"jump") == "F", "one row")
	reset = page.cells[KEYS][&"jump"].get_parent().get_child(page.cells[PAD][&"jump"].get_index() + 1)
	reset.grab_focus()
	await _tap_key(KEY_ENTER)
	check(page.is_asking() and page.message.text.contains("DODGE ROLL"), "its default is taken: asks")
	await _answer(page.swap)
	check(InputDevice.get_key_name(&"jump") == "SPACE" and InputDevice.get_key_name(&"dodge") == "F" and PadLayout.get_label(&"jump") == "A", "both devices")
	page.reset_all.grab_focus()
	await _tap_key(KEY_ENTER)
	check(page.is_asking() and InputDevice.get_key_name(&"dodge") == "F", "everything: asks")
	await _answer(page.replace)
	check(_get_map() == before and UserSettings.key_bindings.is_empty() and UserSettings.pad_bindings.is_empty(), "everything")
	await _done()


func test_with_nothing_but_the_pad() -> void:
	var page: ControlsPage = await _open_page()
	await _tap(JOY_BUTTON_DPAD_DOWN)
	(page.cells[PAD][&"dodge"] as Button).grab_focus()
	await _tap(JOY_BUTTON_A)
	check(Bindings.capturing, "A starts it")
	await _tap(JOY_BUTTON_START)
	check(not Bindings.capturing and page.cells[PAD][&"dodge"].has_focus() and app.screen == &"settings", "Start cancels, the focus stays")
	await _tap(JOY_BUTTON_A)
	_left(0, -1)
	await _frames()
	_left(0, 0)
	await _frames()
	check(Bindings.capturing and page.cells[PAD][&"dodge"].has_focus(), "a stick is no button")
	await _tap(JOY_BUTTON_B)
	check(page.is_asking() and get_viewport().gui_get_focus_owner() == page.swap, "B is taken by crouch, SWAP has the focus")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_DPAD_LEFT)
	await _tap(JOY_BUTTON_A)
	check(PadLayout.get_label(&"dodge") == "B" and PadLayout.get_label(&"crouch_toggle") == "LB", "swapped")
	check(page.cells[PAD][&"dodge"].has_focus(), "the focus is back")
	await _tap(JOY_BUTTON_B)
	check(app.screen == &"main", "B still goes back in the menus")
	await _done()


func test_leaving_ends_the_wait() -> void:
	var page: ControlsPage = await _open_page()
	await _pick(page, KEYS, &"jump")
	(app._menu as SettingsMenu).show_tab(0)
	check(not Bindings.capturing, "another tab")
	(app._menu as SettingsMenu).show_tab(2)
	await _pick(page, KEYS, &"jump")
	app.show_main()
	await _frames()
	check(not Bindings.capturing, "another menu")
	await _done()


# --- Texts --------------------------------------------------------------------------------------

func test_notes_name_the_players_keys() -> void:
	check(InputDevice.fill_keys("{dodge} and {pad:dodge}, {nothing} {") == "V and LB, {nothing} {", InputDevice.fill_keys("{dodge} and {pad:dodge}, {nothing} {"))
	var tools: SandboxTools = await _open({"title": "T", "notes": ["press {dodge}"]})
	check(tools.notice.get_text().contains("press V"), tools.notice.get_text())
	_bind(KEYS, {&"dodge": _code(KEY_X), &"dev_console": _code(KEY_F1)})
	check(tools.notice.get_text().contains("press X") and tools.notice._keys.text.contains("F1  console"), "at once: %s" % tools.notice.get_text())
	InputDevice.using_pad = true
	check(tools.notice.get_text().contains("press LB"), "or the button")
	InputDevice.using_pad = false
	check(tools.to_recipe("t", "T", ["press {dodge}"]).get_notes()[0] == "press {dodge}", "saved as written")
	_bind(KEYS, {&"toggle_third_person": _code(KEY_F2)})
	check(_good("help third_person").contains("F2"), "the console's help too")
	for id: String in SandboxRecipe.list_ids():
		var filled: String = InputDevice.fill_keys(" ".join(SandboxRecipe.load_id(id).get_notes()))
		check(not filled.contains("{") and not filled.contains("NONE"), "%s: every key it names exists" % id)
	await _done()


func test_developer_keys_can_move() -> void:
	_bind(KEYS, {&"dev_console": _code(KEY_K), &"dev_menu": _code(KEY_F2)})
	await _open(RANGE)
	await _tap_key(KEY_QUOTELEFT)
	check(not app.dev_ui.is_open(), "not the old one")
	await _tap_key(KEY_K)
	check(app.dev_ui.shown == DevUi.CONSOLE and app.dev_ui.console_screen.input.text.is_empty(), "K opens the console and is not typed")
	await _tap_key(KEY_K)
	check(app.dev_ui.shown == DevUi.CONSOLE, "in it K is a letter")
	await _tap_key(KEY_ESCAPE)
	check(not app.dev_ui.is_open(), "Escape closes it")
	await _tap_key(KEY_F2)
	check(app.dev_ui.shown == DevUi.MENU, "the menu")
	await _done()
