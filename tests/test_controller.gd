extends ControllerTestBase
## Playing with a gamepad. The menus are in test_controller_menus.gd.

const RANGE: Dictionary = {"player": {"at": "lane_0", "yaw": 0, "weapons": ["smg", "pistol", "katana"], "hold": "smg"},
		"cheats": {"infinite_stamina": true}}


func _me() -> Character:
	return app.session.player


func _rig() -> PlayerController:
	return app.session.controller


func _held() -> StringName:
	return _me().weapons.current.def.id


func _back_to_start() -> void:
	_left(0, 0)
	_me().respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	await _ticks(12)


# --- Layout -------------------------------------------------------------------------------------

func test_every_button_of_the_layout_is_bound_and_named() -> void:
	var owner_of: Dictionary[JoyButton, StringName] = {}
	for action: StringName in PadLayout.BUTTONS:
		var button: JoyButton = PadLayout.BUTTONS[action]
		check(_button_event(button, true).is_action_pressed(action), "%s bound" % action)
		check(not PadLayout.get_label(action).is_empty(), "%s has a name" % action)
		if not action.begins_with("ui_"):
			check(not owner_of.has(button), "%s and %s share a button" % [action, owner_of.get(button, &"")])
			owner_of[button] = action
	var wanted: Dictionary[StringName, String] = {&"jump": "A", &"crouch_toggle": "B", &"use": "X", &"reload": "X", &"last_weapon": "Y",
			&"dodge": "LB", &"weapon_next": "RB", &"fire": "RT", &"aim": "LT", &"sprint": "L3", &"pause": "START", &"scoreboard": "BACK",
			&"slot_1": "D-PAD LEFT", &"slot_2": "D-PAD UP", &"slot_3": "D-PAD RIGHT"}
	for action: StringName in wanted:
		check(PadLayout.get_label(action) == wanted[action], "%s is on %s, got %s" % [action, wanted[action], PadLayout.get_label(action)])
	for action: StringName in [&"dev_console", &"dev_menu", &"toggle_third_person", &"toggle_fullscreen"]:
		check(not InputMap.action_get_events(action).any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton), "%s is not on the pad" % action)
	await _done()


func test_buttons_do_what_the_keys_do() -> void:
	await _open(RANGE)
	var me: Character = _me()
	await _ticks(10)
	_button(JOY_BUTTON_A, true)
	await _ticks(2)
	check(not me.is_on_floor() and me.velocity.y > 5.0, "A jumps at once")
	_button(JOY_BUTTON_LEFT_SHOULDER, true)
	await _ticks(2)
	check(me.dodging and not me.is_on_floor() and me.dodge_direction.z > 0.99, "LB dodges in the air, backwards without a direction")
	_button(JOY_BUTTON_A, false)
	_button(JOY_BUTTON_LEFT_SHOULDER, false)
	await _ticks(60)
	await _back_to_start()
	_left(-1, 0)
	await _ticks(2)
	await _tap(JOY_BUTTON_LEFT_SHOULDER)
	check(me.dodging and me.dodge_direction.x < -0.99, "LB rolls where the stick points")
	_left(1, 0)
	await _tap(JOY_BUTTON_LEFT_SHOULDER)
	check(me.dodging and me.dodge_direction.x > 0.99, "and turns into the other direction in the middle of the roll")
	await _tap(JOY_BUTTON_A)
	check(not me.dodging and not me.is_on_floor(), "A jumps out of the roll")
	await _ticks(60)
	await _back_to_start()
	await _tap(JOY_BUTTON_B)
	await _ticks(5)
	check(me.crouching, "B crouches without being held")
	await _tap(JOY_BUTTON_B)
	check(not me.crouching, "B again stands up")
	var notes: bool = (app.session as SandboxSession).tools.notice.shown
	_button(JOY_BUTTON_BACK, true)
	await _frames()
	check(app.session is SandboxSession and (app.session as SandboxSession).tools.notice.shown != notes, "BACK shows and hides the notes, as Tab does")
	_button(JOY_BUTTON_BACK, false)
	await _done()


