extends TestBase
## Iron sights: which weapons have them, what they change, what lowers them, that they leave air movement
## and the bots alone, and that the sight picture is centred with nothing cut off by the camera.

const GUNS: Array[StringName] = [&"smg", &"pistol"]
const HIGH: Vector3 = Vector3(100, 50, 0)
const NEAR: float = 0.05
## The male helmet, metres.
const HEAD_WIDTH: float = 0.219
const ASPECT: float = 16.0 / 9.0


func _exit_tree() -> void:
	UserSettings.aim_toggle = false
	Input.action_release(&"aim")


func _rig(c: Character) -> PlayerController:
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.set_physics_process(false)
	return rig


func _button(rig: PlayerController, down: bool) -> void:
	if down:
		Input.action_press(&"aim")
		var event: InputEventAction = InputEventAction.new()
		event.action = &"aim"
		event.pressed = true
		rig._unhandled_input(event)
	else:
		Input.action_release(&"aim")


## The controller and then its character, as in the game.
func _tick(rig: PlayerController, ticks: int = 1) -> void:
	for i: int in ticks:
		rig._physics_process(DT)
		step([rig.character], 1)


func _raise(c: Character) -> void:
	c.intent.aim = true
	step([c], seconds(c.weapons.current.def.aim_in_time) + 1)
	check(c.weapons.aim.progress == 1.0, "%s: sights up" % c.weapons.current.def.id)


## A long floor far above the test level.
func _plank() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(200, 1, 200)
	body.add_child(shape)
	body.position = HIGH
	add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame


func test_guns_aim_on_the_press_tick_and_the_katana_never() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	for id: StringName in GUNS:
		equip(c, id)
		var def: WeaponDef = c.weapons.current.def
		c.intent.aim = true
		step([c], 1)
		check(c.weapons.aim.active and c.weapons.aim.progress > 0.0, "%s: starts on the tick of the press" % id)
		step([c], seconds(def.aim_in_time))
		check(c.weapons.aim.progress == 1.0, "%s: up after %.2f s" % [id, def.aim_in_time])
		c.intent.aim = false
		step([c], 1)
		check(c.weapons.aim.progress < 1.0, "%s: lowers on the tick of the release" % id)
		step([c], seconds(def.aim_out_time))
		check(c.weapons.aim.progress == 0.0 and def.aim_out_time < def.aim_in_time, "%s: down, faster than up" % id)
	equip(c, &"katana")
	c.intent.aim = true
	step([c], 30)
	check(c.weapons.aim.progress == 0.0 and not c.weapons.aim.active and c.get_interpolated_zoom() == 1.0, "nothing happens with the katana")
	check(WeaponDef.new().can_aim, "a new gun has sights by default")


func test_spread_tightens_with_progress_and_returns() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	for id: StringName in GUNS:
		equip(c, id)
		var def: WeaponDef = c.weapons.current.def
		var hip: float = c.weapons.get_spread_deg()
		check_near(hip, def.spread_base, 0.0001, "%s: spread at the hip is unchanged" % id)
		c.intent.aim = true
		step([c], 3)
		check_near(c.weapons.get_spread_deg(), hip * lerpf(1.0, def.aim_spread_scale, c.weapons.aim.progress), 0.0001, "%s: blends" % id)
		check(c.weapons.get_spread_deg() < hip, "%s: tighter on the way up" % id)
		_raise(c)
		check_near(c.weapons.get_spread_deg(), hip * def.aim_spread_scale, 0.0001, "%s: spread in the sights" % id)
		c.intent.aim = false
		step([c], 20)
		check_near(c.weapons.get_spread_deg(), hip, 0.0001, "%s: spread returns" % id)


func test_fires_while_the_sights_go_up() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	step([c], 40)
	c.intent.aim = true
	c.intent.fire = true
	step([c], 1)
	check(c.weapons.current.magazine == 39 and c.weapons.aim.progress < 0.5, "fires on the tick that aiming starts")


