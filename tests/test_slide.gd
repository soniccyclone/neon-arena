extends TestBase
## The crouch slide: when it starts, how far it goes, how it ends, and that it cannot build up speed.

const HIGH: Vector3 = Vector3(100, 50, 0)


## A long plank far above the test level, `deg` steep, that rises towards -Z (forward at yaw 0).
func _plank(deg: float, length: float = 160.0) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(60, 1, length)
	body.add_child(shape)
	body.rotation_degrees.x = deg
	body.position = HIGH
	add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame


## Sprinting at full speed. Forward and sprint stay held.
func _sprinter(at: Vector3, yaw_deg: float = 0.0) -> Character:
	var c: Character = spawn(at, 0, yaw_deg)
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], seconds(0.6))
	check_near(c.get_horizontal_speed(), c.tuning.sprint_speed, 0.1, "at sprint speed")
	return c


func _slider(at: Vector3, yaw_deg: float = 0.0) -> Character:
	var c: Character = _sprinter(at, yaw_deg)
	c.intent.crouch = true
	step([c], 1)
	check(c.sliding, "slide starts")
	return c


## Runs the slide to its end. Returns [metres, seconds].
func _finish(c: Character) -> Array[float]:
	var from: Vector3 = c.global_position
	var ticks: int = 0
	while c.sliding and ticks < seconds(5.0):
		step([c], 1)
		ticks += 1
	return [Vector2(c.global_position.x - from.x, c.global_position.z - from.z).length(), ticks * DT]


func test_starts_out_of_a_sprint() -> void:
	var c: Character = _sprinter(Vector3(0, 0, 18))
	var changes: Array[bool] = []
	c.slide_changed.connect(func(now: bool) -> void: changes.append(now))
	var before: float = c.stamina.value
	c.intent.crouch = true
	step([c], 1)
	check(c.sliding and c.crouching and changes == [true], "slides, on the crouched hull")
	check_near(c.get_hull_height(), c.tuning.crouch_height, 0.001, "hull")
	check_near(before - c.stamina.value, c.tuning.slide_stamina_cost, 0.01, "costs stamina once")
	check(c.get_horizontal_speed() > c.tuning.sprint_speed - 0.2, "keeps its speed")
	step([c], seconds(0.25))
	check_near(c.eye_height, c.tuning.slide_eye_height, 0.001, "eye goes down")
	check(not c.sprinting and before - c.stamina.value < c.tuning.slide_stamina_cost + 0.01, "no sprint drain on top")
	_finish(c)
	check(changes == [true, false], "the end is announced")


func test_does_not_start_below_the_threshold() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	c.intent.move = Vector2(0, 1)
	step([c], seconds(0.5))
	c.intent.crouch = true
	step([c], 1)
	check(not c.sliding and c.crouching, "running: a plain crouch")
	var early: Character = spawn(Vector3(3, 0, 18))
	early.intent.move = Vector2(0, 1)
	early.intent.sprint = true
	while early.get_horizontal_speed() < early.tuning.slide_start_speed - 0.8:
		step([early], 1)
	early.intent.crouch = true
	step([early], 1)
	check(not early.sliding, "too slow at %.2f m/s" % early.get_horizontal_speed())
	step([early], seconds(1.0))
	check(not early.sliding, "and holding crouch does not start one later")
	check(c.stamina.get_fraction() == 1.0, "nothing paid for a crouch")


func test_starts_only_on_the_ground() -> void:
	var c: Character = _sprinter(Vector3(0, 0, 18))
	c.intent.jump = true
	step([c], 6)
	c.intent.jump = false
	c.intent.crouch = true
	step([c], 5)
	check(not c.sliding and not c.is_on_floor(), "not in the air")
	while not c.is_on_floor():
		step([c], 1)
		check(not c.sliding, "not in the air")
	step([c], 1)
	check(c.sliding, "crouch pressed in the air and still held slides on landing")
	var tapped: Character = _sprinter(Vector3(3, 0, 18))
	tapped.intent.jump = true
	step([tapped], 6)
	tapped.intent.crouch = true
	step([tapped], 3)
	tapped.intent.crouch = false
	step([tapped], seconds(0.8))
	check(not tapped.sliding and not tapped.crouching, "let go before landing: nothing")