func test_weapons_are_drawn_directly() -> void:
	await _open(RANGE)
	await _ticks(5)
	await _tap(JOY_BUTTON_DPAD_UP)
	check(_held() == &"pistol" and not _rig().selector.is_open, "D-pad up: pistol, no selector")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	check(_held() == &"katana", "D-pad right: katana")
	await _tap(JOY_BUTTON_DPAD_LEFT)
	check(_held() == &"smg", "D-pad left: machine gun")
	await _tap(JOY_BUTTON_DPAD_LEFT)
	check(_held() == &"smg", "again: stays")
	await _tap(JOY_BUTTON_Y)
	check(_held() == &"katana", "Y: the last one")
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(_held() == &"smg", "RB: the next one, wrapping")
	await _tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(_held() == &"pistol", "RB: and the next")
	var rounds: int = _me().weapons.current.magazine
	_key(KEY_3, true)
	_key(KEY_3, false)
	await _frames()
	check(_rig().selector.is_open and _held() == &"pistol", "the keys still open the selector")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _frames()
	check(_held() == &"katana" and _me().weapons.get_weapon(&"pistol").magazine == rounds, "which RT confirms, like the mouse button")
	_me().weapons.weapons.erase(_me().weapons.get_weapon(&"katana"))
	check(_rig().pad.get_slot_weapon(3, &"") == &"", "an empty slot gives nothing")
	await _done()


# --- Sticks -------------------------------------------------------------------------------------

func test_dead_zone_and_full_tilt() -> void:
	check(PadInput.shape(Vector2(0.1, 0.1), 0.15, 0.95) == Vector2.ZERO, "nothing inside the dead zone")
	check_near(PadInput.shape(Vector2(0.55, 0), 0.15, 0.95).x, 0.5, 0.001, "half way between dead zone and full")
	check_near(PadInput.shape(Vector2(0.96, 0), 0.15, 0.95).x, 1.0, 0.001, "worn sticks reach full tilt")
	var diagonal: Vector2 = PadInput.shape(Vector2(0.9, 0.9), 0.15, 0.95)
	check_near(diagonal.length(), 1.0, 0.001, "never longer than 1")
	check_near(diagonal.angle(), PI / 4.0, 0.001, "direction kept")
	await _done()


func test_tilt_is_speed_and_keys_are_as_before() -> void:
	await _open(RANGE)
	var me: Character = _me()
	var dead: float = UserSettings.pad_dead_zone
	for share: float in [0.1, 0.3, 0.6, 1.0]:
		await _back_to_start()
		_left(0, lerpf(dead, InputDevice.tuning.full_tilt, share))
		await _ticks(40)
		check_near(me.get_horizontal_speed(), me.tuning.run_speed * share, 0.08, "tilt %.1f" % share)
	await _back_to_start()
	await _tap(JOY_BUTTON_B)
	_left(0, lerpf(dead, InputDevice.tuning.full_tilt, 0.3))
	await _ticks(40)
	check_near(me.get_horizontal_speed(), me.tuning.crouch_speed * 0.3, 0.05, "crouched at a small tilt it still moves")
	await _back_to_start()
	_left(0, dead * 0.9)
	await _ticks(10)
	check(me.get_horizontal_speed() == 0.0, "a drifting stick does not walk")
	_left(0, 0)
	for keys: Array in [[KEY_W], [KEY_W, KEY_D]]:
		await _back_to_start()
		for code: Key in keys:
			_key(code, true)
		await _ticks(40)
		check_near(me.get_horizontal_speed(), me.tuning.run_speed, 0.01, "keys %s run at full speed" % [keys])
		check(is_equal_approx(me.intent.move.length(), 1.0), "keys always ask for all of it")
		for code: Key in keys:
			_key(code, false)
	await _done()