func test_view_zooms_and_the_mouse_slows_to_match() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var rig: PlayerController = _rig(c)
	for id: StringName in GUNS:
		equip(c, id)
		rig._update_camera(0.0)
		check_near(rig.camera.fov, rig.tuning.camera_fov, 0.01, "%s: field of view at the hip" % id)
		var hip_tan: float = tan(deg_to_rad(rig.camera.fov) * 0.5)
		var before: float = rig.get_view().x
		rig.look(Vector2(100, 0))
		var hip_turn: float = before - rig.get_view().x
		_raise(c)
		step([c], 1)
		rig._update_camera(0.0)
		check(rig.camera.fov < rig.tuning.camera_fov - 8.0, "%s: narrower, %.1f deg" % [id, rig.camera.fov])
		before = rig.get_view().x
		rig.look(Vector2(100, 0))
		var turn: float = before - rig.get_view().x
		check_near(turn / hip_turn, tan(deg_to_rad(rig.camera.fov) * 0.5) / hip_tan, 0.0001, "%s: same rate on the screen" % id)
		c.intent.aim = false
		step([c], 20)
		rig._update_camera(0.0)
		check_near(rig.camera.fov, rig.tuning.camera_fov, 0.01, "%s: field of view returns" % id)


func test_ground_speed_drops_and_returns() -> void:
	await _plank()
	var c: Character = spawn(HIGH + Vector3(0, 0.55, 60))
	for id: StringName in GUNS:
		equip(c, id)
		c.intent.move = Vector2(0, 1)
		step([c], 64)
		check_near(c.get_horizontal_speed(), c.tuning.run_speed, 0.05, "%s: runs" % id)
		c.intent.aim = true
		step([c], 96)
		check_near(c.get_horizontal_speed(), c.tuning.run_speed * c.weapons.current.def.aim_speed_scale, 0.05, "%s: aimed walk" % id)
		c.intent.crouch = true
		step([c], 96)
		check(c.weapons.aim.progress == 1.0, "aims while crouching")
		check_near(c.get_horizontal_speed(), c.tuning.crouch_speed, 0.05, "%s: a crouch walk is no slower" % id)
		c.intent.crouch = false
		c.intent.aim = false
		step([c], 96)
		check_near(c.get_horizontal_speed(), c.tuning.run_speed, 0.05, "%s: runs again" % id)


func test_sprint_wins_and_sights_come_back() -> void:
	await _plank()
	var c: Character = spawn(HIGH + Vector3(0, 0.55, 60))
	_raise(c)
	c.intent.sprint = true
	step([c], 10)
	check(c.weapons.aim.progress == 1.0, "Shift without moving forward is no sprint")
	c.intent.move = Vector2(0, 1)
	step([c], 1)
	check(not c.weapons.aim.active and c.weapons.aim.progress < 1.0, "sprint lowers the sights at once")
	step([c], 96)
	check(c.sprinting and c.weapons.aim.progress == 0.0, "sprints")
	check_near(c.get_horizontal_speed(), c.tuning.sprint_speed, 0.05, "at full speed with aim held")
	c.intent.crouch = true
	step([c], 12)
	check(c.sliding and c.weapons.aim.progress == 1.0, "aims in a slide, sprint still held")
	c.intent.crouch = false
	step([c], 64)
	c.intent.sprint = false
	step([c], 1)
	check(c.weapons.aim.active, "back on the tick sprint is let go")


