extends InputDriver
## A whole first session through the real UI, driven by synthesized mouse and keyboard events, and then a short one by gamepad.
##   godot --headless --path . --fixed-fps 64 res://tests/e2e/e2e.tscn -- --scripted
##   godot --path . --resolution 1280x720 res://tests/e2e/e2e.tscn -- --scripted --shots
## Exit code 0 = every check passed and nothing was logged as an error.

const REMATCHES: int = 3
## An open stretch of the village street, looking along +X.
const OPEN: Transform3D = Transform3D(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(-13, 1.1, 9.5))


class ErrorLog extends Logger:
	var errors: PackedStringArray = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, _type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		errors.append("%s:%d %s %s" % [file, line, code, rationale])


var app: App
var _log: ErrorLog = ErrorLog.new()
var _checks: int = 0
var _failures: PackedStringArray = []
var _stings: Array[StringName] = []


func _ready() -> void:
	assert(CmdArgs.scripted, "run with -- --scripted")
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(_log)
	Audio.requested.connect(func(kind: StringName, sound: StringName) -> void:
		if kind == &"stinger":
			_stings.append(sound))
	app = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(app)
	await seconds(0.5)
	await _menus()
	await _warm_up()
	await _movement()
	await _weapons()
	await _iron_sights()
	await _pickup_and_scope()
	await _hammer()
	await _scoreboard_and_pause()
	await _death_and_respawn()
	await _win_by_kills()
	await _rematches()
	await _back_to_menu()
	await PadSession.new(self).run()
	for error: String in _log.errors:
		check(false, "logged: " + error)
	print("\nE2E: %d checks, %d failed" % [_checks, _failures.size()])
	OS.remove_logger(_log)
	get_tree().quit(0 if _failures.is_empty() else 1)


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(what)
		print("FAIL  " + what)


func shot(shot_name: String) -> void:
	if CmdArgs.extra.has("shots"):
		await get_tree().process_frame
		CmdArgs.save_screenshot("docs/shots/final_%s.png" % shot_name)


## Clicks a visible button by its text, with the pointer.
func press(text: String) -> void:
	for node: Node in app.find_children("*", "Button", true, false):
		var target: Button = node as Button
		if target.text == text and target.is_visible_in_tree():
			check(not target.disabled, "button %s is enabled" % text)
			await click_at(target.get_global_rect().get_center())
			return
	check(false, "button %s exists on screen %s" % [text, app.screen])


func me() -> Character:
	return app.session.player


func on_screen(wanted: StringName) -> void:
	check(app.screen == wanted, "on screen %s, got %s" % [wanted, app.screen])
	check(MouseCapture.is_captured() == (wanted == &"match"), "mouse %s on %s" % [
			"captured" if wanted == &"match" else "free", wanted])


func ambience_count() -> int:
	return get_tree().root.find_children("ArenaAmbience", "", true, false).size()


# --- Steps --------------------------------------------------------------------------------------

func _menus() -> void:
	print("menus")
	on_screen(&"main")
	check(Audio.current_music == &"menu", "menu music")
	await shot("menu_main")
	await press("SETTINGS")
	on_screen(&"settings")
	await tap(KEY_ESCAPE)
	on_screen(&"main")
	await press("PLAY")
	on_screen(&"setup")
	check(app.options[&"kill_limit"] == 50 and app.options[&"time_limit_min"] == 10, "default limits")
	await press("25")
	check(app.options[&"kill_limit"] == 25, "kill limit chosen")
	await press("EASY")
	await press("CYAN")
	await shot("menu_setup")
	await press("CHOOSE CHARACTER")
	on_screen(&"character")
	await click_at((app._menu as CharacterSelect).cards[&"female"].get_global_rect().get_center())
	check(app.options[&"avatar"] == &"female", "female avatar chosen")
	await seconds(0.3)
	await shot("menu_character")
	await press("BACK")
	on_screen(&"setup")
	await press("CHOOSE CHARACTER")
	check(app.options[&"avatar"] == &"female", "choice remembered")
	await press("DEPLOY")
	await frames(6)