func test_look_follows_tilt_curve_sensitivity_and_inversion() -> void:
	await _open(RANGE)
	var pad: PadInput = _rig().pad
	UserSettings.pad_look_x = 200.0
	UserSettings.pad_look_y = 100.0
	UserSettings.pad_curve = 2.0
	var half: float = lerpf(UserSettings.pad_dead_zone, InputDevice.tuning.full_tilt, 0.5)
	_right(1, 0)
	await _frames()
	check_near(rad_to_deg(pad.get_turn(Vector2.ZERO, 0.1).x), 20.0, 0.01, "full tilt turns right at 200 degrees/s")
	_right(half, 0)
	await _frames()
	check_near(rad_to_deg(pad.get_turn(Vector2.ZERO, 0.1).x), 5.0, 0.01, "half tilt squared is a quarter")
	UserSettings.pad_curve = 1.0
	check_near(rad_to_deg(pad.get_turn(Vector2.ZERO, 0.1).x), 10.0, 0.01, "curve 1 is even")
	_right(0, 1)
	await _frames()
	check_near(rad_to_deg(pad.get_turn(Vector2.ZERO, 0.1).y), 10.0, 0.01, "up looks up, at its own speed")
	UserSettings.pad_invert_y = true
	check_near(rad_to_deg(pad.get_turn(Vector2.ZERO, 0.1).y), -10.0, 0.01, "inverted")
	UserSettings.invert_y = true
	UserSettings.pad_invert_y = false
	check(pad.get_turn(Vector2.ZERO, 0.1).y > 0.0, "the mouse's inversion does not touch the stick")
	_right(0.12, 0)
	await _frames()
	check(pad.get_turn(Vector2.ZERO, 0.1) == Vector2.ZERO, "dead zone")
	_right(1, 0)
	await _ticks(10)
	check(_rig().get_view().x < -0.05 and _me().yaw < -0.05, "the stick really turns the view")
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _ticks(20)
	var zoom: float = _me().get_interpolated_zoom()
	check(zoom > 1.3, "LT aims")
	check_near(rad_to_deg(pad.get_turn(Vector2.ZERO, 0.1).x), 20.0 / zoom, 0.01, "slower by the zoom, like the mouse")
	await _done()


# --- Triggers -----------------------------------------------------------------------------------

func test_a_trigger_is_one_press_when_it_crosses_the_threshold() -> void:
	await _open(RANGE)
	await _tap(JOY_BUTTON_DPAD_UP)
	await _ticks(40)
	var pistol: WeaponInstance = _me().weapons.current
	var before: int = pistol.magazine
	_axis(JOY_AXIS_TRIGGER_RIGHT, InputDevice.tuning.trigger_press - 0.02)
	await _ticks(3)
	check(pistol.magazine == before and not Input.is_action_pressed(&"fire"), "not yet pressed below the threshold")
	_axis(JOY_AXIS_TRIGGER_RIGHT, InputDevice.tuning.trigger_press + 0.01)
	await _ticks(2)
	check(pistol.magazine == before - 1, "one shot as it crosses")
	for value: float in [0.6, 0.8, 1.0, 0.7, 0.3, 0.36, 0.5]:
		_axis(JOY_AXIS_TRIGGER_RIGHT, value)
		await _ticks(4)
	check(pistol.magazine == before - 1, "moving on, or wavering at the threshold, is no second press")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.1)
	await _ticks(2)
	check(not Input.is_action_pressed(&"fire"), "let go")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _ticks(2)
	check(pistol.magazine == before - 2, "a pull shorter than a tick fires too")
	await _tap(JOY_BUTTON_DPAD_LEFT)
	await _ticks(50)
	var gun: WeaponInstance = _me().weapons.current
	before = gun.magazine
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _ticks(30)
	check(gun.magazine < before - 3, "held: full auto")
	await _done()


func test_x_reloads_or_takes() -> void:
	var content: Dictionary = RANGE.duplicate(true)
	content["pickups"] = [{"weapon": "sniper", "at": [0, 0, -4]}]
	await _open(content)
	var me: Character = _me()
	me.weapons.current.magazine = 10
	await _ticks(50)
	await _tap(JOY_BUTTON_X)
	check(me.weapons.is_reloading() and _held() == &"smg", "no prompt: X reloads (%s, %d rounds)" % [_held(), me.weapons.current.magazine])
	me.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -4)))
	await _ticks(20)
	me.weapons.current.magazine = 10
	check(_rig().hud.use_prompt.text == "SWAP FOR SNIPER RIFLE" and _rig().hud.use_prompt._key == "X", "the prompt says X")
	await _tap(JOY_BUTTON_X)
	check(_held() == &"sniper" and not me.weapons.is_reloading(), "with a prompt: X takes the rifle and does not reload")
	await _done()


# --- Sprint, crouch, slide ----------------------------------------------------------------------

