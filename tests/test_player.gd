extends TestBase


func _make_selector(c: Character) -> WeaponSelector:
	return WeaponSelector.new(c.weapons)


func test_selector_wheel_moves_and_wraps() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var s: WeaponSelector = _make_selector(c)
	check(c.weapons.current.def.id == &"smg", "starts with the machine gun")
	s.cycle(1)
	check(s.is_open and s.highlighted.def.id == &"pistol", "wheel opens on the next weapon")
	s.cycle(1)
	check(s.highlighted.def.id == &"katana", "wheel moves on")
	s.cycle(1)
	check(s.highlighted.def.id == &"smg", "wheel wraps")
	s.cycle(1)
	s.cycle(1)
	s.cycle(-1)
	s.cycle(-1)
	check(s.highlighted.def.id == &"smg", "wheel back wraps")
	check(c.weapons.current.def.id == &"smg", "moving the highlight never switches")


func test_selector_confirm_and_timeout() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var s: WeaponSelector = _make_selector(c)
	check(s.confirm() == &"", "confirm while closed picks nothing")
	s.press_slot(2)
	s.tick(s.timeout_sec * 0.9)
	s.press_slot(3)
	s.tick(s.timeout_sec * 0.9)
	check(s.is_open, "input restarts the timeout")
	check(s.confirm() == &"katana" and not s.is_open, "confirm picks and closes")
	s.press_slot(2)
	s.tick(s.timeout_sec + 0.01)
	check(not s.is_open and s.highlighted == null, "timeout closes without picking")
	s.press_slot(9)
	check(not s.is_open, "empty slots do nothing")


func test_selector_steps_through_a_shared_slot() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var extra: WeaponDef = (load("res://game/weapons/defs/pistol.tres") as WeaponDef).duplicate() as WeaponDef
	extra.id = &"pistol_b"
	extra.slot_order = 1
	var loadout: LoadoutDef = LoadoutDef.new()
	loadout.weapons.assign(c.weapons.loadout.weapons + [extra])
	c.weapons.loadout = loadout
	c.weapons.reset_loadout()
	var s: WeaponSelector = _make_selector(c)
	s.press_slot(2)
	check(s.highlighted.def.id == &"pistol", "first in slot")
	s.press_slot(2)
	check(s.highlighted.def.id == &"pistol_b", "same key steps within the slot")
	s.press_slot(2)
	check(s.highlighted.def.id == &"pistol", "and wraps")


func _attach_rig(c: Character) -> PlayerController:
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	return rig