func test_dodge_reload_and_switch_lower_the_sights() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	_raise(c)
	c.intent.dodge = true
	step([c], 1)
	check(c.dodging and not c.weapons.aim.active, "a roll lowers them")
	step([c], 10)
	check(c.weapons.aim.progress == 0.0, "all the way")
	while c.dodging:
		step([c], 1)
	check(c.weapons.aim.active, "back on the tick the roll ends")
	_raise(c)
	c.weapons.current.magazine = 5
	c.intent.reload = true
	step([c], 1)
	check(c.weapons.is_reloading() and not c.weapons.aim.active, "a reload starts from the sights and lowers them")
	step([c], 20)
	check(c.weapons.is_reloading() and c.weapons.aim.progress == 0.0, "down for the reload")
	while c.weapons.is_reloading():
		step([c], 1)
	check(c.weapons.aim.active and c.weapons.current.magazine == 40, "back when it is done")
	_raise(c)
	c.intent.select_weapon = &"pistol"
	step([c], 1)
	check(not c.weapons.aim.active and c.weapons.aim.weapon.id == &"smg", "a switch lowers the old sights")
	step([c], 20)
	check(c.weapons.aim.active and c.weapons.aim.weapon.id == &"pistol", "and raises the new ones")
	c.intent.select_weapon = &"katana"
	step([c], 20)
	check(c.weapons.aim.progress == 0.0, "none on the katana")
	c.intent.select_weapon = &"smg"
	step([c], 1)
	check(c.weapons.aim.active, "nothing to lower: up from the first tick")


func test_hold_and_toggle() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var rig: PlayerController = _rig(c)
	_button(rig, true)
	_tick(rig)
	check(c.weapons.aim.active, "hold: up on the next tick")
	_tick(rig, 10)
	c.weapons.current.magazine = 5
	c.weapons.start_reload()
	_tick(rig, seconds(c.weapons.current.def.reload_time) + 3)
	check(c.weapons.aim.active, "hold: back after a reload")
	_button(rig, false)
	_tick(rig)
	check(not c.weapons.aim.active, "hold: down with the button")
	_tick(rig, 20)
	UserSettings.aim_toggle = true
	_button(rig, true)
	_tick(rig)
	_button(rig, false)
	_tick(rig, 20)
	check(c.weapons.aim.progress == 1.0, "toggle: stays up")
	_button(rig, true)
	_tick(rig)
	check(not c.weapons.aim.active, "toggle: the next press lowers")
	_tick(rig, 20)
	check(not c.weapons.aim.active, "toggle: and holding that press changes nothing")
	_button(rig, false)
	_button(rig, true)
	_tick(rig, 10)
	_button(rig, false)
	c.weapons.current.magazine = 5
	c.weapons.start_reload()
	_tick(rig, seconds(c.weapons.current.def.reload_time) + 3)
	check(not c.weapons.is_reloading() and not c.weapons.aim.active, "toggle: a reload switches it off")
	_button(rig, true)
	_tick(rig, 2)
	_button(rig, false)
	check(c.weapons.aim.active, "toggle: on")
	rig.input_enabled = false
	rig.input_enabled = true
	_tick(rig)
	check(not c.weapons.aim.active, "toggle: off after input was switched off")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	check(click.is_action_pressed(&"aim") and InputMap.action_get_events(&"aim").size() == 1, "right mouse, and only that")


## Sprints, then strafe-hops with sprint held. Returns [top speed, end position, lowest aim after the first jump].
func _hop(aimed: bool) -> Array:
	var c: Character = spawn(HIGH + Vector3(-60, 0.55, 80))
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	c.intent.aim = aimed
	step([c], 64)
	var top: float = 0.0
	var lowest: float = 1.0
	for i: int in seconds(6.0):
		c.intent.jump = c.is_on_floor()
		var side: float = 1.0 if (i / 32) % 2 == 0 else -1.0
		if not c.is_on_floor():
			c.intent.move = Vector2(side, 0.2)
			c.intent.yaw = wrapf(c.intent.yaw - side * 0.02, -PI, PI)
		else:
			c.intent.move = Vector2(0, 1)
		step([c], 1)
		top = maxf(top, c.get_horizontal_speed())
		if i > 24:
			lowest = minf(lowest, c.weapons.aim.progress)
	var result: Array = [top, c.global_position, lowest]
	c.free()
	return result