func test_sprint_toggle() -> void:
	await _open(RANGE)
	var me: Character = _me()
	check(UserSettings.pad_sprint_toggle, "toggle is the default")
	await _tap(JOY_BUTTON_LEFT_STICK)
	_left(0, 1)
	await _ticks(20)
	check(not me.sprinting, "a click before the stick points forward does nothing")
	await _tap(JOY_BUTTON_LEFT_STICK)
	await _ticks(20)
	check(me.sprinting, "a click sprints on, without holding it")
	await _tap(JOY_BUTTON_LEFT_STICK)
	await _ticks(20)
	check(not me.sprinting, "another click ends it")
	await _tap(JOY_BUTTON_LEFT_STICK)
	_left(0, 0)
	await _ticks(15)
	_left(0, 1)
	await _ticks(20)
	check(not me.sprinting, "letting go of the stick ends it")
	await _back_to_start()
	_left(0, 1)
	await _ticks(2)
	await _tap(JOY_BUTTON_LEFT_STICK)
	_left(1, 0.1)
	await _ticks(5)
	check(not me.intent.sprint, "sideways is no sprint")
	await _back_to_start()
	_left(0, 1)
	await _ticks(2)
	await _tap(JOY_BUTTON_LEFT_STICK)
	await _ticks(10)
	await _tap(JOY_BUTTON_A)
	_left(1, 0)
	await _ticks(20)
	check(not me.is_on_floor(), "strafing in the air")
	_left(0, 1)
	await _ticks(50)
	check(me.is_on_floor() and me.sprinting, "a jump with strafing keeps the sprint")
	_left(-1, 0)
	await _tap(JOY_BUTTON_LEFT_SHOULDER)
	await _ticks(15)
	check(me.dodging and me.dodge_direction.x < -0.99, "rolling sideways out of it")
	_left(0, 1)
	await _ticks(40)
	check(me.sprinting, "keeps it too")
	await _done()


func test_sprint_held() -> void:
	await _open(RANGE)
	UserSettings.pad_sprint_toggle = false
	_left(0, 1)
	_button(JOY_BUTTON_LEFT_STICK, true)
	await _ticks(25)
	check(_me().sprinting, "sprints while L3 is held")
	_button(JOY_BUTTON_LEFT_STICK, false)
	await _ticks(25)
	check(not _me().sprinting, "and not after")
	await _done()


func test_aim_and_sprint_the_later_press_wins() -> void:
	await _open(RANGE)
	var me: Character = _me()
	_left(0, 1)
	await _ticks(2)
	await _tap(JOY_BUTTON_LEFT_STICK)
	await _ticks(15)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _ticks(2)
	check(me.weapons.aim.active, "LT raises the sights out of a sprint at once")
	await _ticks(15)
	await _tap(JOY_BUTTON_LEFT_STICK)
	await _ticks(20)
	check(me.sprinting and not me.weapons.aim.active, "L3 sprints although LT is held")
	await _done()


func test_slide_and_getting_up() -> void:
	await _open(RANGE)
	var me: Character = _me()
	_left(0, 1)
	await _ticks(2)
	await _tap(JOY_BUTTON_LEFT_STICK)
	await _ticks(30)
	_button(JOY_BUTTON_B, true)
	await _ticks(2)
	check(me.sliding, "B slides out of a sprint")
	_button(JOY_BUTTON_B, false)
	await _tap(JOY_BUTTON_LEFT_SHOULDER)
	check(me.dodging and not me.sliding, "LB dodges out of the slide")
	await _back_to_start()
	_left(0, 1)
	await _ticks(2)
	await _tap(JOY_BUTTON_LEFT_STICK)
	await _ticks(30)
	await _tap(JOY_BUTTON_B)
	await _ticks(70)
	check(not me.sliding and me.crouching, "crouched after the slide, as with C")
	await _tap(JOY_BUTTON_LEFT_STICK)
	await _ticks(25)
	check(not me.crouching and me.sprinting, "a click of L3 gets up and sprints")
	await _done()


# --- Aim assist ---------------------------------------------------------------------------------