func _press(rig: PlayerController, action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	rig._unhandled_input(event)


func test_fire_confirms_selector_without_shooting() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var rig: PlayerController = _attach_rig(c)
	rig.set_physics_process(false)
	_press(rig, &"slot_2")
	check(rig.selector.is_open, "number key opens the selector")
	_press(rig, &"fire")
	rig._physics_process(DT)
	check(not c.intent.fire and not c.intent.fire_pressed, "the confirming click does not fire")
	step([c], 1)
	check(c.weapons.current.def.id == &"pistol", "weapon switched")
	step([c], 40)
	_press(rig, &"fire")
	rig._physics_process(DT)
	check(c.intent.fire_pressed, "the next click fires")
	_press(rig, &"last_weapon")
	rig._physics_process(DT)
	step([c], 1)
	check(c.weapons.current.def.id == &"smg", "Q swaps back")


func test_c_toggles_crouch() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var rig: PlayerController = _attach_rig(c)
	rig.set_physics_process(false)
	_press(rig, &"crouch_toggle")
	rig._physics_process(DT)
	check(c.intent.crouch, "C crouches without being held")
	rig._physics_process(DT)
	check(c.intent.crouch, "and stays crouched")
	_press(rig, &"crouch_toggle")
	rig._physics_process(DT)
	check(not c.intent.crouch, "C again stands up")
	_press(rig, &"crouch_toggle")
	_press(rig, &"jump")
	rig._physics_process(DT)
	check(not c.intent.crouch and c.intent.jump, "jumping stands you up")
	_press(rig, &"crouch_toggle")
	rig.input_enabled = false
	rig.input_enabled = true
	rig._physics_process(DT)
	check(not c.intent.crouch, "the toggle does not survive input being switched off")


func test_mouse_look_is_raw_and_clamped() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var rig: PlayerController = _attach_rig(c)
	rig.set_physics_process(false)
	var t: ViewTuning = rig.tuning
	rig.look(Vector2(100, 0))
	rig._physics_process(DT)
	check_near(c.intent.yaw, -deg_to_rad(100 * t.mouse_sensitivity * t.degrees_per_count), 0.0001, "right turns right, exactly")
	rig.look(Vector2(0, -100000))
	rig._physics_process(DT)
	check(c.intent.pitch > 1.5 and c.intent.pitch < PI * 0.5, "pitch clamps below vertical")
	rig.input_enabled = false
	_press(rig, &"fire")
	rig._physics_process(DT)
	check(not c.intent.fire_pressed, "disabled input does nothing")


func test_camera_matches_shot_origin() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var rig: PlayerController = _attach_rig(c)
	for i: int in 3:
		await get_tree().process_frame
	check(rig.camera.global_position.distance_to(c.get_eye_position()) < 0.02, "camera sits at the eye")
	check((-rig.camera.global_basis.z).angle_to(c.get_aim_direction()) < 0.001, "camera looks along the aim")


func _key(code: Key, down: bool, ctrl: bool = false, shift: bool = false) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	return event


func test_input_map_matches_the_controls() -> void:
	var keys: Dictionary[Key, StringName] = {
		KEY_W: &"move_forward", KEY_S: &"move_back", KEY_A: &"move_left", KEY_D: &"move_right",
		KEY_SPACE: &"jump", KEY_CTRL: &"crouch", KEY_C: &"crouch_toggle", KEY_SHIFT: &"sprint", KEY_R: &"reload", KEY_Q: &"last_weapon",
		KEY_1: &"slot_1", KEY_2: &"slot_2", KEY_3: &"slot_3", KEY_E: &"use", KEY_TAB: &"scoreboard", KEY_ESCAPE: &"pause"}
	for code: Key in keys:
		check(_key(code, true).is_action_pressed(keys[code]), "%s bound" % keys[code])
		check(_key(code, true, true, true).is_action_pressed(keys[code]), "%s works while crouched and sprinting" % keys[code])
	var buttons: Dictionary[MouseButton, StringName] = {
		MOUSE_BUTTON_LEFT: &"fire", MOUSE_BUTTON_WHEEL_UP: &"weapon_prev", MOUSE_BUTTON_WHEEL_DOWN: &"weapon_next"}
	for button: MouseButton in buttons:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = button
		event.pressed = true
		check(event.is_action_pressed(buttons[button]), "%s bound" % buttons[button])


func test_real_key_events_drive_the_character() -> void:
	var c: Character = spawn(Vector3(0, 0, 15))
	var _rig: PlayerController = _attach_rig(c)
	c.set_physics_process(true)
	Input.parse_input_event(_key(KEY_W, true))
	for i: int in 30:
		await get_tree().physics_frame
	var moved: float = 15.0 - c.global_position.z
	Input.parse_input_event(_key(KEY_W, false))
	for i: int in 30:
		await get_tree().physics_frame
	check(moved > 1.5 and moved < 3.0, "W walks forward, moved %.2f m in 30 ticks" % moved)
	check(c.get_horizontal_speed() == 0.0, "releasing W stops")


func test_weapon_model_seam() -> void:
	# Stand-in for an imported GLB: faces +Z with a `muzzle` marker 0.3 m out.
	var root: Node3D = Node3D.new()
	var marker: Node3D = Node3D.new()
	marker.name = "muzzle"
	marker.position = Vector3(0, 0, 0.3)
	root.add_child(marker)
	marker.owner = root
	var packed: PackedScene = PackedScene.new()
	packed.pack(root)
	root.free()
	var c: Character = spawn(Vector3(0, 0, 12))
	var def: WeaponDef = c.weapons.current.def.duplicate() as WeaponDef
	def.model = packed
	c.weapons.current.def = def
	var rig: PlayerController = _attach_rig(c)
	for i: int in 3:
		await get_tree().process_frame
	var local: Vector3 = rig.camera.global_transform.affine_inverse() * rig.viewmodel.get_muzzle_position()
	check_near(local.z, def.viewmodel_offset.z - 0.3, 0.12, "+Z models are turned to face away from the camera")


func test_sixteen_fighting_characters_are_cheap() -> void:
	var all: Array[Character] = []
	for i: int in 16:
		var c: Character = spawn(Vector3(-12 + (i % 8) * 3, 0, 14 if i < 8 else 8), 0 if i < 8 else 1, 0.0 if i < 8 else 180.0)
		c.intent.fire = true
		c.intent.move = Vector2(1, 0)
		all.append(c)
	var began: int = Time.get_ticks_usec()
	step(all, 64)
	var ms: float = (Time.get_ticks_usec() - began) / 64000.0
	print("      16 characters: %.2f ms per tick" % ms)
	check(ms < 8.0, "tick budget: %.2f ms" % ms)


func test_all_scripts_compile() -> void:
	var stack: Array[String] = ["res://game"]
	while not stack.is_empty():
		var dir: String = stack.pop_back()
		for sub: String in DirAccess.get_directories_at(dir):
			stack.append(dir.path_join(sub))
		for file: String in DirAccess.get_files_at(dir):
			if file.ends_with(".gd"):
				var script: GDScript = load(dir.path_join(file)) as GDScript
				check(script != null and script.can_instantiate(), "%s compiles" % file)