func test_bunny_hops_are_untouched() -> void:
	await _plank()
	var hip: Array = _hop(false)
	var aimed: Array = _hop(true)
	print("      strafe hops: top %.2f m/s at the hip, %.2f in the sights" % [hip[0], aimed[0]])
	check(hip[0] > 9.6, "the hops do gain speed")
	check(is_equal_approx(hip[0], aimed[0]) and (hip[1] as Vector3).is_equal_approx(aimed[1]), "same path and speed while aiming: %s %s" % [hip, aimed])
	check(aimed[2] == 1.0, "sights stay up through landings with sprint held")
	check(hip[2] == 0.0, "and down when not asked for")


func test_bullet_jump_keeps_its_speed() -> void:
	await _plank()
	var runs: Array[Vector3] = []
	for aimed: bool in [false, true]:
		var c: Character = spawn(HIGH + Vector3(0, 0.55, 60))
		c.intent.aim = aimed
		step([c], 20)
		c.intent.move = Vector2(0, 1)
		c.intent.dodge = true
		step([c], 6)
		c.intent.jump = true
		step([c], 1)
		check(not c.dodging and c.weapons.aim.active == aimed, "out of the roll, sights %s" % aimed)
		step([c], 20)
		check(c.get_horizontal_speed() > 13.0, "bullet jump at %.1f m/s, aiming: %s" % [c.get_horizontal_speed(), aimed])
		runs.append(c.velocity)
		c.free()
	check(runs[0].is_equal_approx(runs[1]), "the same with aim held: %s" % [runs])


func test_the_dead_lower_their_sights() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	_raise(c)
	c.kill()
	step([c], 20)
	check(c.weapons.aim.progress == 0.0, "down")
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 12)))
	check(not c.intent.aim and c.weapons.aim.weapon == null, "fresh after a respawn")


func test_bots_never_aim() -> void:
	# Two bots shoot it out on real frames.
	await BotSim.wait_for_navigation(get_tree())
	var bots: Array[Character] = [spawn(Vector3(0, 0, 12), 0), spawn(Vector3(0, 0, 4), 1, 180.0)]
	var shots: Array[int] = [0]
	for bot: Character in bots:
		bot.set_physics_process(true)
		bot.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void: shots[0] += 1)
		bot.add_child(BotBrain.new())
	Game.start_match()
	var most: float = 0.0
	for i: int in seconds(4.0):
		await get_tree().physics_frame
		for bot: Character in bots:
			most = maxf(most, bot.weapons.aim.progress + float(bot.intent.aim))
	check(shots[0] > 5 and most == 0.0, "%d shots, none from the sights" % shots[0])


## The sights on the centre line, and over a whole raise, burst and reload no triangle of weapon or arms
## that the near plane cuts open inside the picture.
func test_sight_picture_is_centred_and_nothing_is_clipped() -> void:
	for avatar: StringName in [&"male", &"female"]:
		var c: Character = spawn(Vector3(0, 0, 12))
		c.avatar_id = avatar
		var rig: PlayerController = _rig(c)
		var view: Viewmodel = rig.viewmodel
		for id: StringName in GUNS + ([&"sniper", &"heavy_pistol", &"volt_rifle"] as Array[StringName]):
			if c.weapons.get_weapon(id) == null:
				var found: WeaponDef = WeaponDef.find(id)
				c.weapons.take(found, found.magazine_size, found.reserve_ammo)
			equip(c, id)
			for i: int in 3:
				view._process(0.1)
			var def: WeaponDef = c.weapons.current.def
			var what: String = "%s %s" % [avatar, id]
			c.intent.aim = true
			for i: int in 12:
				_check_view(c, view, what + " raising")
			check(view._arms.get_palm(0).distance_to(view._models[id].transform * def.right_hand_offset) < 0.001, what + ": right hand on the weapon")
			check(view._arms.get_palm(1).distance_to(view._models[id].transform * def.left_hand_offset) < 0.001, what + ": left hand on the weapon")
			for i: int in 24:
				c.intent.fire = def.automatic or i % 12 == 0
				_check_view(c, view, what + " firing")
			c.intent.fire = false
			c.intent.reload = true
			for i: int in 20:
				_check_view(c, view, what + " into the reload")
			step([c], seconds(def.reload_time * 0.8))
			for i: int in 30:
				_check_view(c, view, what + " out of the reload")
			if def.cycle_sound != null:
				c.intent.aim = false
				step([c], 20)
				c.intent.fire_pressed = true
				for i: int in seconds(def.fire_interval):
					_check_view(c, view, what + " working the bolt")
			c.intent.aim = false
			step([c], 20)
			view._models[id].position = Vector3(0, 0, -NEAR)
			check(not _find_cut(view._models[id], view).is_empty(), what + ": the check does find a cut")
		c.free()