func test_needs_stamina() -> void:
	var c: Character = _sprinter(Vector3(0, 0, 18))
	c.stamina.value = c.tuning.slide_stamina_cost - 1.0
	var left: float = c.stamina.value
	c.intent.crouch = true
	step([c], 1)
	check(not c.sliding and c.crouching, "too tired to slide, crouches instead")
	check(c.stamina.value <= left and c.stamina.value > left - 1.0, "and keeps what is left")


func test_cooldown() -> void:
	await _plank(0.0)
	var c: Character = _slider(HIGH + Vector3(0, 0.51, 70))
	_finish(c)
	# Straight back to a sprint, faster than any key work could do it.
	c.intent.crouch = false
	step([c], 1)
	c.velocity = Vector3(0, 0, -c.tuning.sprint_speed)
	step([c], 2)
	c.intent.crouch = true
	step([c], 1)
	check(not c.sliding and c.crouching, "refused during the cooldown")
	c.intent.crouch = false
	step([c], seconds(c.tuning.slide_cooldown + 0.3))
	c.intent.crouch = true
	step([c], 1)
	check(c.sliding, "allowed after it")


func test_distance_and_duration_on_level_ground() -> void:
	var c: Character = _slider(Vector3(0, 0, 18))
	var result: Array[float] = _finish(c)
	print("      level: %.2f m in %.2f s" % result)
	var t: MovementTuning = c.tuning
	check_near(result[0], (t.sprint_speed ** 2 - t.slide_end_speed ** 2) / (2.0 * t.slide_friction), 0.25, "metres")
	check_near(result[1], (t.sprint_speed - t.slide_end_speed) / t.slide_friction, 0.05, "seconds")
	check(result[0] < t.sprint_speed * result[1] * 0.8, "slower than sprinting on")


func test_slopes() -> void:
	var metres: Dictionary[float, float] = {}
	for deg: float in [0.0, 16.0, -8.0, -25.0]:
		await _plank(deg)
		var c: Character = _slider(HIGH + Vector3(0, 0.55 / cos(deg_to_rad(deg)), 0))
		var before: float = c.get_horizontal_speed()
		step([c], 16)
		var after: float = c.get_horizontal_speed()
		check(c.is_on_floor(), "stays on the slope")
		if deg == -25.0:
			check(after > before + 0.5, "steep downhill gains speed: %.2f -> %.2f" % [before, after])
			var top: float = 0.0
			for i: int in seconds(3.0):
				step([c], 1)
				top = maxf(top, c.get_horizontal_speed())
			check(c.sliding, "keeps sliding down a long slope")
			check(top <= c.tuning.slide_max_speed + 0.01, "but only up to the cap: %.2f" % top)
		else:
			metres[deg] = _finish(c)[0]
		get_child(get_child_count() - 2).free()
	print("      then: level %.1f m, up 16 deg %.1f m, down 8 deg %.1f m" % [metres[0.0], metres[16.0], metres[-8.0]])
	check(metres[16.0] < metres[0.0] * 0.6 and metres[-8.0] > metres[0.0] * 1.5, "shorter uphill, longer downhill")


func test_ends_crouched_or_standing() -> void:
	var held: Character = _slider(Vector3(0, 0, 18))
	_finish(held)
	step([held], seconds(0.4))
	check(held.crouching and not held.sliding, "crouch still held: ends crouched")
	check_near(held.get_horizontal_speed(), held.tuning.crouch_speed, 0.05, "and walks on crouched")
	check_near(held.eye_height, held.tuning.crouch_eye_height, 0.001, "eye at crouch height")
	var tapped: Character = _slider(Vector3(3, 0, 18))
	tapped.intent.crouch = false
	var result: Array[float] = _finish(tapped)
	check_near(result[1], tapped.tuning.slide_min_time, 0.03, "a tap slides for the minimum time")
	check(not tapped.crouching, "and ends standing")
	step([tapped], seconds(0.3))
	check(tapped.sprinting, "straight back into the sprint")