func test_aim_assist_only_slows_the_stick_over_enemies() -> void:
	var content: Dictionary = RANGE.duplicate(true)
	content["bots"] = [{"name": "Enemy", "at": "lane_25", "directives": {"dummy": true}},
			{"name": "Friend", "at": [-9, 0, -9], "team": "cyan", "directives": {"dummy": true}}]
	await _open(content)
	await _ticks(10)
	var pad: PadInput = _rig().pad
	var level: Vector2 = Vector2(0.0, deg_to_rad(-1.5))
	check(UserSettings.pad_aim_assist > 0.0 and UserSettings.pad_aim_assist < 0.5, "mild by default")
	check(pad.get_closeness(level) == 1.0, "on the enemy")
	var beside: float = pad.get_closeness(level + Vector2(deg_to_rad(1.8), 0.0))
	check(beside > 0.0 and beside < 1.0, "less right beside: %.2f" % beside)
	check(pad.get_closeness(level + Vector2(deg_to_rad(8.0), 0.0)) == 0.0, "nothing further off")
	check(pad.get_closeness(level + Vector2(PI, 0.0)) == 0.0, "nothing behind")
	check(pad.get_closeness(Vector2(deg_to_rad(45.0), deg_to_rad(-6.0))) == 0.0, "nothing over a teammate")
	_right(1, 0)
	await _frames(1)
	var free: float = pad.get_turn(Vector2(1.0, 0.0), 0.1).x
	check_near(pad.get_turn(level, 0.1).x / free, 1.0 - UserSettings.pad_aim_assist, 0.001, "slower by the setting")
	UserSettings.pad_aim_assist = 0.0
	check_near(pad.get_turn(level, 0.1).x, free, 0.000001, "0 is off")
	_right(0, 0)
	await _frames()
	UserSettings.pad_aim_assist = 0.35
	_rig().set_view(level)
	await _ticks(20)
	check(_rig().get_view() == level, "it never turns the view by itself")
	_rig().look(Vector2(10, 0))
	var by_mouse: float = _rig().get_view().x
	check_near(by_mouse, -deg_to_rad(10 * _rig().tuning.mouse_sensitivity * _rig().tuning.degrees_per_count), 0.00001, "the mouse is never slowed")
	(app.session as SandboxSession).tools.bots.find("Enemy").global_position = Vector3(10.5, 0, -9.0)
	await _ticks(3)
	_me().respawn(Transform3D(Basis.IDENTITY, Vector3(10.5, 0.05, -4)))
	await _ticks(20)
	_me().crouching = true
	var behind: bool = _me().has_line_of_sight(Vector3(10.5, 0.8, -9.0))
	check(not behind, "a wall in between")
	await _done()


# --- Which device -------------------------------------------------------------------------------

func test_the_last_device_used_names_the_prompts() -> void:
	await _open(RANGE)
	var changes: Array[bool] = []
	var note: Callable = func() -> void: changes.append(InputDevice.using_pad)
	InputDevice.changed.connect(note)
	check(InputDevice.get_prompt(&"use") == "E" and InputDevice.get_prompt(&"fire") == "LEFT MOUSE", "keys at first")
	_left(0.2, 0)
	await _frames()
	check(not InputDevice.using_pad, "a drifting stick is not a pad in use")
	_button(JOY_BUTTON_DPAD_DOWN, true)
	_button(JOY_BUTTON_DPAD_DOWN, false)
	await _frames()
	check(InputDevice.using_pad and InputDevice.get_prompt(&"use") == "X", "any button is")
	_mouse(Vector2(2, 0))
	await _frames()
	check(InputDevice.using_pad, "a nudge of the mouse changes nothing (%.1f)" % InputDevice._mouse_travel)
	_mouse(Vector2(40, 0))
	await _frames()
	check(not InputDevice.using_pad, "moving it does")
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _frames()
	check(InputDevice.using_pad, "a trigger")
	_key(KEY_W, true)
	_key(KEY_W, false)
	await _frames()
	check(not InputDevice.using_pad and _rig().hud.use_prompt._key == "E", "a key")
	_left(0, 1)
	await _frames()
	check(InputDevice.using_pad and _rig().hud.use_prompt._key == "X", "a stick")
	check(changes == [true, false, true, false, true], "one signal each: %s" % [changes])
	InputDevice.changed.disconnect(note)
	await _done()


func test_both_devices_at_once() -> void:
	await _open(RANGE)
	await _ticks(50)
	_key(KEY_W, true)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _ticks(20)
	check(_me().get_horizontal_speed() > 5.0 and _me().weapons.current.magazine < 40, "W walks while RT fires: %.1f m/s, %d rounds" % [_me().get_horizontal_speed(), _me().weapons.current.magazine])
	_key(KEY_W, false)
	await _done()