## The hammer: the middle of the screen is free at rest, and in a whole smash, also in a slide and a roll, nothing is cut open.
func test_hammer_in_first_person() -> void:
	var hammer: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
	for avatar: StringName in [&"male", &"female"]:
		var c: Character = spawn(Vector3(0, 0, 18))
		c.avatar_id = avatar
		var rig: PlayerController = _rig(c)
		var view: Viewmodel = rig.viewmodel
		c.weapons.take(hammer, 5, 0)
		for i: int in 40:
			_check_view(c, view, avatar + " drawing")
		for i: int in 20:
			view._process(0.05)
		var clear: Array[Vector2] = []
		for x: float in [-0.3, -0.15, 0.0, 0.15, 0.3]:
			for y: float in [-0.12, 0.0, 0.2, 0.4]:
				clear.append(Vector2(x, y))
		check(_find_cover(view, hammer, clear).is_empty(), "%s: at rest %s" % [avatar, _find_cover(view, hammer, clear)])
		var model: Node3D = view._models[&"hammer"]
		var rest: Vector3 = model.transform * Vector3(0, 0, -0.62)
		for state: String in ["standing", "sliding", "rolling"]:
			c.weapons.current.magazine = 5
			c.global_position = Vector3(0, 0, 18)
			c.intent.move = Vector2(0, 0 if state == "standing" else 1)
			c.intent.sprint = state == "sliding"
			for i: int in 30:
				_check_view(c, view, avatar + " moving")
			c.intent.crouch = state == "sliding"
			c.intent.dodge = state == "rolling"
			c.intent.fire_pressed = true
			var top: float = -INF
			var heights: PackedFloat32Array = []
			for i: int in seconds(hammer.fire_interval):
				_check_view(c, view, "%s smashing, %s, tick %d" % [avatar, state, i])
				var head: Vector3 = model.transform * Vector3(0, 0, -0.62)
				top = maxf(top, head.y)
				heights.append(head.y)
				for side: int in 2:
					var grip: Vector3 = model.transform * (hammer.right_hand_offset if side == 0 else hammer.left_hand_offset)
					check(view._arms.get_palm(side).distance_to(grip) < 0.001, "%s: hand %d stays on the haft" % [avatar, side])
			var bottom: float = Array(heights).min()
			# It sinks a little further after the blow.
			var bottom_at: int = Array(heights).find_custom(func(y: float) -> bool: return y < bottom + 0.08)
			check(top > rest.y + 0.25 and bottom < rest.y - 0.15, "%s %s: from %.2f up to %.2f and down to %.2f" % [avatar, state, rest.y, top, bottom])
			check_near(bottom_at * DT, hammer.melee_hit_delay, 0.04, "%s %s: down when it hits" % [avatar, state])
			c.intent.crouch = false
			c.intent.move = Vector2.ZERO
			step([c], seconds(1.0))
		c.free()


