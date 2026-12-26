extends TestBase


func test_accelerates_to_run_speed() -> void:
	var c: Character = spawn(Vector3(0, 0, 15))
	c.intent.move = Vector2(0, 1)
	step([c], 1)
	check(c.get_horizontal_speed() < 1.5, "run speed is not reached instantly")
	step([c], seconds(0.5))
	check_near(c.get_horizontal_speed(), c.tuning.run_speed, 0.05, "run speed")
	check(c.velocity.z < 0.0, "yaw 0 forward is -Z")
	check(c.is_on_floor(), "stays grounded")


func test_sprint_is_forward_only() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], seconds(0.7))
	check_near(c.get_horizontal_speed(), c.tuning.sprint_speed, 0.05, "sprint speed")
	c.intent.move = Vector2(1, 0)
	step([c], seconds(0.8))
	check_near(c.get_horizontal_speed(), c.tuning.run_speed, 0.05, "strafing does not sprint")


func test_friction_stops() -> void:
	var c: Character = spawn(Vector3(0, 0, 15))
	c.intent.move = Vector2(0, 1)
	step([c], seconds(0.5))
	c.intent.move = Vector2.ZERO
	step([c], 8)
	check(c.get_horizontal_speed() > 1.0, "slides briefly instead of stopping dead")
	step([c], seconds(0.5))
	check(c.get_horizontal_speed() == 0.0, "comes to a full stop")


func test_jump_apex_and_edge_trigger() -> void:
	var c: Character = spawn(Vector3(0, 0, 15))
	c.intent.jump = true
	var apex: float = 0.0
	var jumps: Array[int] = [0]
	c.jumped.connect(func() -> void: jumps[0] += 1)
	for i: int in seconds(1.5):
		step([c], 1)
		apex = maxf(apex, c.global_position.y)
	check_near(apex, c.tuning.jump_height, 0.03, "jump apex")
	check(c.is_on_floor(), "lands")
	check(jumps[0] == 1, "holding jump does not repeat")


func test_air_strafe_gains_speed_and_air_forward_does_not() -> void:
	var c: Character = spawn(Vector3(-8, 0, 17))
	c.intent.move = Vector2(0, 1)
	step([c], seconds(0.5))
	c.intent.jump = true
	step([c], 1)
	var start_speed: float = c.get_horizontal_speed()
	step([c], 5)
	check(c.get_horizontal_speed() < start_speed + 0.05, "holding forward adds no speed in the air")
	c.intent.move = Vector2(1, 0)
	for i: int in 30:
		c.intent.yaw -= deg_to_rad(1.5)
		step([c], 1)
	check(not c.is_on_floor(), "still airborne")
	check(c.get_horizontal_speed() > start_speed + 0.5,
			"strafing into the turn gains speed: %.2f -> %.2f" % [start_speed, c.get_horizontal_speed()])


func test_timed_jump_keeps_speed() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], seconds(0.5))
	c.intent.jump = true
	step([c], 2)
	c.intent.jump = false
	var speed: float = c.get_horizontal_speed()
	while not c.is_on_floor():
		step([c], 1)
	c.intent.jump = true
	step([c], 1)
	check(c.velocity.y > 1.0, "jumps again on the landing tick")
	check_near(c.get_horizontal_speed(), speed, 0.05, "no friction on a perfectly timed jump")


func test_crouch_lowers_hull_and_needs_headroom() -> void:
	var c: Character = spawn(Vector3(15.5, 0, -5), 0, 0.0)
	c.intent.crouch = true
	step([c], seconds(0.3))
	check(c.crouching, "crouches")
	var hull: CylinderShape3D = (c.get_node("Hull") as CollisionShape3D).shape as CylinderShape3D
	check_near(hull.height, c.tuning.crouch_height, 0.001, "hull height")
	check_near(c.eye_height, c.tuning.crouch_eye_height, 0.001, "eye height")
	c.intent.move = Vector2(0, 1)
	step([c], seconds(1.6))
	check_near(c.get_horizontal_speed(), c.tuning.crouch_speed, 0.05, "crouch speed")
	check_near(c.global_position.z, -9.0, 1.2, "inside the tunnel")
	c.intent.move = Vector2.ZERO
	c.intent.crouch = false
	step([c], 20)
	check(c.crouching, "cannot stand up under a low ceiling")
	c.intent.move = Vector2(0, 1)
	step([c], seconds(3.0))
	check(not c.crouching, "stands up once clear")


func test_standing_blocked_by_tunnel() -> void:
	var c: Character = spawn(Vector3(15.5, 0, -5))
	c.intent.move = Vector2(0, 1)
	step([c], seconds(1.0))
	check(c.global_position.z > -6.5, "a standing hull does not fit a 1.55 m gap")


func test_climbs_stairs_without_losing_the_floor() -> void:
	var c: Character = spawn(Vector3(-14, 0, -8))
	c.intent.move = Vector2(0, 1)
	var lowest: float = INF
	for i: int in seconds(1.2):
		step([c], 1)
		lowest = minf(lowest, c.get_horizontal_speed() if i > 20 else INF)
	check_near(c.global_position.y, 1.5, 0.02, "reached the platform")
	check(lowest > c.tuning.run_speed * 0.8, "stairs do not snag: slowest %.2f" % lowest)
	c.intent.yaw = PI
	var airborne: int = 0
	for i: int in seconds(1.4):
		step([c], 1)
		airborne += 0 if c.is_on_floor() else 1
	check_near(c.global_position.y, 0.0, 0.02, "walked back down")
	check(airborne == 0, "stays glued to descending stairs (%d airborne ticks)" % airborne)


func test_slow_step_up() -> void:
	var c: Character = spawn(Vector3(-14, 0, -8.8))
	c.intent.crouch = true
	c.intent.move = Vector2(0, 0.6)
	step([c], seconds(4.0))
	check(c.global_position.y > 0.5, "creeping still climbs, y = %.2f" % c.global_position.y)


func test_ramp_up_and_stand_still() -> void:
	var c: Character = spawn(Vector3(-3.5, 0, -15), 0, 90.0)
	c.intent.move = Vector2(0, 1)
	step([c], seconds(1.7))
	check_near(c.global_position.y, 1.5, 0.05, "ramp reaches the platform")
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(-7.5, 1.2, -15)))
	step([c], 60)
	var rest: Vector3 = c.global_position
	step([c], 120)
	check(rest.distance_to(c.global_position) < 0.005, "does not slide on a ramp")


func test_waist_high_box_is_not_a_step_but_can_be_jumped() -> void:
	var c: Character = spawn(Vector3(-5, 0, 7))
	c.intent.move = Vector2(0, 1)
	step([c], seconds(1.0))
	check(c.global_position.y < 0.05, "a 1 m box blocks walking")
	c.intent.jump = true
	step([c], seconds(0.45))
	check(c.global_position.y > 0.95, "a jump lands on it, y = %.2f" % c.global_position.y)


func test_crouch_jump_lifts_feet_not_eyes() -> void:
	var c: Character = spawn(Vector3(0, 0, 15))
	c.intent.jump = true
	step([c], 12)
	var eye: float = c.get_eye_position().y
	var feet: float = c.global_position.y
	c.intent.crouch = true
	step([c], 1)
	check(c.global_position.y > feet + 0.3, "feet are pulled up")
	check_near(c.get_eye_position().y, eye, 0.12, "eyes do not jump")
	c.intent.crouch = false
	step([c], seconds(1.5))
	check(not c.crouching and c.is_on_floor(), "stands again after landing")
	check_near(c.global_position.y, 0.0, 0.01, "back on the floor")