func test_a_lost_pad_lets_go_and_pauses() -> void:
	await _open(RANGE)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _ticks(3)
	Input.joy_connection_changed.emit(1, false)
	check(app.screen == &"match", "another pad does not matter")
	Input.joy_connection_changed.emit(0, false)
	await _frames()
	check(app.screen == &"pause" and not Input.is_action_pressed(&"fire"), "paused, the trigger let go")
	app.resume()
	await _done()


func test_without_a_pad_nothing_changes() -> void:
	await _open(RANGE)
	var view: Vector2 = _rig().get_view()
	await _ticks(20)
	check(not InputDevice.using_pad and _rig().get_view() == view and _me().get_horizontal_speed() == 0.0, "all quiet")
	check(_me().intent.move == Vector2.ZERO and not _me().intent.sprint and not _me().intent.fire, "nothing asked for")
	await _done()


# --- Vibration ----------------------------------------------------------------------------------

func test_vibration() -> void:
	await _open(RANGE)
	var kicks: Array[Vector3] = []
	var note: Callable = func(weak: float, strong: float, sec: float) -> void: kicks.append(Vector3(weak, strong, sec))
	InputDevice.rumbled.connect(note)
	var me: Character = _me()
	me.end_spawn_protection()
	me.take_damage(20.0, null, &"smg", false)
	check(kicks.is_empty(), "none for keyboard and mouse")
	InputDevice.using_pad = true
	me.take_damage(20.0, null, &"smg", false)
	check(kicks.size() == 1 and kicks[0].z < 0.3, "a short one for being hit")
	await get_tree().create_timer(0.3).timeout
	kicks.clear()
	for id: StringName in [&"smg", &"pistol"]:
		_rig()._rumble._on_fired(me.weapons.get_weapon(id), null)
		await get_tree().create_timer(0.15).timeout
	check(kicks.size() == 2 and kicks[1].x > kicks[0].x and kicks[0].x > 0.0, "light on firing, more with more recoil: %s" % [kicks])
	kicks.clear()
	_rig()._rumble._on_shockwave(me.weapons.current, Vector3.ZERO, [] as Array[Character])
	check(kicks.size() == 1 and kicks[0].y > 0.8, "strong for the hammer")
	_rig()._rumble._on_fired(me.weapons.current, null)
	check(kicks.size() == 1, "which a shot does not cut short")
	await get_tree().create_timer(0.35).timeout
	kicks.clear()
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _ticks(3)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _ticks(3)
	check(not kicks.is_empty(), "really firing does it")
	await get_tree().create_timer(0.35).timeout
	kicks.clear()
	UserSettings.pad_vibration = false
	_rig()._rumble._on_fired(me.weapons.current, null)
	check(kicks.is_empty(), "none when switched off")
	InputDevice.rumbled.disconnect(note)
	await _done()


# --- Developer tools ----------------------------------------------------------------------------

func test_pad_leaves_the_developer_tools_alone() -> void:
	await _open(RANGE)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_left(0, 1)
	await _ticks(5)
	app.dev_ui.open(DevUi.MENU)
	await _ticks(20)
	var at: Vector3 = _me().global_position
	var focus: Control = get_viewport().gui_get_focus_owner()
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_A)
	check(app.dev_ui.is_open() and get_viewport().gui_get_focus_owner() == focus, "the pad does not steer the developer menu")
	check(_flat(at, _me().global_position) < 0.05, "nor the player behind it")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_left(0, 0)
	await _frames()
	await _tap(JOY_BUTTON_START)
	check(not app.dev_ui.is_open() and app.screen == &"match", "START closes it and does not pause")
	await _ticks(10)
	check(not _me().intent.fire and _me().get_horizontal_speed() < 0.05, "nothing got stuck")
	app.dev_ui.open(DevUi.CONSOLE)
	await _tap(JOY_BUTTON_B)
	await _ticks(5)
	check(not app.dev_ui.is_open() and not _me().crouching, "B closes the console and does not crouch")
	await _done()


func test_controller_recipe() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("controller"))
	check(tools.player.weapons.weapons.size() == 3 and not WeaponPickup.all.is_empty(), "three weapons, something to pick up")
	for wanted: String in ["Near", "Middle", "Far", "Walker"]:
		check(tools.bots.find(wanted) != null, "%s is there" % wanted)
	await _done()