func _warm_up() -> void:
	print("warm-up")
	on_screen(&"match")
	check(me().avatar_id == &"female" and me().team == 0 and Game.config.kill_limit == 25, "setup applied")
	check(Game.characters.size() == 16, "16 combatants")
	check(Game.state == Game.MatchState.IDLE and app.session.warmup_left > 0.0, "warm-up running")
	var from: Vector3 = me().global_position
	key(KEY_W, true)
	button(MOUSE_BUTTON_LEFT, true)
	await seconds(0.4)
	await shot("warmup")
	check(me().global_position.distance_to(from) < 0.05, "no walking in the warm-up")
	check(me().weapons.current.magazine == me().weapons.current.def.magazine_size, "no shooting in the warm-up")
	key(KEY_W, false)
	for i: int in 600:
		if Game.state == Game.MatchState.PLAYING:
			break
		await get_tree().physics_frame
	check(Game.state == Game.MatchState.PLAYING, "match started")
	await frames(10)
	check(me().weapons.current.magazine == me().weapons.current.def.magazine_size,
			"a trigger held through the warm-up does not fire")
	button(MOUSE_BUTTON_LEFT, false)
	await frames()
	check(_stings.count(&"countdown_tick") == 3 and _stings.count(&"countdown_go") == 1, "3, 2, 1, go: %s" % [_stings])
	check(Audio.current_music == &"match" and ambience_count() == 1, "match music, one ambience")
	check(Game.characters.all(func(c: Character) -> bool: return c.deaths == 0), "nobody died at the start")
	# The next steps are about the controls, so the bots stand still.
	app.session._set_brains_enabled(false)


func _movement() -> void:
	print("movement")
	var c: Character = me()
	await frames(4)
	var yaw: float = c.yaw
	await look(Vector2(200, 0))
	check(absf(wrapf(yaw - c.yaw, -PI, PI) - deg_to_rad(200 * UserSettings.mouse_sensitivity * 0.022)) < 0.001, "mouse right turns right")
	await look(Vector2(-200, 0))
	await look(Vector2(0, -90000))
	check(c.pitch > deg_to_rad(88.0) and c.pitch < deg_to_rad(90.0), "look up stops short of vertical")
	await look(Vector2(0, 90000))
	check(c.pitch < deg_to_rad(-88.0) and c.pitch > deg_to_rad(-90.0), "look down stops short of vertical")
	await look(Vector2(0, -rad_to_deg(-c.pitch) / (UserSettings.mouse_sensitivity * 0.022)))
	check(absf(c.pitch) < 0.01, "level again")
	var speeds: Dictionary[String, float] = {}
	for mode: String in ["run", "sprint", "crouch"]:
		c.respawn(OPEN)
		await frames(4)
		key(KEY_W, true)
		if mode != "run":
			key(KEY_SHIFT if mode == "sprint" else KEY_CTRL, true)
		await seconds(0.6)
		speeds[mode] = c.get_horizontal_speed()
		check(c.crouching == (mode == "crouch"), mode + " stance")
		for code: Key in [KEY_W, KEY_SHIFT, KEY_CTRL]:
			key(code, false)
		await seconds(0.4)
	check(speeds["sprint"] > speeds["run"] * 1.2 and speeds["run"] > speeds["crouch"] * 1.5, "speeds %s" % speeds)
	check(c.get_horizontal_speed() < 0.05, "stops when released")
	var ground: float = c.global_position.y
	key(KEY_SPACE, true)
	await seconds(0.2)
	check(c.global_position.y > ground + 0.4 and not c.is_on_floor(), "jumps")
	key(KEY_SPACE, false)
	await seconds(0.8)
	check(c.is_on_floor(), "lands")
	await _sprint_until_empty()
	await _crouch_slides()
	await _dodges()


func _sprint_until_empty() -> void:
	var c: Character = me()
	var bar: StaminaBar = app.session.controller.hud.stamina_bar
	c.respawn(OPEN)
	await seconds(0.8)
	check(c.stamina.get_fraction() == 1.0 and bar.modulate.a == 0.0, "full stamina, no bar")
	var began: float = Game.time_elapsed
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	while not c.stamina.exhausted and Game.time_elapsed - began < 20.0:
		await get_tree().physics_frame
		if c.global_position.x > OPEN.origin.x + 6.0:
			c.global_position.x -= 6.0 # The street is shorter than a full sprint.
	var lasted: float = Game.time_elapsed - began
	check(absf(lasted - c.tuning.stamina_max / c.tuning.stamina_sprint_drain) < 0.5, "sprint lasted %.2f s" % lasted)
	check(bar.modulate.a == 1.0, "bar shown")
	await seconds(0.6)
	check(c.stamina.exhausted and absf(c.get_horizontal_speed() - c.tuning.run_speed) < 0.1,
			"only runs when empty, %.2f m/s" % c.get_horizontal_speed())
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await seconds(c.tuning.stamina_refill_delay + c.tuning.stamina_max / c.tuning.stamina_refill + StaminaBar.FADE_OUT_SEC + 0.3)
	check(c.stamina.get_fraction() == 1.0 and not c.stamina.exhausted and bar.modulate.a == 0.0, "refilled, bar gone")


