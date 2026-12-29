class_name PadSession
extends RefCounted
## The last part of the playthrough: from the main menu through a won match and back, with gamepad events only.

const DIRECTIONS: Dictionary[StringName, JoyButton] = {&"down": JOY_BUTTON_DPAD_DOWN, &"up": JOY_BUTTON_DPAD_UP,
		&"left": JOY_BUTTON_DPAD_LEFT, &"right": JOY_BUTTON_DPAD_RIGHT}

var _run: Node
var _app: App


func _init(e2e: Node) -> void:
	_run = e2e
	_app = e2e.app


func run() -> void:
	print("everything again by gamepad")
	await _menus()
	await _play()
	await _pause()
	await _win()
	await _leave()


func _tree() -> SceneTree:
	return _run.get_tree()


func _focus() -> Control:
	return _run.get_viewport().gui_get_focus_owner()


func _find(text: String) -> Button:
	for node: Node in _app._menu.find_children("*", "Button", true, false):
		if (node as Button).text == text and (node as Button).is_visible_in_tree():
			return node
	return null


## Walks the focus to a control with the D-pad, the way it lies.
func _go_to(target: Control, what: String) -> void:
	for i: int in 30:
		if _focus() == target:
			break
		var from: Rect2 = _focus().get_global_rect()
		var to: Rect2 = target.get_global_rect()
		var way: StringName = &"right" if to.position.x > from.position.x else &"left"
		if to.position.y >= from.end.y:
			way = &"down"
		elif to.end.y <= from.position.y:
			way = &"up"
		await _run.pad_tap(DIRECTIONS[way])
	_run.check(_focus() == target and target.has_focus(true), "the D-pad gets to %s on screen %s" % [what, _app.screen])


func press(text: String) -> void:
	var button: Button = _find(text)
	_run.check(button != null, "button %s on screen %s" % [text, _app.screen])
	if button != null:
		await _go_to(button, text)
		await _run.pad_tap(JOY_BUTTON_A)


func _menus() -> void:
	await _run.pad_tap(JOY_BUTTON_DPAD_UP)
	await press("SETTINGS")
	_run.on_screen(&"settings")
	await press("CONTROLLER")
	await press("CONTROLS")
	await _run.pad_tap(JOY_BUTTON_B)
	_run.on_screen(&"main")
	await press("PLAY")
	await press("50")
	_run.check(_app.options[&"kill_limit"] == 50, "kill limit chosen")
	await press("HARD")
	await press("AMBER")
	_run.check(_app.options[&"difficulty"] == MatchConfig.Difficulty.HARD and _app.options[&"team"] == 1, "skill and team chosen")
	await press("CHOOSE CHARACTER")
	var card: Button = (_app._menu as CharacterSelect).cards[&"male"]
	await _go_to(card, "the male avatar")
	await _run.pad_tap(JOY_BUTTON_A)
	_run.check(_app.options[&"avatar"] == &"male", "male avatar chosen")
	await press("DEPLOY")
	await _run.frames(6)
	_run.on_screen(&"match")


func _play() -> void:
	var c: Character = _run.me()
	var yaw: float = c.yaw
	_run.pad_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _run.seconds(0.2)
	_run.pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _run.frames()
	_run.check(absf(angle_difference(yaw, c.yaw)) > 0.2, "looking about in the countdown")
	_app.session.warmup_left = 0.01
	await _run.frames(4)
	_app.session._set_brains_enabled(false)
	c.respawn(_run.OPEN)
	await _run.frames(4)
	_run.pad_axis(JOY_AXIS_LEFT_Y, -1.0)
	await _run.frames()
	await _run.pad_tap(JOY_BUTTON_LEFT_STICK)
	await _run.seconds(0.4)
	_run.check(c.sprinting, "sprinting")
	await _run.pad_tap(JOY_BUTTON_B)
	_run.check(c.sliding, "sliding")
	await _run.pad_tap(JOY_BUTTON_A)
	_run.check(not c.is_on_floor(), "jumping out of it")
	await _run.pad_tap(JOY_BUTTON_LEFT_SHOULDER)
	_run.check(c.dodging, "dodging in the air")
	_run.pad_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _run.seconds(1.0)
	var board: Control = _app.session.find_children("*", "Scoreboard", true, false)[0]
	_run.pad_button(JOY_BUTTON_BACK, true)
	await _run.frames()
	_run.check(board.visible, "BACK shows the scoreboard")
	_run.pad_button(JOY_BUTTON_BACK, false)
	await _run.frames()
	_run.check(not board.visible, "and hides it")


func _pause() -> void:
	await _run.pad_tap(JOY_BUTTON_START)
	_run.on_screen(&"pause")
	await press("SETTINGS")
	await _run.pad_tap(JOY_BUTTON_B)
	_run.on_screen(&"pause")
	await press("RESUME")
	_run.on_screen(&"match")


## Turns with the right stick until the crosshair is on `point`, as a thumb would.
func _aim_at(c: Character, point: Vector3) -> float:
	var off: Vector2 = Vector2.INF
	for i: int in 200:
		var to: Vector3 = point - c.get_eye_position()
		var view: Vector2 = _app.session.controller.get_view()
		off = Vector2(angle_difference(atan2(-to.x, -to.z), view.x), atan2(to.y, Vector2(to.x, to.z).length()) - view.y)
		if off.length() < 0.02:
			break
		var push: Vector2 = off.normalized() * clampf(off.length() * 3.0, 0.3, 1.0)
		_run.pad_axis(JOY_AXIS_RIGHT_X, push.x)
		_run.pad_axis(JOY_AXIS_RIGHT_Y, -push.y)
		await _tree().process_frame
	_run.pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	_run.pad_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _run.frames()
	return off.length()


func _win() -> void:
	var c: Character = _run.me()
	c.respawn(_run.OPEN)
	await _run.seconds(0.6)
	Game.config.kill_limit = Game.scores[c.team] + 2
	var ahead: Vector3 = -c.global_basis.z
	for i: int in 2:
		var victim: Character = _run._enemy()
		victim.respawn(Transform3D(Basis.IDENTITY, c.global_position + ahead * 6.0 + ahead.cross(Vector3.UP) * (0.7 - 1.4 * i)))
		victim.end_spawn_protection()
		await _run.frames(4)
		_run.pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		var off: float = await _aim_at(c, victim.get_aim_point())
		_run.check(off < 0.04, "the stick finds enemy %d: %.3f" % [i + 1, off])
		_run.pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		for j: int in 200:
			await _tree().physics_frame
			if not victim.alive:
				break
		_run.check(not victim.alive, "shot enemy %d: health %.0f, %d rounds left, holds %s, protected %s, sees them %s" % [i + 1, victim.health, c.weapons.current.magazine, c.weapons.current.def.id, victim.is_spawn_protected(), c.has_line_of_sight(victim.get_aim_point())])
		_run.pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		_run.pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		await _run.frames()
	await _run.frames(3)
	_run.on_screen(&"results")


func _leave() -> void:
	await _run.seconds(1.0)
	await press("REMATCH")
	await _run.frames(6)
	_run.on_screen(&"match")
	await _run.pad_tap(JOY_BUTTON_START)
	await press("QUIT TO MENU")
	_run.on_screen(&"main")
	_run.check(not _tree().paused and Game.characters.is_empty(), "nothing left of the match")