func test_does_not_stand_up_under_a_low_ceiling() -> void:
	# The tunnel runs from z -6.5 to -11.5, with 1.55 m of headroom.
	var c: Character = _sprinter(Vector3(15.5, 0, 2))
	while c.global_position.z > -5.2:
		step([c], 1)
	c.intent.crouch = true
	step([c], 1)
	check(c.sliding, "slides in")
	c.intent.crouch = false
	_finish(c)
	check(c.global_position.z < -7.5 and c.global_position.z > -11.0, "ends inside, at %.1f" % c.global_position.z)
	check(c.get_horizontal_speed() < c.tuning.slide_end_speed + 0.2, "it ran its full length")
	check(c.crouching, "stays down")
	step([c], seconds(2.5))
	check(not c.crouching, "stands up once out")


func test_jumping_out_keeps_the_speed() -> void:
	var c: Character = _slider(Vector3(0, 0, 18))
	step([c], 10)
	var speed: float = c.get_horizontal_speed()
	c.intent.jump = true
	c.intent.crouch = false
	step([c], 1)
	check(not c.sliding and not c.crouching and c.velocity.y > 5.0, "a full jump, standing")
	check_near(c.get_horizontal_speed(), speed, 0.01, "no speed lost")
	var before: float = c.stamina.value
	step([c], 32)
	check(not c.is_on_floor(), "airborne")
	check_near(c.get_horizontal_speed(), speed, 0.05, "carried through the air")
	check_near(before - c.stamina.value, c.tuning.stamina_sprint_drain * 0.5, 0.5, "and paid for like a sprint jump")


func test_leaving_a_ledge_ends_it() -> void:
	# East off the 1.5 m platform.
	var c: Character = _sprinter(Vector3(-13, 1.5, -13.5), 90.0)
	c.intent.crouch = true
	step([c], 1)
	check(c.sliding, "slides towards the edge")
	while c.is_on_floor() and c.global_position.x > -19.5:
		step([c], 1)
	step([c], 1)
	check(not c.sliding and not c.is_on_floor(), "over the edge the slide is over")


## Straight-line travel over a level floor for `duration`. Returns [top speed, average speed].
func _travel(c: Character, slides: bool, hops: bool, strafes: bool, duration: float) -> Array[float]:
	c.stamina.reset()
	var from: Vector3 = c.global_position
	var top: float = 0.0
	var slid: int = 0
	for i: int in seconds(duration):
		var grounded: bool = c.is_on_floor()
		c.intent.sprint = true
		c.intent.move = Vector2(0, 1)
		c.intent.jump = false
		if strafes:
			# Best case: always look along the motion and push straight across it, on whichever side
			# brings the path back to straight ahead.
			c.intent.yaw = atan2(-c.velocity.x, -c.velocity.z)
			if not grounded:
				c.intent.move = Vector2(1.0 if c.velocity.x < 0.0 else -1.0, 0)
		if slides:
			# Press crouch as often as a slide could start: out of the sprint, or in the air for the landing.
			c.intent.crouch = c.sliding or (c.sprinting and i % 2 == 0) or (c.intent.crouch and not grounded)
		if hops and grounded and (c.sliding or not slides or not c.stamina.can_spend(c.tuning.slide_stamina_cost)):
			c.intent.jump = c.get_horizontal_speed() > c.tuning.run_speed + 0.2
		var was_sliding: bool = c.sliding
		step([c], 1)
		slid += int(c.sliding and not was_sliding)
		top = maxf(top, c.get_horizontal_speed())
	# Hopping never lets stamina refill, so a full pool is worth three slides there.
	check(not slides or slid >= 3, "really slides: %d times" % slid)
	check(c.global_position.y > HIGH.y, "still on the plank")
	return [top, from.distance_to(c.global_position) / duration]