## With each crouch key: sprint, slide to the end, and stay down until the key says otherwise.
func _crouch_slides() -> void:
	var c: Character = me()
	for code: Key in [KEY_CTRL, KEY_C]:
		var by: String = "Ctrl" if code == KEY_CTRL else "C"
		c.respawn(OPEN)
		await frames(4)
		key(KEY_W, true)
		key(KEY_SHIFT, true)
		await seconds(0.5)
		var from: float = c.global_position.x
		key(code, true)
		await frames()
		check(c.sliding and c.crouching, "%s slides out of a sprint" % by)
		if code == KEY_C:
			key(KEY_C, false)
		await seconds(0.3)
		check(c.sliding and c.get_eye_position().y - c.global_position.y < c.tuning.crouch_eye_height, "%s: camera is low" % by)
		await seconds(1.0)
		check(not c.sliding and c.crouching, "%s: crouched afterwards, sprint still held" % by)
		check(c.global_position.x - from > 4.0 and c.global_position.x - from < 7.0, "%s: went %.1f m" % [by, c.global_position.x - from])
		if code == KEY_CTRL:
			key(KEY_CTRL, false)
		else:
			await tap(KEY_C)
		await seconds(0.3)
		check(not c.crouching and c.sprinting, "%s: up and sprinting again" % by)
		key(KEY_SHIFT, false)
		key(KEY_W, false)
		await seconds(0.4)
	# Jumping out of a C slide.
	c.respawn(OPEN)
	await frames(4)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await seconds(0.5)
	await tap(KEY_C)
	await seconds(0.1)
	var speed: float = c.get_horizontal_speed()
	check(c.sliding, "sliding before the jump")
	await tap(KEY_SPACE)
	await seconds(0.1)
	check(not c.sliding and not c.crouching and not c.is_on_floor(), "Space jumps out of the slide")
	check(c.get_horizontal_speed() > speed - 0.5, "and keeps the speed: %.1f -> %.1f" % [speed, c.get_horizontal_speed()])
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await seconds(1.0)


## V with each direction key, and without one.
func _dodges() -> void:
	var c: Character = me()
	for spec: Array in [[KEY_W, Vector3(1, 0, 0)], [KEY_S, Vector3(-1, 0, 0)], [KEY_NONE, Vector3(-1, 0, 0)],
			[KEY_A, Vector3(0, 0, -1)], [KEY_D, Vector3(0, 0, 1)]]:
		var code: Key = spec[0]
		var by: String = "V + " + OS.get_keycode_string(code) if code != KEY_NONE else "V alone"
		# There is a wall behind OPEN.
		c.respawn(OPEN.translated(Vector3(6, 0, 0)) if (spec[1] as Vector3).x < 0.0 else OPEN)
		await frames(4)
		if code != KEY_NONE:
			key(code, true)
			await frames()
		var from: Vector3 = c.global_position
		var began: float = Game.time_elapsed
		key(KEY_V, true)
		while not c.dodging and Game.time_elapsed - began < 0.5:
			await get_tree().physics_frame
		key(KEY_V, false)
		check(c.dodging and c.crouching and c.stamina.get_fraction() < 0.75, "%s rolls, for stamina" % by)
		if code != KEY_NONE:
			key(code, false)
		while c.dodging and Game.time_elapsed - began < 2.0:
			await get_tree().physics_frame
		var went: float = (c.global_position - from).dot(spec[1])
		var speed: float = went / (Game.time_elapsed - began)
		check(went > 4.0 and went < c.tuning.dodge_distance + 0.6, "%s: went %.1f m" % [by, went])
		if went > 5.0:
			check(speed > c.tuning.sprint_speed * 1.15, "%s: %.1f m/s, faster than a sprint" % [by, speed])
		await tap(KEY_V)
		check(c.dodging, "%s: a second roll straight after it" % by)
	# To the right, and in the middle of that to the left.
	c.respawn(OPEN)
	await frames(4)
	key(KEY_D, true)
	await tap(KEY_V)
	check(c.dodging and c.dodge_direction.z > 0.99, "rolls right")
	key(KEY_D, false)
	key(KEY_A, true)
	await tap(KEY_V)
	key(KEY_A, false)
	check(c.dodging and c.dodge_direction.z < -0.99, "and turns it into a roll to the left at once")
	check(c.stamina.value < 45.0, "for the price of two")
	# Space early in a roll.
	c.respawn(OPEN)
	await frames(4)
	key(KEY_W, true)
	await tap(KEY_V)
	check(c.dodging, "rolls forward")
	await tap(KEY_SPACE)
	check(not c.dodging and not c.is_on_floor(), "Space jumps out of the roll")
	check(c.get_horizontal_speed() > c.tuning.sprint_speed + 1.0 and c.get_horizontal_speed() < c.tuning.max_horizontal_speed + 0.01,
			"a bullet jump at %.1f m/s" % c.get_horizontal_speed())
	key(KEY_W, false)
	await seconds(1.0)
	# Out of a jump, sideways, and out of a slide.
	c.respawn(OPEN)
	await frames(4)
	await tap(KEY_SPACE)
	key(KEY_D, true)
	await frames()
	var before: float = c.global_position.z
	key(KEY_V, true)
	await frames()
	key(KEY_V, false)
	check(c.dodging and not c.is_on_floor(), "V dodges in the air")
	key(KEY_D, false)
	await seconds(1.0)
	check(c.is_on_floor() and not c.dodging and c.global_position.z - before > 4.0, "went %.1f m" % (c.global_position.z - before))
	c.respawn(OPEN)
	await frames(4)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await seconds(0.4)
	key(KEY_CTRL, true)
	await frames()
	check(c.sliding, "sliding before the dodge")
	key(KEY_V, true)
	await frames()
	key(KEY_V, false)
	check(c.dodging and not c.sliding, "V dodges out of a slide")
	for code: Key in [KEY_W, KEY_SHIFT, KEY_CTRL]:
		key(code, false)
	await seconds(1.0)
	check(not c.dodging and not c.crouching, "standing afterwards")