func _check_view(c: Character, view: Viewmodel, what: String) -> void:
	step([c], 1)
	view._process(DT)
	if not view._arms.visible:
		return # Behind the scope picture.
	var cut: String = _find_cut(view._models[view._shown.id], view)
	if cut.is_empty():
		cut = _find_cut(view._arms, view)
	check(cut.is_empty(), "%s, aim %.2f: %s" % [what, c.weapons.aim.progress, cut])


## Aimed, the target is in the clear: the front post ends just below the centre, and nothing of the weapon or
## the arms is on the centre or above it, also while firing and turning. An enemy at 10 m shows from head to waist.
func test_nothing_covers_the_target() -> void:
	for avatar: StringName in [&"male", &"female"]:
		var c: Character = spawn(Vector3(0, 0, 12))
		c.avatar_id = avatar
		var rig: PlayerController = _rig(c)
		var view: Viewmodel = rig.viewmodel
		for id: StringName in GUNS + ([&"heavy_pistol", &"volt_rifle"] as Array[StringName]):
			if c.weapons.get_weapon(id) == null:
				var found: WeaponDef = WeaponDef.find(id)
				c.weapons.take(found, found.magazine_size, found.reserve_ammo)
			equip(c, id)
			_raise(c)
			step([c], 1)
			for i: int in 40:
				view._process(0.05)
			rig._update_camera(0.0)
			var def: WeaponDef = c.weapons.current.def
			var model: Node3D = view._models[id]
			var what: String = "%s %s" % [avatar, id]
			# Pixels of a picture 720 high, and world slopes, as slopes in the viewmodel's field of view.
			var half: float = tan(deg_to_rad(rig.tuning.viewmodel_fov) * 0.5)
			var pixel: float = half / 360.0
			var world: float = half / tan(deg_to_rad(rig.camera.fov) * 0.5)
			var tip: Vector3 = model.transform * def.sight_front
			check(absf(tip.x) < 0.0001 and tip.y / tip.z > pixel and tip.y / tip.z < pixel * 2.5, "%s: post ends %.2f pixels below the centre" % [what, tip.y / tip.z / pixel])
			var narrow: float = HEAD_WIDTH / 20.0 * world * 0.7
			if def.sight_opening != Vector2.ZERO:
				check(def.sight_post.size.x / -tip.z < narrow, "%s: post is narrower than a head at 20 m" % what)
				check(is_equal_approx(def.sight_post.end.y, def.sight_front.y), "%s: the post is cut at its top" % what)
			else:
				_check_uncut_sights(view, def, what, pixel, narrow)
			var cone: Array[Vector2] = _cone(HEAD_WIDTH * 0.5 / 20.0 * world, pixel)
			check(_find_cover(view, def, cone).is_empty(), "%s: %s" % [what, _find_cover(view, def, cone)])
			check(not _find_cover(view, def, [Vector2(0, -pixel * 3.0)]).is_empty(), "%s: the post itself is there" % what)
			var body: Array[Vector2] = []
			for x: float in [-0.25, -0.17, -0.08, 0.08, 0.17, 0.25]:
				for y: float in [0.15, 0.0, -0.15, -0.3, -0.45, -0.6, -0.7]:
					body.append(Vector2(x, y) / 10.0 * world)
			check(_find_cover(view, def, body).is_empty(), "%s: enemy at 10 m: %s" % [what, _find_cover(view, def, body)])
			# The first version: top of the post on the centre, and a solid rear sight.
			model.position.y += WeaponDef.SIGHT_GAP * -tip.z
			check(not _find_cover(view, def, cone).is_empty(), what + ": the check does find a post on the centre")
			if def.sight_opening != Vector2.ZERO:
				var solid: WeaponDef = def.duplicate() as WeaponDef
				solid.sight_opening = Vector2.ZERO
				check(not _find_cover(view, solid, body).is_empty(), what + ": the check does find a solid rear sight")
			else: # Nothing to switch off: with the notch up in the line of sight, its base has to be found.
				model.position.y += 0.04
				check(not _find_cover(view, def, body).is_empty(), what + ": the check does find a rear sight that is too high")
			for i: int in 30:
				c.intent.fire = def.automatic or i % 12 == 0
				view.add_look_delta(Vector2(0.05, 0.1 if i % 10 < 5 else -0.1))
				step([c], 1)
				view._process(DT)
				var cover: String = _find_cover(view, def, cone)
				check(cover.is_empty(), "%s firing, tick %d: %s" % [what, i, cover])
			c.intent.fire = false
			c.intent.aim = false
			step([c], 40)
		c.free()