## Slides never add speed on the level, so chaining them cannot beat what sprinting and jumping reach alone.
func test_chained_slides_do_not_build_speed() -> void:
	await _plank(0.0, 1500.0)
	var results: Dictionary[String, Array] = {}
	for way: Array in [["sprint", false, false, false], ["slides", true, false, false], ["hops", false, true, false],
			["slides + hops", true, true, false], ["strafe hops", false, true, true],
			["slides + strafe hops", true, true, true]]:
		var c: Character = _sprinter(HIGH + Vector3(0, 0.51, 740))
		results[way[0]] = _travel(c, way[1], way[2], way[3], 30.0)
		print("      %-21s top %5.2f m/s, average over 30 s %5.2f m/s" % [way[0], results[way[0]][0], results[way[0]][1]])
		c.free()
	var t: MovementTuning = preload("res://game/tuning/movement.tres")
	check(results["slides"][0] <= t.sprint_speed + 0.05, "slides alone never pass sprint speed")
	check(results["slides + hops"][0] <= t.sprint_speed + 0.05, "nor do slides with jumps")
	check(results["slides"][1] < results["sprint"][1] + 0.05, "and are no faster way to travel")
	check(results["slides + hops"][1] < results["hops"][1] + 0.05, "nor with jumps")
	check(results["slides + strafe hops"][0] <= results["strafe hops"][0] + 0.05, "air-strafing gains nothing from slides")
	check(results["slides + strafe hops"][0] <= t.max_horizontal_speed + 0.01, "the overall cap holds")


func test_slides_keep_but_do_not_extend_hop_speed() -> void:
	await _plank(-25.0)
	var c: Character = _slider(HIGH + Vector3(0, 0.55 / cos(deg_to_rad(25.0)), 0))
	c.velocity = Vector3(0, 0, -13.0)
	step([c], 5)
	check_near(c.get_horizontal_speed(), 13.0, 0.05, "faster than the slope cap: kept, not raised")


func test_steering_is_limited_and_looking_is_free() -> void:
	var c: Character = _slider(Vector3(0, 0, 18))
	c.intent.move = Vector2(1, 1)
	step([c], seconds(0.5))
	var turned: float = rad_to_deg(Vector2(0, -1).angle_to(Vector2(c.velocity.x, c.velocity.z)))
	check_near(turned, c.tuning.slide_steer_deg * 0.5, 2.0, "degrees turned right in half a second")
	var other: Character = _slider(Vector3(3, 0, 18))
	for i: int in seconds(0.5):
		other.intent.yaw += deg_to_rad(5.0)
		step([other], 1)
	check(absf(other.velocity.x) < 0.01 and other.velocity.z < -3.0, "looking round with W held does not turn it")
	check(absf(wrapf(other.yaw, -PI, PI)) > 1.0, "but the view turns")


func test_shooting_is_as_inaccurate_as_sprinting() -> void:
	var c: Character = _sprinter(Vector3(0, 0, 18))
	var sprinting: float = c.weapons.get_spread_deg()
	c.intent.crouch = true
	step([c], 1)
	check(c.sliding, "slides")
	check_near(c.weapons.get_spread_deg(), sprinting, 0.05, "same spread at the same speed")
	var magazine: int = c.weapons.current.magazine
	c.intent.fire = true
	step([c], 20)
	check(c.sliding and c.weapons.current.magazine < magazine, "fires while sliding")


func test_death_and_respawn_clear_it() -> void:
	var c: Character = _slider(Vector3(0, 0, 18))
	c.kill()
	check(not c.sliding, "the dead do not slide")
	step([c], 10)
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 18)))
	check(not c.sliding and not c.crouching, "stands after respawning")
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], seconds(0.4))
	c.intent.crouch = true
	step([c], 1)
	check(c.sliding, "no cooldown carried over")
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 18)))
	step([c], 2)
	check(not c.sliding and not c.crouching and c.get_horizontal_speed() < 0.1, "a teleport stops it")


## Bots stop to crouch and shoot. That must stay a stop, whatever they were doing before.
func test_stopping_to_crouch_is_not_a_slide() -> void:
	var c: Character = _sprinter(Vector3(0, 0, 18))
	c.intent.move = Vector2.ZERO
	c.intent.sprint = false
	c.intent.crouch = true
	step([c], 1)
	check(not c.sliding and c.crouching, "no slide without a direction")