func _held() -> StringName:
	return me().weapons.current.def.id


func _weapons() -> void:
	print("weapons")
	var c: Character = me()
	var selector: WeaponSelector = app.session.controller.selector
	check(_held() == &"smg", "starts with the machine gun")
	button(MOUSE_BUTTON_LEFT, true)
	await seconds(0.5)
	button(MOUSE_BUTTON_LEFT, false)
	await frames()
	var left: int = c.weapons.current.magazine
	check(left <= 36, "full auto while held, %d left" % left)
	await wheel(1)
	check(selector.is_open and selector.highlighted.def.id == &"pistol" and _held() == &"smg", "wheel moves the highlight only")
	await shot("selector")
	button(MOUSE_BUTTON_LEFT, true)
	await seconds(0.5)
	check(_held() == &"pistol" and not selector.is_open, "click confirms")
	check(c.weapons.get_weapon(&"smg").magazine == left and c.weapons.current.magazine == 15, "and does not shoot")
	button(MOUSE_BUTTON_LEFT, false)
	await frames()
	for i: int in 3:
		button(MOUSE_BUTTON_LEFT, true)
		await frames()
		button(MOUSE_BUTTON_LEFT, false)
		await seconds(0.25)
	check(c.weapons.current.magazine == 12, "three clicks, three pistol shots (%d left)" % c.weapons.current.magazine)
	await tap(KEY_3)
	check(selector.is_open and selector.highlighted.def.id == &"katana", "3 highlights the katana")
	await click_at(Vector2(640, 360))
	await seconds(0.4)
	check(_held() == &"katana", "katana in hand")
	var swings: Array[int] = [0]
	var count: Callable = func(_w: WeaponInstance) -> void: swings[0] += 1
	c.melee_swung.connect(count)
	button(MOUSE_BUTTON_LEFT, true)
	await seconds(0.15)
	await shot("katana_swing")
	button(MOUSE_BUTTON_LEFT, false)
	await seconds(0.4)
	c.melee_swung.disconnect(count)
	check(swings[0] == 1, "one swing, got %d" % swings[0])
	await tap(KEY_Q)
	check(_held() == &"pistol", "Q goes back to the pistol")
	await tap(KEY_1)
	await seconds(selector.timeout_sec + 0.2)
	check(not selector.is_open and _held() == &"pistol", "the selector times out without switching")
	await tap(KEY_1)
	await click_at(Vector2(640, 360))
	await seconds(0.5)
	check(_held() == &"smg", "back to the machine gun")
	await tap(KEY_R)
	check(c.weapons.is_reloading(), "R reloads")
	await seconds(c.weapons.current.def.reload_time + 0.2)
	check(c.weapons.current.magazine == 40, "magazine full")


