extends TestBase
## The sniper rifle: damage, scope, spread at rest and on the move, and the picture through it.

const SNIPER: WeaponDef = preload("res://game/weapons/defs/sniper.tres")


func _armed(at: Vector3 = Vector3(0, 0, 12)) -> Character:
	var c: Character = spawn(at)
	c.weapons.take(SNIPER, 4, 8)
	step([c], seconds(SNIPER.draw_time) + 1)
	return c


func _rig(c: Character) -> PlayerController:
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.set_physics_process(false)
	return rig


func _raise(c: Character) -> void:
	c.intent.aim = true
	step([c], seconds(SNIPER.aim_in_time) + 1)


func test_one_shot_to_the_head_two_to_the_body() -> void:
	var c: Character = _armed()
	var enemy: Character = spawn(Vector3(0, 0, -14), 1)
	_raise(c)
	aim(c, enemy.get_aim_point())
	c.intent.fire_pressed = true
	step([c], 1)
	check(enemy.alive and enemy.health <= 10.0, "survives one to the body with %.0f" % enemy.health)
	c.intent.fire_pressed = true
	step([c], seconds(SNIPER.fire_interval) - 2)
	check(enemy.alive, "no faster than the bolt")
	c.intent.fire_pressed = true
	step([c], 3)
	check(not enemy.alive and c.weapons.current.magazine == 2, "the second kills")
	enemy.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, -14)))
	step([c], seconds(SNIPER.fire_interval))
	aim(c, enemy.get_head_position())
	c.intent.fire_pressed = true
	step([c], 1)
	check(not enemy.alive, "one to the head kills")
	check(c.weapons.aim.progress == 1.0, "the scope stays up between shots")


func test_spread() -> void:
	var c: Character = _armed()
	check_near(c.weapons.get_spread_deg(), SNIPER.spread_base, 0.001, "wide at the hip")
	_raise(c)
	check(c.weapons.get_spread_deg() == 0.0, "none standing still in the scope")
	c.intent.fire_pressed = true
	step([c], 1)
	check(c.weapons.get_spread_deg() == 0.0, "nor after a shot")
	c.intent.move = Vector2(1, 0)
	step([c], 40)
	var walking: float = c.weapons.get_spread_deg()
	check_near(walking, SNIPER.aim_spread_moving * SNIPER.aim_speed_scale, 0.02, "walking")
	check_near(c.get_horizontal_speed(), c.tuning.run_speed * SNIPER.aim_speed_scale, 0.05, "slow walk")
	c.intent.move = Vector2.ZERO
	step([c], 40)
	c.intent.jump = true
	step([c], 10)
	var jumping: float = c.weapons.get_spread_deg()
	check(not c.is_on_floor() and c.weapons.aim.progress == 1.0, "a jump keeps the scope up")
	check_near(jumping, SNIPER.aim_spread_airborne, 0.001, "in the air")
	check(jumping > walking and jumping < SNIPER.spread_base * 0.25, "harder, not hopeless: %.2f deg" % jumping)


func test_scope_zoom_mouse_and_overlay() -> void:
	var c: Character = _armed()
	var rig: PlayerController = _rig(c)
	var view: Viewmodel = rig.viewmodel
	var overlay: ScopeOverlay = rig.hud.scope_overlay
	view._process(0.1)
	rig.look(Vector2(100, 0))
	var hip: float = -rig.get_view().x
	check(view._models[&"sniper"].visible and overlay.get_progress() == 0.0, "the rifle at the hip")
	_raise(c)
	step([c], 1)
	rig._update_camera(0.0)
	view._process(DT)
	check_near(tan(deg_to_rad(rig.tuning.camera_fov) * 0.5) / tan(deg_to_rad(rig.camera.fov) * 0.5), 4.0, 0.001, "four times as large")
	rig.set_view(Vector2.ZERO)
	rig.look(Vector2(100, 0))
	check_near(hip / -rig.get_view().x, 4.0, 0.001, "and the mouse as much slower")
	check(overlay.get_progress() == 1.0 and not view._models[&"sniper"].visible and not view._arms.visible, "scope picture instead of the rifle")
	rig.third_person = true
	rig._update_camera(0.0)
	check(overlay.get_progress() == 1.0 and not rig.outside, "the same in third person")
	rig.third_person = false
	c.intent.reload = true
	c.weapons.current.magazine = 1
	step([c], 20)
	view._process(DT)
	check(c.weapons.is_reloading() and overlay.get_progress() == 0.0 and view._models[&"sniper"].visible, "a reload brings the rifle back")
	step([c], seconds(SNIPER.reload_time))
	check(c.weapons.aim.progress == 1.0 and c.weapons.current.magazine == 4, "and the scope returns")


func test_what_lowers_the_scope() -> void:
	var c: Character = _armed(Vector3(0, 0, 18))
	_raise(c)
	c.intent.dodge = true
	step([c], 1)
	check(c.dodging and not c.weapons.aim.active, "a dodge roll")
	while c.dodging:
		step([c], 1)
	_raise(c)
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], 1)
	check(not c.weapons.aim.active, "a sprint")
	c.intent.sprint = false
	c.intent.move = Vector2.ZERO
	_raise(c)
	c.intent.select_weapon = &"katana"
	step([c], 1)
	check(not c.weapons.aim.active, "a switch")


func test_the_centre_is_clear_and_shots_go_there() -> void:
	var c: Character = _armed()
	var rig: PlayerController = _rig(c)
	_raise(c)
	step([c], 1)
	rig._update_camera(0.0)
	var middle: Vector2 = get_viewport().get_visible_rect().size * 0.5
	var at: Vector2 = rig.camera.unproject_position(rig.camera.global_position + c.get_aim_direction() * 40.0)
	check(at.distance_to(middle) < 0.05 and (rig.hud.scope_overlay.size * 0.5).distance_to(middle) < 0.05, "shots go to the middle of the reticle")
	# The nearest ink is TICK_GAP pixels from the centre, at least half a head at 40 m.
	var half_head: float = 0.219 * 0.5 / 40.0 / tan(deg_to_rad(rig.camera.fov) * 0.5) * 360.0
	check(ScopeOverlay.TICK_GAP > half_head, "a head at 40 m (%.1f px to each side) fits between the ticks" % half_head)


func test_bots_miss_through_the_scope_by_skill() -> void:
	var tuning: BotTuning = BotBrain.TUNING
	check(tuning.easy.scope_error_scale > tuning.normal.scope_error_scale and tuning.normal.scope_error_scale > tuning.hard.scope_error_scale, "steadier with skill")
	check(tuning.easy.scope_settle_sec > tuning.hard.scope_settle_sec and tuning.hard.scope_error_scale > 0.0, "quicker with skill, never perfect")


func test_you_see_your_own_trail() -> void:
	var c: Character = _armed()
	var rig: PlayerController = _rig(c)
	for scoped: bool in [false, true]:
		if scoped:
			_raise(c)
		step([c], seconds(SNIPER.fire_interval))
		rig._update_camera(0.0)
		rig.viewmodel._process(DT)
		var next: int = Fx._next_tracer
		c.intent.fire_pressed = true
		step([c], 1)
		var trail: Fx.Tracer = Fx._tracers[next]
		check(Fx._next_tracer != next and trail.mesh.visible and trail.trail_sec == SNIPER.trail_sec, "scoped %s: it stays for a moment" % scoped)
		var at: Vector2 = rig.camera.unproject_position(trail.from)
		check(at.distance_to(get_viewport().get_visible_rect().size * 0.5) > 60.0, "scoped %s: and comes in from the side" % scoped)