# --- Keys ---------------------------------------------------------------------------------------

func _player(at: Vector3) -> PlayerController:
	var c: Character = spawn(at)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.set_physics_process(false)
	return rig


## A key as the player's controller sees it: the event, and the held state.
func _key(rig: PlayerController, action: StringName, down: bool) -> void:
	if down:
		Input.action_press(action)
		var event: InputEventAction = InputEventAction.new()
		event.action = action
		event.pressed = true
		rig._unhandled_input(event)
	else:
		Input.action_release(action)


func _play(rig: PlayerController, ticks: int) -> void:
	for i: int in ticks:
		rig._physics_process(DT)
		step([rig.character], 1)


func _release_all() -> void:
	for action: StringName in [&"move_forward", &"sprint", &"crouch", &"crouch_toggle", &"jump"]:
		Input.action_release(action)


func test_ctrl_slides() -> void:
	var rig: PlayerController = _player(Vector3(0, 0, 18))
	var c: Character = rig.character
	_key(rig, &"move_forward", true)
	_key(rig, &"sprint", true)
	_play(rig, seconds(0.5))
	_key(rig, &"crouch", true)
	_play(rig, 1)
	check(c.sliding, "Ctrl starts it")
	_play(rig, seconds(1.2))
	check(not c.sliding and c.crouching, "held: crouched afterwards")
	_key(rig, &"crouch", false)
	_play(rig, 2)
	check(not c.crouching, "released: stands")
	_release_all()


func test_c_slides_and_leaves_you_crouched() -> void:
	var rig: PlayerController = _player(Vector3(0, 0, 18))
	var c: Character = rig.character
	_key(rig, &"move_forward", true)
	_key(rig, &"sprint", true)
	_play(rig, seconds(0.5))
	_key(rig, &"crouch_toggle", true)
	_play(rig, 1)
	check(c.sliding, "C starts it with sprint held")
	_play(rig, seconds(1.4))
	check(not c.sliding and c.crouching, "crouched afterwards, sprint still held")
	_key(rig, &"crouch_toggle", true)
	_play(rig, 2)
	check(not c.crouching, "C again stands up")
	_play(rig, seconds(1.0))
	_key(rig, &"crouch_toggle", true)
	_play(rig, 8)
	check(c.sliding, "slides again")
	var speed: float = c.get_horizontal_speed()
	_key(rig, &"jump", true)
	_play(rig, 1)
	check(not c.sliding and not c.crouching and c.velocity.y > 0.0, "jump leaves the slide standing")
	check_near(c.get_horizontal_speed(), speed, 0.01, "with its speed")
	_release_all()


func test_c_is_never_eaten_by_sprint() -> void:
	var rig: PlayerController = _player(Vector3(0, 0, 18))
	var c: Character = rig.character
	_key(rig, &"move_forward", true)
	_key(rig, &"sprint", true)
	_play(rig, seconds(0.5))
	c.stamina.value = 1.0
	_key(rig, &"crouch_toggle", true)
	_play(rig, seconds(0.3))
	check(not c.sliding and c.crouching, "no breath for a slide: C still crouches")
	_key(rig, &"sprint", false)
	_play(rig, 5)
	check(c.crouching, "letting go of sprint changes nothing")
	_key(rig, &"sprint", true)
	_play(rig, 2)
	check(not c.crouching, "a new sprint press stands up")
	_release_all()


func test_camera_tilts_and_levels_out() -> void:
	var rig: PlayerController = _player(Vector3(0, 0, 18))
	rig.spectate = true
	var c: Character = rig.character
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], seconds(0.5))
	c.intent.crouch = true
	step([c], seconds(0.4))
	rig._process(1.0)
	var tilt: float = absf(rad_to_deg(rig.camera.global_rotation.z))
	check_near(tilt, c.tuning.slide_camera_roll_deg, 0.1, "degrees of tilt")
	check((-rig.camera.global_basis.z).angle_to(c.get_aim_direction()) < 0.001, "the aim stays centred")
	_finish(c)
	rig._process(1.0)
	check(absf(rad_to_deg(rig.camera.global_rotation.z)) < 0.05, "level again")