## The right mouse button with each weapon, by itself and against sprint, reload and the toggle option.
func _iron_sights() -> void:
	print("iron sights")
	var c: Character = me()
	var rig: PlayerController = app.session.controller
	var hip_fov: float = UserSettings.fov
	c.respawn(OPEN)
	await seconds(0.6)
	for id: StringName in [&"smg", &"pistol"]:
		if _held() != id:
			await tap(KEY_2)
			await click_at(Vector2(640, 360))
			await seconds(0.5)
		check(_held() == id and absf(rig.camera.fov - hip_fov) < 0.01, "%s at the hip" % id)
		var hip: float = c.weapons.get_spread_deg()
		button(MOUSE_BUTTON_RIGHT, true)
		await seconds(0.3)
		check(c.weapons.aim.progress == 1.0 and rig.camera.fov < hip_fov - 8.0, "%s: right mouse zooms to %.1f" % [id, rig.camera.fov])
		check(c.weapons.get_spread_deg() < hip * 0.5, "%s: tighter spread" % id)
		await shot("aim_%s" % id)
		var yaw: float = c.yaw
		await look(Vector2(200, 0))
		var turned: float = wrapf(yaw - c.yaw, -PI, PI) / deg_to_rad(200 * UserSettings.mouse_sensitivity * 0.022)
		check(absf(turned - 1.0 / c.weapons.current.def.aim_zoom) < 0.01, "%s: the mouse turns %.2f times as far" % [id, turned])
		await look(Vector2(-200, 0))
		var left: int = c.weapons.current.magazine
		button(MOUSE_BUTTON_LEFT, true)
		await seconds(0.2)
		button(MOUSE_BUTTON_LEFT, false)
		await frames()
		check(c.weapons.current.magazine < left and c.weapons.aim.progress == 1.0, "%s: fires from the sights" % id)
		await tap(KEY_R)
		await seconds(0.2)
		check(c.weapons.is_reloading() and c.weapons.aim.progress == 0.0, "%s: a reload lowers them" % id)
		await seconds(c.weapons.current.def.reload_time + 0.2)
		check(not c.weapons.is_reloading() and c.weapons.aim.progress == 1.0, "%s: and they come back" % id)
		button(MOUSE_BUTTON_RIGHT, false)
		await seconds(0.3)
		check(c.weapons.aim.progress == 0.0 and absf(rig.camera.fov - hip_fov) < 0.01, "%s: letting go lowers them" % id)
	button(MOUSE_BUTTON_RIGHT, true)
	key(KEY_W, true)
	await seconds(0.5)
	check(c.get_horizontal_speed() < c.tuning.run_speed * 0.9, "slower in the sights, %.1f m/s" % c.get_horizontal_speed())
	key(KEY_SHIFT, true)
	await seconds(0.4)
	check(c.sprinting and c.weapons.aim.progress == 0.0, "sprint wins")
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await seconds(0.3)
	check(c.weapons.aim.progress == 1.0, "back after the sprint")
	await tap(KEY_3)
	await click_at(Vector2(640, 360))
	await seconds(0.5)
	check(_held() == &"katana" and c.weapons.aim.progress == 0.0, "nothing with the katana")
	button(MOUSE_BUTTON_RIGHT, false)
	await frames()
	await tap(KEY_1)
	await click_at(Vector2(640, 360))
	await seconds(0.6)
	UserSettings.set_value(&"aim_toggle", true)
	button(MOUSE_BUTTON_RIGHT, true)
	await frames()
	button(MOUSE_BUTTON_RIGHT, false)
	await seconds(0.3)
	check(c.weapons.aim.progress == 1.0, "toggle: one click and they stay up")
	button(MOUSE_BUTTON_RIGHT, true)
	await frames()
	button(MOUSE_BUTTON_RIGHT, false)
	await seconds(0.3)
	check(c.weapons.aim.progress == 0.0, "toggle: another and they are down")
	UserSettings.set_value(&"aim_toggle", false)