func test_shots_go_to_the_centre_of_the_screen_at_the_hip_and_aimed() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var rig: PlayerController = _rig(c)
	var middle: Vector2 = get_viewport().get_visible_rect().size * 0.5
	for id: StringName in GUNS:
		equip(c, id)
		for aimed: bool in [false, true]:
			c.intent.aim = aimed
			step([c], 20)
			rig._update_camera(0.0)
			var at: Vector2 = rig.camera.unproject_position(rig.camera.global_position + c.get_aim_direction() * 20.0)
			check(at.distance_to(middle) < 0.05, "%s, aimed %s: %s of %s" % [id, aimed, at, middle])
			check((rig.hud.crosshair.size * 0.5).distance_to(middle) < 0.05, "crosshair on the centre")


## Directions (slopes) at the middle pixel and in the upper half of a disc around it.
func _cone(radius: float, pixel: float) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for x: float in [-0.5, 0.0, 0.5]:
		for y: float in [-0.5, 0.0, 0.5]:
			result.append(Vector2(x, y) * pixel)
	for ring: float in [0.33, 0.66, 1.0]:
		for i: int in 9:
			result.append(Vector2.from_angle(PI * i / 8.0) * radius * ring)
	return result


## Sights that are open without a cut: free space beside and above the front post, which stands in one piece down to the barrel.
func _check_uncut_sights(view: Viewmodel, def: WeaponDef, what: String, pixel: float, narrow: float) -> void:
	var beside: Array[Vector2] = [Vector2(-narrow, -pixel * 4.0) * Vector2(0.5, 1.0), Vector2(narrow, -pixel * 4.0) * Vector2(0.5, 1.0)]
	check(_find_cover(view, def, beside).is_empty(), "%s: post is narrower than a head at 20 m: %s" % [what, _find_cover(view, def, beside)])
	var around: Array[Vector2] = []
	for x: int in range(-60, 61, 6):
		for y: int in range(0, 121, 8):
			around.append(Vector2(x, y) * pixel)
	for x: int in range(-30, 31, 6):
		for y: int in [-8, -16, -24, -32]:
			if absi(x) > 6:
				around.append(Vector2(x, y) * pixel)
	check(_find_cover(view, def, around).is_empty(), "%s: free around the aim point: %s" % [what, _find_cover(view, def, around)])
	for y: int in range(3, 100):
		if _find_cover(view, def, [Vector2(0, -pixel * y)]).is_empty():
			check(false, "%s: a gap in the front post, %d pixels below the centre" % [what, y])
			return