## Swaps for the rifle on a pad with E, and back and forth with the machine gun that is left there, and shoots an enemy through the scope.
func _pickup_and_scope() -> void:
	print("pickup and scope")
	var c: Character = me()
	var hud: Hud = app.session.controller.hud
	var camera: Camera3D = app.session.controller.camera
	var handler: WeaponHandler = c.weapons
	var pad: WeaponPickup = WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.get_parent().name == "pickup_01")[0]
	check(pad.def.id == &"sniper" and WeaponPickup.all.all(func(p: WeaponPickup) -> bool: return p.available), "the rifle's pad and all the others, ready")
	var spot: Vector3 = pad.global_position
	var line: Vector3 = _open_line(c, spot, 3.0)
	c.respawn(Transform3D(Basis.looking_at(-line), spot + line * 3.0 + Vector3.UP * 0.1))
	await seconds(0.3)
	check(hud.use_prompt.text.is_empty(), "no prompt from 3 m away")
	key(KEY_W, true)
	for i: int in 60:
		await get_tree().physics_frame
		if pad.is_underfoot(c):
			break
	key(KEY_W, false)
	await seconds(0.5)
	check(_held() == &"smg" and pad.available, "walking onto it changes nothing")
	check(hud.use_prompt.text == "SWAP FOR SNIPER RIFLE", "but the HUD offers it")
	await shot("pickup")
	var rounds: int = handler.current.get_rounds()
	await tap(KEY_E)
	check(_held() == &"sniper" and not pad.available and handler.weapons.size() == 3, "E: rifle in hand")
	check(hud.pickup_notice.is_showing(), "the HUD says so")
	var lying: Array[WeaponPickup] = WeaponPickup.get_drops()
	check(lying.size() == 1 and lying[0].def.id == &"smg" and lying[0].get_rounds() == rounds, "the machine gun is on the ground")
	await tap(KEY_E)
	check(_held() == &"sniper" and hud.use_prompt.text.is_empty(), "E again at once: the machine gun cannot be taken back yet")
	await seconds(WeaponPickup.TUNING.retake_delay_sec)
	check(hud.use_prompt.text == "SWAP FOR MACHINE GUN", "a moment later it is offered")
	await tap(KEY_E)
	check(_held() == &"smg" and handler.current.get_rounds() == rounds, "and E brings it back")
	await seconds(WeaponPickup.TUNING.retake_delay_sec)
	await tap(KEY_E)
	check(_held() == &"sniper", "and the rifle once more")
	await tap(KEY_2)
	await click_at(Vector2(640, 360))
	await seconds(0.4)
	check(_held() == &"pistol", "to the pistol")
	await tap(KEY_1)
	await click_at(Vector2(640, 360))
	await seconds(0.8)
	check(_held() == &"sniper" and c.weapons.current.magazine == 4, "1 and a click bring it back, unfired")
	button(MOUSE_BUTTON_RIGHT, true)
	await seconds(0.4)
	check(hud.scope_overlay.get_progress() == 1.0 and camera.fov < UserSettings.fov / 3.0, "scoped in, %.1f degrees" % camera.fov)
	check(c.weapons.get_spread_deg() == 0.0, "no spread standing still")
	var ahead: Vector3 = _open_line(c, c.global_position, 25.0)
	var victim: Character = _enemy()
	victim.respawn(Transform3D(Basis.looking_at(-ahead), c.global_position + ahead * 25.0 + Vector3.UP * 0.1))
	victim.end_spawn_protection()
	await seconds(0.3)
	await _look_at(c, victim.get_head_position())
	await shot("scope")
	button(MOUSE_BUTTON_LEFT, true)
	await frames()
	button(MOUSE_BUTTON_LEFT, false)
	await frames()
	check(not victim.alive and c.kills == 1, "one shot to the head at 25 m")
	check(c.weapons.aim.progress == 1.0 and c.weapons.current.magazine == 3, "the scope stays up")
	button(MOUSE_BUTTON_RIGHT, false)
	await seconds(0.4)
	check(hud.scope_overlay.get_progress() == 0.0 and absf(camera.fov - UserSettings.fov) < 0.01, "and comes down")
	c.respawn(OPEN)
	await frames(4)


func _hammer() -> void:
	print("hammer")
	var c: Character = me()
	var hud: Hud = app.session.controller.hud
	var pad: WeaponPickup = WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return not p.dropped and p.def.id == &"hammer")[0]
	var spot: Vector3 = pad.global_position
	c.respawn(Transform3D(Basis.looking_at(-_open_line(c, spot, 3.0)), spot + Vector3.UP * 0.1))
	await seconds(0.4)
	check(hud.use_prompt.text == "SWAP FOR SHOCK HAMMER", "the HUD offers it")
	await tap(KEY_E)
	check(c.weapons.get_weapon(&"hammer") != null and c.weapons.get_weapon(&"katana") == null and not pad.available, "E: the katana makes way for it")
	await tap(KEY_3)
	await click_at(Vector2(640, 360))
	await seconds(0.8)
	check(_held() == &"hammer" and c.weapons.current.magazine == 5, "3 and a click: in hand, five charges")
	var ahead: Vector3 = _open_line(c, c.global_position, 6.0)
	var others: Array[Character] = []
	for other: Character in Game.characters:
		if other.team != c.team and others.size() < 2:
			others.append(other)
	var kills: int = c.kills
	for i: int in 2:
		others[i].respawn(Transform3D(Basis.looking_at(-ahead), c.global_position + ahead * (1.7 + 2.2 * i) + Vector3.UP * 0.1))
		others[i].end_spawn_protection()
	await _look_at(c, others[0].get_aim_point())
	var from: float = others[1].global_position.distance_to(c.global_position)
	await click_at(Vector2(640, 360))
	await seconds(0.45)
	check(not others[0].alive and c.kills == kills + 1, "smashed the one in front")
	await shot("hammer")
	check(others[1].alive and others[1].health == 66.0, "the shockwave took a third off the other: %.0f" % others[1].health)
	await seconds(0.5)
	check(others[1].global_position.distance_to(c.global_position) > from + 1.5, "and threw them %.1f m" % (others[1].global_position.distance_to(c.global_position) - from))
	check(c.weapons.current.magazine == 4, "one charge used")
	c.weapons.current.magazine = 1
	await click_at(Vector2(640, 360))
	await seconds(1.2)
	check(_held() == &"smg" and c.weapons.get_weapon(&"hammer") != null, "the last charge spent: the machine gun comes up, the hammer stays")
	await tap(KEY_3)
	await click_at(Vector2(640, 360))
	await seconds(0.8)
	check(_held() == &"hammer" and c.weapons.current.is_depleted(), "3 and a click bring it back, spent")
	var fallen: Character = _enemy()
	fallen.respawn(Transform3D(Basis.IDENTITY, c.global_position + ahead * 2.0 + Vector3.UP * 0.1))
	await frames(4)
	var katana: WeaponDef = load("res://game/weapons/defs/katana.tres")
	var chance: float = katana.death_drop_chance
	katana.death_drop_chance = 1.0
	fallen.kill()
	katana.death_drop_chance = chance
	for drop: WeaponPickup in WeaponPickup.get_drops():
		if drop.def.id == &"katana" and drop.global_position.distance_to(c.global_position) < 4.0:
			c.respawn(Transform3D(c.global_basis, drop.global_position + Vector3.UP * 0.1))
			c.weapons.weapons.erase(c.weapons.get_weapon(&"katana"))
			break
	await seconds(0.3)
	check(hud.use_prompt.text == "SWAP FOR KATANA", "a dead enemy's katana is offered: %s" % hud.use_prompt.text)
	await tap(KEY_E)
	check(c.weapons.get_weapon(&"katana") != null, "E takes it")
	await tap(KEY_1)
	await click_at(Vector2(640, 360))
	c.respawn(OPEN)
	await frames(4)


## A level direction from `from` with nothing in the way for `length` metres and floor at the end of it.
func _open_line(c: Character, from: Vector3, length: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = c.get_world_3d().direct_space_state
	for i: int in 180:
		var line: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 180.0)
		var end: Vector3 = from + line * length
		var clear: bool = true
		for height: float in [0.3, 1.0, 1.6]:
			for side: float in [-0.5, 0.5]:
				var off: Vector3 = Vector3.UP * height + line.cross(Vector3.UP) * side
				clear = clear and space.intersect_ray(PhysicsRayQueryParameters3D.create(from + off, end + off, Layers.WORLD)).is_empty()
		if clear and not space.intersect_ray(PhysicsRayQueryParameters3D.create(end + Vector3.UP, end + Vector3.DOWN * 0.2, Layers.WORLD)).is_empty():
			return line
	check(false, "an open line of %.0f m from %s" % [length, from])
	return Vector3.FORWARD


## Turns the player with mouse counts until the crosshair is on `point`.
func _look_at(c: Character, point: Vector3) -> void:
	var to: Vector3 = point - c.get_eye_position()
	var per_count: float = deg_to_rad(UserSettings.mouse_sensitivity * 0.022) / (c.weapons.current.def.aim_zoom if c.weapons.aim.progress == 1.0 else 1.0)
	await look(Vector2(wrapf(c.yaw - atan2(-to.x, -to.z), -PI, PI),
			c.pitch - atan2(to.y, Vector2(to.x, to.z).length())) / per_count)


func _scoreboard_and_pause() -> void:
	print("scoreboard and pause")
	var board: Scoreboard = app.session.find_children("*", "Scoreboard", true, false)[0] as Scoreboard
	key(KEY_TAB, true)
	await frames()
	check(board.visible and get_viewport().gui_get_focus_owner() == null, "Tab shows the scoreboard and focuses nothing")
	await shot("scoreboard")
	key(KEY_TAB, false)
	await frames()
	check(not board.visible, "and hides it")
	var clock: float = Game.time_left
	await tap(KEY_ESCAPE)
	on_screen(&"pause")
	clock = Game.time_left
	var yaw: float = me().yaw
	var ammo: int = me().weapons.current.magazine
	await look(Vector2(300, 0))
	await click_at(Vector2(40, 40))
	key(KEY_W, true)
	await seconds(0.3)
	key(KEY_W, false)
	check(me().yaw == yaw and me().weapons.current.magazine == ammo and Game.time_left == clock, "nothing gets through while paused")
	await shot("pause")
	await press("SETTINGS")
	on_screen(&"pause_settings")
	await tap(KEY_ESCAPE)
	on_screen(&"pause")
	await press("RESUME")
	on_screen(&"match")
	await seconds(0.2)
	check(me().weapons.current.magazine == ammo and Game.time_left < clock, "resuming does not shoot")
	app.on_focus_lost()
	await frames()
	on_screen(&"pause")
	await tap(KEY_ESCAPE)
	on_screen(&"match")
	MouseCapture.set_captured(false)
	button(MOUSE_BUTTON_LEFT, true)
	await seconds(0.2)
	check(MouseCapture.is_captured() and me().weapons.current.magazine == ammo, "a click takes the pointer back without shooting")
	button(MOUSE_BUTTON_LEFT, false)
	await frames()