## The first thing drawn in one of these directions.
func _find_cover(view: Viewmodel, def: WeaponDef, slopes: Array[Vector2]) -> String:
	var box: Rect2 = Rect2(slopes[0], Vector2.ZERO)
	for slope: Vector2 in slopes:
		box = box.expand(slope)
	var model: Node3D = view._models[def.id]
	var to_sights: Transform3D = def.get_sight_pose() * model.transform.affine_inverse()
	for root: Node3D in [model, view._arms]:
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh: MeshInstance3D = node as MeshInstance3D
			for surface: int in mesh.mesh.get_surface_count():
				var arrays: Array = mesh.mesh.surface_get_arrays(surface)
				var points: PackedVector3Array = _in_view(mesh, arrays, view)
				var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				for i: int in range(0, index.size(), 3):
					# In millimetres: the ray test takes triangles under some mm² in metres for edge-on.
					var a: Vector3 = points[index[i]] * 1000.0
					var b: Vector3 = points[index[i + 1]] * 1000.0
					var d: Vector3 = points[index[i + 2]] * 1000.0
					if _all_outside(a, b, d, box):
						continue
					for slope: Vector2 in slopes:
						var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3.ZERO, Vector3(slope.x, slope.y, -1.0), a, b, d)
						if hit == null or (hit as Vector3).z > -NEAR * 1000.0:
							continue
						if root != model or not _is_cut(def, to_sights * ((hit as Vector3) * 0.001)):
							return "%s covers %s" % [mesh.name, slope]
	return ""


func _all_outside(a: Vector3, b: Vector3, c: Vector3, box: Rect2) -> bool:
	return (a.y < box.position.y * -a.z and b.y < box.position.y * -b.z and c.y < box.position.y * -c.z) \
			or (a.y > box.end.y * -a.z and b.y > box.end.y * -b.z and c.y > box.end.y * -c.z) \
			or (a.x < box.position.x * -a.z and b.x < box.position.x * -b.z and c.x < box.position.x * -c.z) \
			or (a.x > box.end.x * -a.z and b.x > box.end.x * -b.z and c.x > box.end.x * -c.z)


## What `lit_viewmodel_sights.gdshader` discards with the sights up. `at`: view space with the weapon at rest.
func _is_cut(def: WeaponDef, at: Vector3) -> bool:
	return absf(at.x) < def.sight_opening.x * -at.z and at.y > -def.sight_opening.y * -at.z \
			and not (def.get_sight_pose() * def.sight_post).grow(0.0002).has_point(at)


## The first edge that crosses the near plane inside the picture.
func _find_cut(root: Node3D, view: Viewmodel) -> String:
	var half: float = NEAR * tan(deg_to_rad(preload("res://game/tuning/view.tres").viewmodel_fov) * 0.5)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		for surface: int in mesh.mesh.get_surface_count():
			var arrays: Array = mesh.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = _in_view(mesh, arrays, view)
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i: int in index.size():
				var a: Vector3 = points[index[i]]
				var b: Vector3 = points[index[i + 1 if i % 3 < 2 else i - 2]]
				if (a.z < -NEAR) == (b.z < -NEAR):
					continue
				var at: Vector3 = a.lerp(b, (-NEAR - a.z) / (b.z - a.z))
				if absf(at.x) < half * ASPECT and absf(at.y) < half:
					return "%s is cut open at %s" % [mesh.name, at]
	return ""


## Vertices in view space, skinned if the mesh is.
func _in_view(mesh: MeshInstance3D, arrays: Array, view: Viewmodel) -> PackedVector3Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var to_view: Transform3D = view.global_transform.affine_inverse()
	if mesh.skin == null:
		return to_view * mesh.global_transform * vertices
	var skeleton: Skeleton3D = mesh.get_node(mesh.skeleton) as Skeleton3D
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var each: int = bones.size() / vertices.size()
	var pose: Array[Transform3D] = []
	for bind: int in mesh.skin.get_bind_count():
		var bone: int = mesh.skin.get_bind_bone(bind)
		if bone < 0:
			bone = skeleton.find_bone(mesh.skin.get_bind_name(bind))
		pose.append(to_view * skeleton.global_transform * skeleton.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(bind))
	var result: PackedVector3Array = PackedVector3Array()
	result.resize(vertices.size())
	for v: int in vertices.size():
		var sum: Vector3 = Vector3.ZERO
		for k: int in each:
			var weight: float = weights[v * each + k]
			if weight > 0.0:
				sum += (pose[bones[v * each + k]] * vertices[v]) * weight
		result[v] = sum
	return result