func _enemy() -> Character:
	return Game.get_living_enemies(me().team)[0]


func _death_and_respawn() -> void:
	print("death and respawn")
	var c: Character = me()
	c.end_spawn_protection()
	button(MOUSE_BUTTON_LEFT, true)
	await frames()
	c.take_damage(500.0, _enemy(), &"smg", true)
	await frames()
	check(not c.alive and c.deaths == 1, "dead")
	await seconds(0.5)
	await shot("death")
	var yaw: float = c.yaw
	await look(Vector2(300, 0))
	await wheel(1)
	check(c.yaw == yaw and not app.session.controller.selector.is_open, "input ignored while dead")
	check(MouseCapture.is_captured(), "mouse stays captured while dead")
	await seconds(Game.config.respawn_delay_sec)
	check(c.alive and c.health == 100.0, "respawned")
	await seconds(0.3)
	check(c.weapons.current.magazine == 40, "a trigger held through the respawn does not fire")
	button(MOUSE_BUTTON_LEFT, false)
	await frames()
	check(c.global_position.x < -38.0, "in the own yard: %s" % c.global_position)


## Kills enemies placed in front of the player, aiming with mouse counts and shooting with the button.
func _win_by_kills() -> void:
	print("kill limit")
	var c: Character = me()
	var before: int = c.kills
	c.respawn(OPEN)
	Game.config.kill_limit = Game.scores[c.team] + 2
	_stings.clear()
	for i: int in 2:
		var victim: Character = _enemy()
		var ahead: Vector3 = -c.global_basis.z
		victim.respawn(Transform3D(Basis.IDENTITY, c.global_position + ahead * 5.0))
		await frames(4)
		await _look_at(c, victim.get_aim_point())
		var began: float = Game.time_elapsed
		button(MOUSE_BUTTON_LEFT, true)
		for j: int in 200:
			await get_tree().physics_frame
			if not victim.alive:
				break
		check(not victim.alive and victim.deaths > 0, "shot enemy %d" % (i + 1))
		print("      kill took %.2f s" % (Game.time_elapsed - began))
		if i == 0:
			await shot("kill")
			button(MOUSE_BUTTON_LEFT, false)
			await seconds(0.5)
	await frames(3)
	check(c.kills == before + 2, "two more kills on the board, got %d" % (c.kills - before))
	on_screen(&"results")
	check(_stings == [&"victory"], "one result sting: %s" % [_stings])
	button(MOUSE_BUTTON_LEFT, false)
	await seconds(1.2)
	on_screen(&"results")
	await shot("results")


func _count_nodes() -> int:
	return get_tree().get_node_count()


func _rematches() -> void:
	print("rematches")
	var nodes: Array[int] = []
	var objects: Array[int] = []
	for i: int in REMATCHES:
		await press("REMATCH")
		await frames(6)
		on_screen(&"match")
		check(Game.scores == [0, 0] and Game.characters.size() == 16 and ambience_count() == 1, "fresh match %d" % i)
		nodes.append(_count_nodes())
		objects.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
		app.session.warmup_left = 0.01
		await seconds(4.0)
		Game.end_match()
		await seconds(1.0)
	print("      nodes %s, objects %s" % [nodes, objects])
	check(nodes.max() - nodes.min() <= 4, "node count is steady: %s" % [nodes])
	check(objects[-1] - objects[-2] < 400, "object count is steady: %s" % [objects])


func _back_to_menu() -> void:
	print("quit to menu and start again")
	await press("MAIN MENU")
	on_screen(&"main")
	await seconds(0.3)
	check(ambience_count() == 0 and Game.characters.is_empty() and Audio.current_music == &"menu", "nothing left of the match")
	await press("PLAY")
	await press("CHOOSE CHARACTER")
	await press("DEPLOY")
	await frames(6)
	on_screen(&"match")
	await tap(KEY_ESCAPE)
	on_screen(&"pause")
	await press("QUIT TO MENU")
	on_screen(&"main")
	check(not get_tree().paused, "not paused in the menu")
	await seconds(0.3)
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(orphans == 0, "no orphan nodes, got %d" % orphans)
