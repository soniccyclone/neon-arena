extends TestBase
## The dodge roll: how far and how fast it goes, what stops it, what it costs, how it combines with
## jumps and slides, and that it keeps speed but never adds any that lasts.
## The one exception is the bullet jump, a jump out of a roll.

const HIGH: Vector3 = Vector3(100, 50, 0)


## A box of world geometry far above the test level. A `deg` steep one rises towards -Z (forward at yaw 0).
func _plank(deg: float, length: float = 160.0, at: Vector3 = HIGH) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(60, 1, length)
	body.add_child(shape)
	body.rotation_degrees.x = deg
	body.position = at
	add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame


func _press(c: Character, move: Vector2 = c.intent.move) -> void:
	c.intent.move = move
	c.intent.dodge = true
	step([c], 1)


func _flat(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x - from.x, 0.0, to.z - from.z)


## Rolls and returns [horizontal path from start to end, seconds].
func _roll(c: Character, move: Vector2) -> Array:
	var from: Vector3 = c.global_position
	_press(c, move)
	check(c.dodging, "roll starts")
	c.intent.move = Vector2.ZERO
	return _finish(c, from)


## Runs a roll that has had its first tick to its last one.
func _finish(c: Character, from: Vector3) -> Array:
	var ticks: int = 1
	var last: Vector3 = c.global_position
	while ticks < seconds(3.0):
		step([c], 1)
		if not c.dodging:
			break
		last = c.global_position
		ticks += 1
	return [_flat(from, last), ticks * DT]


func test_goes_the_tuned_distance_in_every_direction() -> void:
	for yaw_deg: float in [0.0, 130.0]:
		for move: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2.ZERO]:
			var c: Character = spawn(Vector3(0, 0, 11), 0, yaw_deg)
			var t: MovementTuning = c.tuning
			var result: Array = _roll(c, move)
			var way: Vector2 = (move if move != Vector2.ZERO else Vector2(0, -1)).normalized()
			var wanted: Vector3 = Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Vector3(way.x, 0, -way.y) * t.dodge_distance
			check((result[0] as Vector3).distance_to(wanted) < 0.03, "%s at yaw %d: went %s, expected %s" % [move, yaw_deg, result[0], wanted])
			check_near(result[1], t.dodge_time, DT, "seconds")
			c.free()


func test_is_clearly_faster_than_sprinting() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	var t: MovementTuning = c.tuning
	var from: Vector3 = c.global_position
	_press(c, Vector2(0, 1))
	var top: float = c.get_horizontal_speed()
	var result: Array = _finish(c, from)
	var average: float = (result[0] as Vector3).length() / result[1]
	print("      %.2f m in %.3f s: average %.2f m/s, fastest %.2f m/s, sprint %.2f m/s" % [
			(result[0] as Vector3).length(), result[1], average, top, t.sprint_speed])
	check(average > t.sprint_speed * 1.3, "average %.2f" % average)
	check(top > average * 1.3, "with a fast start: %.2f" % top)


func test_announces_itself_and_uses_the_crouched_hull() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	var changes: Array[bool] = []
	c.dodge_changed.connect(func(now: bool) -> void: changes.append(now))
	_press(c, Vector2(0, 1))
	check(c.dodging and c.crouching and changes == [true], "rolls")
	check_near(c.get_hull_height(), c.tuning.crouch_height, 0.001, "hull")
	step([c], 13)
	check(c.eye_height < c.tuning.crouch_eye_height, "camera dips to %.2f" % c.eye_height)
	c.health = 100.0
	check(c.take_damage(10.0, null, &"test") == 10.0, "no protection from damage")
	step([c], 20)
	check(changes == [true, false] and not c.crouching, "ends standing")


func test_looking_and_steering_do_not_bend_it() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	var from: Vector3 = c.global_position
	_press(c, Vector2(0, 1))
	for i: int in 24:
		c.intent.yaw += 0.1
		c.intent.move = Vector2(1, 0)
		step([c], 1)
	check(c.dodging and absf(c.global_position.x - from.x) < 0.01 and c.global_position.z < from.z - 5.0, "straight on")


func test_walls() -> void:
	# The box from x -4.2 to -1.8 has its south face at z -6.5.
	var c: Character = spawn(Vector3(-3, 0, -4.5))
	var result: Array = _roll(c, Vector2(0, 1))
	check_near(c.global_position.z, -6.5 + c.tuning.hull_radius, 0.05, "stops at a wall")
	check_near(result[1], c.tuning.dodge_time, DT, "and does not take longer")
	check(c.get_horizontal_speed() < 0.5, "with no speed left")
	# Diagonally into the outer wall at z 20.
	var along: Character = spawn(Vector3(0, 0, 19.0), 0, 180.0)
	var path: Vector3 = _roll(along, Vector2(1, 1))[0]
	check_near(absf(path.x), along.tuning.dodge_distance * sqrt(0.5), 0.15, "slides along a wall")
	check(along.global_position.z < 20.0 - along.tuning.hull_radius + 0.02, "and not through it")


func test_slopes() -> void:
	for deg: float in [15.0, 35.0, -15.0, -35.0]:
		await _plank(deg)
		var c: Character = spawn(HIGH + Vector3(0, 0.55 / cos(deg_to_rad(deg)), 0))
		_press(c, Vector2(0, 1))
		var from: Vector3 = HIGH + Vector3(0, 0.5 / cos(deg_to_rad(deg)), 0)
		var airborne: int = 0
		while c.dodging:
			airborne += int(not c.is_on_floor())
			step([c], 1)
		var metres: float = from.distance_to(c.global_position)
		print("      %d degrees: %.2f m along the slope" % [deg, metres])
		check(airborne == 0, "%d degrees: stays on the slope (%d ticks in the air)" % [deg, airborne])
		check(metres > c.tuning.dodge_distance * 0.8 and metres < c.tuning.dodge_distance * 1.3, "%d degrees: %.2f m" % [deg, metres])
		get_child(get_child_count() - 2).free()


func test_steps_and_crests_do_not_launch_it() -> void:
	# Up the stairs to the platform, then back down.
	var c: Character = spawn(Vector3(-14, 0, -9.0))
	for way: Array in [[Vector2(0, 1), 1.5], [Vector2(0, -1), 0.0]]:
		_press(c, way[0])
		var highest: float = 0.0
		var airborne: int = 0
		while c.dodging:
			highest = maxf(highest, c.global_position.y)
			airborne += int(not c.is_on_floor())
			step([c], 1)
		check(airborne == 0 and highest < 1.52, "stairs %s: %d ticks in the air, top %.2f" % [way[0], airborne, highest])
		check_near(c.global_position.y, way[1], 0.35, "stairs %s: end" % way[0])
		c.intent.move = Vector2.ZERO
		step([c], seconds(1.5))
	# Up the ramp and over its crest.
	var over: Character = spawn(Vector3(-7.5, 1.2, -15), 0, 90.0)
	step([over], seconds(0.5))
	_press(over, Vector2(0, 1))
	var top: float = 0.0
	while over.dodging:
		top = maxf(top, over.global_position.y)
		step([over], 1)
	check(top > 1.45 and top < 1.55 and over.is_on_floor(), "crest: highest %.2f" % top)


func test_off_a_ledge_it_falls() -> void:
	# South off the 1.5 m platform, beside the stairs.
	var c: Character = spawn(Vector3(-11.4, 1.5, -13.5), 0, 180.0)
	_press(c, Vector2(0, 1))
	var left_floor: bool = false
	var rose: bool = false
	while c.dodging:
		left_floor = left_floor or not c.is_on_floor()
		rose = rose or c.global_position.y > 1.52
		step([c], 1)
	check(left_floor and not rose, "leaves the edge without rising")
	check(c.get_horizontal_speed() <= c.tuning.run_speed + 0.01, "ends at normal speed in the air too")
	step([c], seconds(1.0))
	check(c.is_on_floor() and c.global_position.y < 0.1 and not c.crouching, "lands and stands")


func test_low_ceiling() -> void:
	# The tunnel runs from z -6.5 to -11.5, with 1.55 m of headroom.
	var c: Character = spawn(Vector3(15.5, 0, -4.5))
	_press(c, Vector2(0, 1))
	while c.dodging:
		step([c], 1)
	check(c.global_position.z < -9.5 and c.global_position.z > -11.0, "rolls in, to %.1f" % c.global_position.z)
	check(c.crouching, "stays down")
	check(c.get_horizontal_speed() <= c.tuning.crouch_speed + 0.01, "at crouch speed")
	step([c], seconds(2.5))
	check(not c.crouching, "stands up once out")


## Counts the rolls of `c`, also those that cut another short.
func _count(c: Character) -> Array[int]:
	var starts: Array[int] = [0]
	c.dodge_changed.connect(func(now: bool) -> void: starts[0] += int(now))
	return starts


func test_three_from_a_full_bar_however_fast() -> void:
	await _plank(0.0)
	for every: int in [1, 5, 26, 27, 32]:
		var c: Character = spawn(HIGH + Vector3(0, 0.51, 70))
		var t: MovementTuning = c.tuning
		var starts: Array[int] = _count(c)
		for i: int in every * 3 + 20:
			c.intent.move = Vector2(0, 1)
			c.intent.dodge = i % every == 0
			step([c], 1)
			check(starts[0] == mini(3, i / every + 1), "every %d ticks: each press acts at once, but not a fourth" % every)
		check_near(c.stamina.value, t.stamina_max - 3.0 * t.dodge_stamina_cost, 0.01, "each at the full price")
		c.free()


func test_a_press_acts_on_every_tick_of_a_roll() -> void:
	for at: int in range(1, 32):
		for spec: Array in [[Vector2(1, 0), Vector3(1, 0, 0)], [Vector2.ZERO, Vector3(0, 0, 1)]]:
			var c: Character = spawn(Vector3(0, 0, 11))
			_press(c, Vector2(0, 1))
			c.intent.move = Vector2.ZERO
			step([c], at - 1)
			var from: Vector3 = c.global_position
			var before: float = c.stamina.value
			_press(c, spec[0])
			check(c.dodging and c.dodge_direction.distance_to(spec[1]) < 0.001, "tick %d: new direction at once" % at)
			check(c.velocity.normalized().distance_to(spec[1]) < 0.01 and c.get_horizontal_speed() > 18.0, "tick %d: at full speed" % at)
			check_near(before - c.stamina.value, c.tuning.dodge_stamina_cost, 0.01, "price")
			c.intent.move = Vector2.ZERO
			var result: Array = _finish(c, from)
			check((result[0] as Vector3).distance_to((spec[1] as Vector3) * c.tuning.dodge_distance) < 0.03, "tick %d: a full roll: %s" % [at, result[0]])
			check_near(result[1], c.tuning.dodge_time, DT, "seconds")
			c.free()


func test_a_press_without_the_stamina_does_nothing() -> void:
	var c: Character = spawn(Vector3(0, 0, 11))
	var twin: Character = spawn(Vector3(12, 0, 11))
	for each: Character in [c, twin]:
		each.stamina.value = c.tuning.dodge_stamina_cost * 2.0 - 1.0
		_press(each, Vector2(0, 1))
	for i: int in 24:
		c.intent.dodge = true
		c.intent.move = Vector2(1, 0)
		step([c, twin], 1)
	check(c.dodging and c.stamina.value == twin.stamina.value, "nothing paid")
	check((c.global_position - twin.global_position).distance_to(Vector3(-12, 0, 0)) < 0.001, "the roll goes on as it was")
	c.intent.move = Vector2.ZERO
	step([c], seconds(0.3))
	check(not c.dodging, "and no other follows")
	c.stamina.reset()
	step([c], seconds(0.3))
	check(not c.dodging, "not even once there is stamina again")


func test_cancelling_never_adds_to_the_speed_brought_in() -> void:
	await _plank(0.0)
	for fast: float in [0.0, 12.0]:
		for every: int in [1, 3, 8, 13, 20, 25, 26, 27, 30, 35]:
			var c: Character = spawn(HIGH + Vector3(0, 0.51, 0))
			c.velocity = Vector3(0, 0, -fast)
			c.intent.sprint = true
			var limit: float = maxf(fast, c.tuning.sprint_speed)
			var ways: Array[Vector2] = [Vector2(0, 1), Vector2(1, 0), Vector2(-1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(0, -1)]
			var top: float = 0.0
			for i: int in seconds(8.0):
				c.stamina.reset()
				c.global_position.x = HIGH.x
				c.global_position.z = 0.0
				c.intent.move = ways[(i / every) % ways.size()]
				c.intent.dodge = i % every == 0
				step([c], 1)
				if not c.dodging:
					top = maxf(top, c.get_horizontal_speed())
			if every <= 27:
				check(c._motor.show().dodge._entry_speed >= fast - 0.01, "nothing lost: %.2f" % c._motor.show().dodge._entry_speed)
			c.intent.move = Vector2(0, 1)
			while c.dodging:
				step([c], 1)
			top = maxf(top, c.get_horizontal_speed())
			check(c.is_on_floor(), "still on the plank")
			# Turning on the ground is good for a few percent, without dodges too. It must not add up.
			check(top <= limit * 1.05, "from %.0f m/s, a sharp turn every %d ticks: top %.2f" % [fast, every, top])
			c.free()


## Rolls, and presses jump once `at` ticks of it are done. It has 26, so after those the roll ends by itself.
func _bullet(at: int, fast: float, crouch: bool = false) -> Character:
	var c: Character = spawn(HIGH + Vector3(0, 0.51, 70))
	c.velocity = Vector3(0, 0, -fast)
	_press(c, Vector2(1, 0))
	c.intent.move = Vector2.ZERO
	c.intent.crouch = crouch
	step([c], at - 1)
	c.intent.jump = true
	return c


func test_bullet_jump_on_every_tick() -> void:
	await _plank(0.0)
	var shown: Array[String] = []
	for fast: float in [0.0, 12.0]:
		for at: int in range(1, 27):
			var c: Character = _bullet(at, fast)
			var t: MovementTuning = c.tuning
			var jumps: Array[int] = [0]
			c.jumped.connect(func() -> void: jumps[0] += 1)
			var rolling: float = c.get_horizontal_speed()
			var wanted: float = minf(maxf(rolling if at < 26 else 0.0, maxf(fast, t.run_speed)), t.max_horizontal_speed)
			var from: float = c.global_position.y
			step([c], 1)
			check(not c.dodging and not c.is_on_floor() and jumps[0] == 1, "tick %d: ends the roll and jumps" % at)
			check_near(c.get_horizontal_speed(), wanted, 0.01, "from %.0f, tick %d, rolling at %.1f: m/s" % [fast, at, rolling])
			check(c.velocity.x > 0.999 * wanted, "along the roll")
			check_near(c.stamina.value, t.stamina_max - t.dodge_stamina_cost, t.stamina_sprint_drain * DT + 0.01, "no extra price")
			if fast == 0.0 and at % 5 == 1:
				shown.append("tick %d: %.1f" % [at, c.get_horizontal_speed()])
			# As high as any jump, and no faster on the way.
			var top: float = 0.0
			var ticks: int = 0
			while not c.is_on_floor() and ticks < 100:
				step([c], 1)
				ticks += 1
				top = maxf(top, c.global_position.y - from)
				check(c.dodging or c.get_horizontal_speed() <= wanted + 0.01, "no more than that later")
			check_near(top, t.jump_height, 0.03, "metres high")
			check(not c.crouching, "standing")
			c.free()
	print("      m/s after a jump on %s" % ", ".join(shown))


func test_bullet_jump_details() -> void:
	await _plank(0.0)
	# Crouch held: the end of a roll would leave crouch speed, the jump still takes the roll's.
	var low: Character = _bullet(4, 0.0, true)
	step([low], 1)
	check_near(low.get_horizontal_speed(), low.tuning.max_horizontal_speed, 0.01, "with crouch held")
	# After a cancel: the speed of the new roll, in its direction.
	var c: Character = spawn(HIGH + Vector3(0, 0.51, 70))
	_press(c, Vector2(1, 0))
	step([c], 9)
	_press(c, Vector2(-1, 0))
	step([c], 15)
	var rolling: float = c.get_horizontal_speed()
	check(rolling > 10.0 and rolling < 14.0, "rolling at %.1f" % rolling)
	c.intent.jump = true
	c.intent.move = Vector2.ZERO
	step([c], 1)
	check_near(-c.velocity.x, rolling, 0.01, "after a cancel")
	var before: float = c.stamina.value
	step([c], 10)
	check_near(before - c.stamina.value, 0.0, 0.01, "carried speed costs no stamina in the air")
	# Both keys during a roll: a new roll, through the air, that ends as any other.
	var both: Character = spawn(HIGH + Vector3(0, 0.51, 70))
	_press(both, Vector2(1, 0))
	step([both], 9)
	both.intent.jump = true
	_press(both, Vector2(0, 1))
	check(both.dodging and both.velocity.y > 5.0 and both.dodge_direction.z < -0.99, "jump and cancel on one tick: both")
	while both.dodging:
		step([both], 1)
	check_near(both.get_horizontal_speed(), both.tuning.run_speed, 0.01, "at the normal speed after it")
	# Too tired for the new roll: only the jump.
	var tired: Character = spawn(HIGH + Vector3(0, 0.51, 70))
	tired.stamina.value = 40.0
	_press(tired, Vector2(1, 0))
	step([tired], 2)
	tired.intent.jump = true
	_press(tired, Vector2(0, 1))
	check(not tired.dodging and tired.velocity.x > 13.9, "without the stamina it is a bullet jump")


func test_only_a_press_during_the_roll_is_a_bullet_jump() -> void:
	await _plank(0.0)
	# Jump and dodge at once from the ground: the roll follows the rules of the air.
	var c: Character = spawn(HIGH + Vector3(0, 0.51, 70))
	c.intent.jump = true
	_press(c, Vector2(1, 0))
	check(c.dodging and not c.is_on_floor(), "both")
	c.intent.jump = false
	step([c], 3)
	c.intent.jump = true
	step([c], 1)
	check(c.dodging, "a jump press in the air does nothing")
	c.intent.move = Vector2.ZERO
	while c.dodging:
		step([c], 1)
	check_near(c.get_horizontal_speed(), c.tuning.run_speed, 0.01, "ends at the normal speed")
	# Pressed just before landing, then dodged: the roll lands while that jump is still buffered.
	for jump_first: bool in [true, false]:
		var d: Character = spawn(HIGH + Vector3(0, 8.0, 70))
		d.velocity.y = -40.0 # Fast, as a dodge in the air pulls the feet up.
		while d.global_position.y + d.velocity.y * DT * 1.5 > HIGH.y + 0.5:
			step([d], 1)
		d.intent.jump = jump_first
		d.intent.dodge = not jump_first
		d.intent.move = Vector2(1, 0)
		step([d], 1)
		d.intent.jump = true
		d.intent.dodge = jump_first
		step([d], 1)
		var buffered: bool = false
		for i: int in 15:
			check(d.dodging, "no jump out of it: %s, tick %d" % [jump_first, i])
			buffered = buffered or (d.is_on_floor() and d._motor.show()._jump_buffer > DT)
			step([d], 1)
		check(buffered and d.is_on_floor(), "landed while the jump was still buffered")
		# Let go and pressed again, it is one.
		d.intent.jump = false
		step([d], 1)
		d.intent.jump = true
		step([d], 1)
		check(not d.dodging and d.velocity.y > 5.0, "a fresh press is")
		d.free()


func test_bullet_jump_against_a_wall() -> void:
	var c: Character = spawn(Vector3(-3, 0, -5.5)) # As in `test_walls`.
	_press(c, Vector2(0, 1))
	step([c], 6)
	c.intent.jump = true
	step([c], 1)
	check(not c.dodging and c.get_horizontal_speed() < 0.5, "gains nothing: %.2f" % c.get_horizontal_speed())


## In the air at bunny-hop speed: moving along -Z, looking the same way.
func _hopper(at: Vector3, speed: float, ticks: int = 4) -> Character:
	var c: Character = spawn(at)
	c.velocity = Vector3(0, 0, -speed)
	c.intent.jump = true
	step([c], ticks)
	c.intent.jump = false
	check(not c.is_on_floor(), "in the air")
	check_near(c.get_horizontal_speed(), speed, 0.05, "at hop speed")
	return c


func test_works_in_the_air() -> void:
	for ticks: int in [4, 20, 30]: # Rising, near the top, falling.
		var c: Character = _hopper(Vector3(0, 0, 11), 0.0, ticks)
		var twin: Character = _hopper(Vector3(12, 0, 11), 0.0, ticks)
		var before: float = c.stamina.value
		var from: Vector3 = c.global_position
		_press(c, Vector2(1, 0))
		step([twin], 1)
		check(c.dodging, "starts in the air")
		check_near(before - c.stamina.value, c.tuning.dodge_stamina_cost, 0.01, "same cost")
		check_near(c.velocity.y, twin.velocity.y, 0.01, "vertical speed is kept and gravity goes on")
		var travelled: int = 1
		while travelled < 26 and not c.is_on_floor() and not twin.is_on_floor():
			step([c, twin], 1)
			travelled += 1
		if not c.is_on_floor() and not twin.is_on_floor():
			check_near(c.velocity.y, twin.velocity.y, 0.01, "to the end")
		_finish(c, from)
		check_near(c.global_position.x - from.x, c.tuning.dodge_distance, 0.2, "same distance")
		c.free()
		twin.free()


## Beside each dodger falls a twin that crouches from the same tick on, as both pull the feet up.
func test_air_dodges_do_not_change_the_fall() -> void:
	# From a jump, high up: three in a row, the second and third cutting the one before short.
	var c: Character = spawn(HIGH)
	var twin: Character = spawn(HIGH + Vector3(20, 0, 0))
	for each: Character in [c, twin]:
		each.velocity.y = c.tuning.get_jump_velocity()
	twin.intent.crouch = true
	var starts: Array[int] = _count(c)
	var worst: float = 0.0
	for i: int in 65:
		c.intent.move = Vector2(0, 1) if i < 20 else Vector2(1, 0)
		c.intent.dodge = i % 20 == 0
		step([c, twin], 1)
		check(c.dodging, "rolling throughout")
		worst = maxf(worst, absf(c.global_position.y - twin.global_position.y) + absf(c.velocity.y - twin.velocity.y))
	var rolls: int = starts[0]
	check(rolls == 3 and not c.is_on_floor(), "three in one airtime: %d" % rolls)
	check(worst < 0.001, "same height and vertical speed as without, to %.4f" % worst)


func test_dodging_does_not_prolong_a_jump() -> void:
	var plain: Array = _airtime(0)
	for every: int in [1, 7, 26, 27, 28, 30]:
		var dodging: Array = _airtime(every)
		check(dodging[0] <= plain[0] + 1 and dodging[1] <= plain[1] + 0.01,
				"a dodge every %d ticks: %d ticks up to %.2f m, a crouch jump %d up to %.2f" % [every, dodging[0], dodging[1], plain[0], plain[1]])


## [ticks in the air, greatest height] of a jump with a dodge every so many ticks. Without any, crouch is held,
## which pulls the feet up as a dodge does.
func _airtime(dodge_every: int) -> Array:
	var c: Character = spawn(Vector3(0, 0, 18))
	c.intent.jump = true
	step([c], 1)
	var ticks: int = 0
	var highest: float = 0.0
	while ticks < 200 and (ticks == 0 or not c.is_on_floor()):
		c.stamina.reset()
		c.intent.crouch = dodge_every == 0
		c.intent.dodge = dodge_every > 0 and ticks % dodge_every == 0
		step([c], 1)
		ticks += 1
		highest = maxf(highest, c.global_position.y)
	c.free()
	return [ticks, highest]


func test_with_a_jump_at_once_both_happen() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	c.intent.jump = true
	var jumps: Array[int] = [0]
	c.jumped.connect(func() -> void: jumps[0] += 1)
	_press(c, Vector2(1, 0))
	check(c.dodging and jumps[0] == 1 and c.velocity.y > 5.0, "a jump and a dodge on one tick")
	step([c], 5)
	check(not c.is_on_floor() and c.velocity.x > 10.0, "sideways through the air")


func _slider(at: Vector3) -> Character:
	var c: Character = spawn(at)
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], seconds(0.6))
	c.intent.crouch = true
	step([c], 6)
	check(c.sliding, "slides")
	return c


func test_out_of_a_slide() -> void:
	var c: Character = _slider(Vector3(0, 0, 18))
	var speed: float = c.get_horizontal_speed()
	var from: Vector3 = c.global_position
	var changes: Array[bool] = []
	c.slide_changed.connect(func(now: bool) -> void: changes.append(now))
	_press(c, Vector2(1, 0))
	check(c.dodging and not c.sliding and changes == [false], "ends the slide and rolls at once")
	while c.dodging:
		step([c], 1)
		check(not c.sliding, "no slide in it")
	check_near(c.global_position.x - from.x, c.tuning.dodge_distance, 0.3, "metres sideways")
	check(c.crouching, "crouch still held: ends crouched")
	check(c.get_horizontal_speed() > speed * 0.9, "with the speed of the slide: %.2f of %.2f m/s" % [c.get_horizontal_speed(), speed])


func test_both_keys_at_once_roll() -> void:
	var c: Character = spawn(Vector3(3, 0, 18))
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], seconds(0.6))
	c.intent.crouch = true
	_press(c)
	check(c.dodging and not c.sliding, "a roll, not a slide")


func test_slide_on_landing_from_an_air_dodge() -> void:
	var c: Character = _hopper(Vector3(0, 0, 18), 9.0, 2)
	c.intent.sprint = true
	_press(c, Vector2(0, 1))
	c.intent.crouch = true
	while not c.is_on_floor():
		step([c], 1)
	step([c], 1)
	check(c.sliding, "crouch held from the air slides on landing")


func test_no_firing() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	step([c], seconds(1.0))
	var shots: Array[int] = [0]
	c.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void: shots[0] += 1)
	c.intent.fire = true
	_press(c, Vector2(0, 1))
	while c.dodging:
		check(shots[0] == 0 and not c.weapons.is_ready_to_fire(), "no shot during the roll")
		step([c], 1)
	step([c], 2)
	check(shots[0] > 0, "the held trigger fires right after it")
	c.intent.fire = false
	equip(c, &"katana")
	step([c], seconds(1.2))
	var swings: Array[int] = [0]
	c.melee_swung.connect(func(_w: WeaponInstance) -> void: swings[0] += 1)
	c.intent.fire = true
	_press(c, Vector2(0, -1))
	step([c], 2)
	check(c.dodging and swings[0] == 1, "but the katana cuts during a roll, on the press")


func test_rolling_up_to_someone_and_cutting_lands_at_once() -> void:
	var c: Character = spawn(Vector3(0, 0, 14))
	var victim: Character = spawn(Vector3(0, 0, 8.6), 1)
	equip(c, &"katana")
	step([c], seconds(1.2))
	_press(c, Vector2(0, 1))
	while c.dodging and c.global_position.z - victim.global_position.z > 1.6:
		step([c], 1)
	check(c.dodging, "still rolling when in reach")
	c.intent.fire = true
	step([c], int(ceil(c.weapons.current.def.melee_hit_delay * Engine.physics_ticks_per_second)) + 2)
	check(victim.health < Character.MAX_HEALTH, "the cut lands without waiting for the roll to end")


func test_a_cut_under_way_carries_through_a_roll() -> void:
	var c: Character = spawn(Vector3(0, 0, 10))
	var victim: Character = spawn(Vector3(0, 0, 8.6), 1)
	equip(c, &"katana")
	step([c], seconds(1.2))
	c.intent.fire = true
	step([c], 2)
	c.intent.fire = false
	_press(c, Vector2(1, 0))
	step([c], seconds(0.3))
	check(victim.health < Character.MAX_HEALTH, "still lands")


func test_reload_waits() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	step([c], seconds(1.0))
	c.weapons.current.magazine = 5
	c.intent.reload = true
	step([c], seconds(0.5))
	var progress: float = c.weapons.get_reload_progress()
	check(progress > 0.1, "reloading")
	_press(c, Vector2(0, 1))
	while c.dodging:
		check_near(c.weapons.get_reload_progress(), progress, 0.02, "stands still in the roll")
		step([c], 1)
	step([c], seconds(c.weapons.current.def.reload_time))
	check(c.weapons.current.magazine == c.weapons.current.def.magazine_size, "and finishes after it")
	step([c], seconds(1.2))
	c.weapons.current.magazine = 5
	_press(c, Vector2(0, -1))
	c.intent.reload = true
	step([c], 1)
	check(not c.weapons.is_reloading(), "none starts in a roll")


func test_weapon_switch_works() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	_press(c, Vector2(0, 1))
	c.intent.select_weapon = &"pistol"
	step([c], 1)
	check(c.dodging and c.weapons.current.def.id == &"pistol", "switches")


func test_speed_after_it() -> void:
	for spec: Array in [["let go", Vector2.ZERO, false, false, "run_speed"], ["running", Vector2(0, 1), false, false, "run_speed"],
			["sprinting", Vector2(0, 1), true, false, "sprint_speed"], ["crouching", Vector2(0, 1), false, true, "crouch_speed"]]:
		for jumps: bool in [false, true]:
			var c: Character = spawn(Vector3(0, 0, 18))
			_press(c, Vector2(0, 1))
			c.intent.move = spec[1]
			c.intent.sprint = spec[2]
			c.intent.crouch = spec[3]
			var limit: float = c.tuning.get(spec[4])
			var ticks: int = 0
			while c.dodging:
				ticks += 1
				c.intent.jump = jumps and ticks >= 26 # As the roll is over.
				step([c], 1)
			check(c.get_horizontal_speed() <= limit + 0.01, "from a standstill, %s: %.2f m/s" % [spec[0], c.get_horizontal_speed()])
			if jumps:
				check(not c.is_on_floor(), "jumps straight out of it")
				check_near(c.get_horizontal_speed(), limit, 0.01, "%s: jumps at the normal speed" % spec[0])
			for i: int in 30:
				step([c], 1)
				check(c.get_horizontal_speed() <= limit + 0.01, "%s: stays there" % spec[0])
			c.free()


func test_keeps_the_speed_brought_in() -> void:
	for move: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1)]:
		for sprint: bool in [false, true]:
			# High enough to stay in the air throughout.
			var c: Character = spawn(HIGH)
			c.velocity = Vector3(0, 0, -13)
			c.intent.sprint = sprint
			_press(c, move)
			while c.dodging:
				c.intent.move = Vector2.ZERO
				step([c], 1)
			var flat: Vector3 = Vector3(c.velocity.x, 0, c.velocity.z)
			check_near(flat.length(), 13.0, 0.01, "%s: m/s after an air dodge at 13" % move)
			check(flat.normalized().dot(Vector3(move.x, 0, -move.y)) > 0.999, "%s: in the new direction" % move)
			c.free()
	# On the ground, with the jump timed to the end, nothing is lost either.
	var hop: Character = _hopper(Vector3(0, 0, 18), 12.0, 34) # Lands during the roll.
	_press(hop, Vector2(1, 0))
	while hop.dodging:
		hop.intent.jump = hop.dodging and hop._motor.dodge.progress > 0.95
		step([hop], 1)
	check(not hop.is_on_floor() and hop.velocity.y > 5.0, "hops on")
	check_near(hop.get_horizontal_speed(), 12.0, 0.01, "at the speed it came with")


func test_a_wall_still_takes_the_speed() -> void:
	var c: Character = _hopper(Vector3(-3, 0, -4.5), 0.0, 2)
	c.velocity.z = -13.0
	_press(c, Vector2(0, 1))
	while c.dodging:
		step([c], 1)
	check(c.get_horizontal_speed() < 0.5, "nothing left after a wall: %.2f" % c.get_horizontal_speed())


func test_a_jump_out_of_it_costs_nothing_more() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	c.intent.sprint = true
	_press(c, Vector2(0, 1))
	while c.dodging:
		c.intent.jump = c.get_horizontal_speed() < 8.0
		step([c], 1)
	step([c], 1)
	check(not c.is_on_floor() and c.get_horizontal_speed() > c.tuning.run_speed + 0.2, "jumps at %.2f m/s" % c.get_horizontal_speed())
	var before: float = c.stamina.value
	step([c], 16)
	check(c.stamina.value >= before - 0.01, "speed in the air costs no stamina")


## Travel over a level floor for `duration`. `dodges` = "" | ground | air | slide says where a dodge is
## made, as soon as the last one is over; "cancel" cuts each roll short halfway, by turns to both sides, and
## "bullet" is a dodge on the ground with a jump two ticks later. Returns [top speed outside rolls, average speed, rolls, top at the end].
func _travel(c: Character, dodges: String, hops: bool, strafes: bool, duration: float, tireless: bool) -> Array[float]:
	c.stamina.reset()
	var from: Vector3 = c.global_position
	var top: float = 0.0
	var rolls: int = 0
	var last: float = 0.0
	for i: int in seconds(duration):
		if tireless:
			c.stamina.reset()
		var grounded: bool = c.is_on_floor()
		var ready: bool = c.stamina.can_spend(c.tuning.dodge_stamina_cost)
		c.intent.move = Vector2(0, 1)
		c.intent.yaw = 0.0
		if strafes and not c.dodging:
			# Best case: look along the motion and push straight across it.
			c.intent.yaw = atan2(-c.velocity.x, -c.velocity.z)
			if not grounded:
				c.intent.move = Vector2(1.0 if c.velocity.x < 0.0 else -1.0, 0)
		c.intent.dodge = ready and not c.dodging and ((dodges in ["ground", "bullet"] and grounded) \
				or (dodges == "air" and not grounded) or (dodges == "slide" and c.sliding))
		if dodges == "cancel":
			c.intent.dodge = ready and i % 13 == 0
		if c.intent.dodge:
			c.intent.move = Vector2(0, 1) # Straight ahead.
			if dodges == "cancel":
				c.intent.move = [Vector2(0, 1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)][(i / 13) % 4]
		if dodges == "slide":
			c.intent.crouch = not c.dodging and (c.sliding or (ready and c.sprinting and grounded and i % 2 == 0))
		# On the ground a jump would come first, so leave it out when a roll or slide is due.
		var due: bool = ready and dodges in ["ground", "slide", "bullet"]
		# Pressed in the last tick of a roll as well, so that no friction gets in between.
		var free: bool = not c.dodging or c._motor.dodge.progress > 0.99
		c.intent.jump = hops and grounded and free and not c.intent.jump and not due and c.get_horizontal_speed() > c.tuning.run_speed + 0.2
		if dodges == "bullet" and c.dodging:
			c.intent.jump = c._motor.show().dodge._tick == 2
		var was: bool = c.dodging
		step([c], 1)
		rolls += int(c.dodging and (not was or c._motor.show().dodge._tick == 1))
		if not c.dodging:
			last = c.get_horizontal_speed()
			top = maxf(top, last)
	var average: float = from.distance_to(c.global_position) / duration
	c.intent.jump = false
	while c.dodging:
		# So that a chain of cancels, all one long roll, shows its speed too.
		step([c], 1)
		last = c.get_horizontal_speed()
	return [maxf(top, last), average, rolls, last]


func test_dodge_chains_do_not_build_speed() -> void:
	await _plank(0.0, 1500.0)
	# With the real stamina, and with stamina that never runs out: many times more dodges.
	for tireless: bool in [false, true]:
		var results: Dictionary[String, Array] = {}
		print("      %s:" % ("endless stamina" if tireless else "normal stamina"))
		for way: Array in [["sprint", "", false, false], ["sprint + ground", "ground", false, false], ["sprint + slide", "slide", false, false],
				["hops", "", true, false], ["hops + ground", "ground", true, false], ["hops + air", "air", true, false],
				["hops + slide", "slide", true, false], ["strafe hops", "", true, true], ["strafe hops + ground", "ground", true, true],
				["strafe hops + air", "air", true, true], ["strafe hops + slide", "slide", true, true],
				["sprint + cancel", "cancel", false, false], ["hops + cancel", "cancel", true, false], ["strafe hops + cancel", "cancel", true, true],
				["bullet jump + hops", "bullet", true, false], ["bullet jump + strafes", "bullet", true, true]]:
			var c: Character = spawn(HIGH + Vector3(0, 0.51, 740))
			c.intent.move = Vector2(0, 1)
			c.intent.sprint = true
			step([c], seconds(0.6))
			var r: Array = _travel(c, way[1], way[2], way[3], 30.0, tireless)
			results[way[0]] = r
			print("      %-21s top %5.2f m/s, average over 30 s %5.2f m/s, %2d rolls, %5.2f m/s at the end" % ([way[0]] + r))
			check(c.global_position.y > HIGH.y, "still on the plank")
			c.free()
		# The exception: it adds speed that hopping then keeps, up to the general limit.
		for bullet: String in ["bullet jump + hops", "bullet jump + strafes"]:
			var limit: float = preload("res://game/tuning/movement.tres").max_horizontal_speed
			check(results[bullet][0] <= limit + 0.01 and results[bullet][0] > limit - 0.1, "%s: top %.2f" % [bullet, results[bullet][0]])
		for base: String in ["sprint", "hops", "strafe hops"]:
			for kind: String in [" + ground", " + air", " + slide", " + cancel"]:
				if not results.has(base + kind):
					continue
				var r: Array = results[base + kind]
				check(r[2] >= (10 if tireless else 1), "%s really dodges" % (base + kind))
				# A sideways roll that ends in the air leaves a little room for an air strafe, as any turn in the air does.
				check(r[0] <= results[base][0] + (0.15 if kind == " + cancel" else 0.05), "%s: top %.2f, without %.2f" % [base + kind, r[0], results[base][0]])
				# Each roll is a short burst, which is its purpose; that and no more may show in the average.
				var t: MovementTuning = preload("res://game/tuning/movement.tres")
				var burst: float = r[2] * maxf(0.0, t.dodge_distance - results[base][1] * t.dodge_time) / 30.0
				check(r[1] <= results[base][1] + burst + 0.1, "%s: average %.2f, without %.2f, bursts %.2f" % [base + kind, r[1], results[base][1], burst])


func test_death_and_respawn_clear_it() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	_press(c, Vector2(0, 1))
	step([c], 3)
	c.kill()
	check(not c.dodging and c.get_horizontal_speed() <= c.tuning.run_speed + 0.01, "a corpse does not roll on")
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 18)))
	check(not c.dodging and not c.crouching, "stands after respawning")
	_press(c, Vector2(0, 1))
	check(c.dodging, "ready at once")
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 18)))
	step([c], 2)
	check(not c.dodging and c.get_horizontal_speed() < 0.1, "a teleport stops it")


func test_key_and_camera() -> void:
	var c: Character = spawn(Vector3(0, 0, 11))
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.set_physics_process(false)
	rig.set_process(false)
	check(InputMap.action_get_events(&"dodge").any(func(e: InputEvent) -> bool:
		return e is InputEventKey and (e as InputEventKey).physical_keycode == KEY_V), "on V")
	Input.action_press(&"move_right")
	var event: InputEventAction = InputEventAction.new()
	event.action = &"dodge"
	event.pressed = true
	rig._unhandled_input(event)
	var steepest: float = 0.0
	var before: float = 0.0
	var jerk: float = 0.0
	for i: int in 28:
		rig._physics_process(DT)
		step([c], 1)
		if i == 0:
			check(c.dodging and c.dodge_direction.x > 0.99, "V with D rolls to the right")
		rig._update_camera(DT)
		var tilt: float = rad_to_deg(rig.camera.global_rotation.z)
		jerk = maxf(jerk, absf(tilt - before))
		before = tilt
		steepest = minf(steepest, tilt)
	Input.action_release(&"move_right")
	check_near(steepest, -c.tuning.dodge_camera_tilt_deg, 0.2, "leans right, degrees")
	check(jerk < 1.0, "smoothly: at most %.2f degrees a tick" % jerk)
	check(not c.dodging and (-rig.camera.global_basis.z).angle_to(c.get_aim_direction()) < 0.001 and absf(before) < 0.01, "level again at the end")


func test_cutting_a_roll_short_eases_the_view_over() -> void:
	var c: Character = spawn(Vector3(0, 0, 11))
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.spectate = true
	rig.set_physics_process(false)
	rig.set_process(false)
	rig.viewmodel.set_process(false)
	for jumps: bool in [false, true]:
		for at: int in [4, 8, 13, 20]:
			c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 11)))
			step([c], 4)
			var by: String = "%s on tick %d" % ["jump" if jumps else "cancel", at]
			var before: Vector2 = Vector2.ZERO
			var lowered: float = 0.0
			var worst: float = 0.0
			var drop: float = 0.0
			for i: int in at + 27:
				c.intent.move = Vector2(1, 0) if i < at else Vector2(-1, 0)
				c.intent.dodge = i == 0 or (i == at and not jumps)
				c.intent.jump = i == at and jumps
				step([c], 1)
				c.intent.move = Vector2.ZERO
				rig._update_camera(DT)
				rig.viewmodel._process(DT)
				worst = maxf(worst, rad_to_deg(rig._dodge_tilt.distance_to(before)))
				drop = maxf(drop, absf(rig.viewmodel._lowered - lowered))
				before = rig._dodge_tilt
				lowered = rig.viewmodel._lowered
				if jumps and i == at + 7:
					check(before.length() < 0.001 and lowered < 0.01, "%s: level after 0.1 s" % by)
			check(worst < 1.8, "%s: camera leans at most %.2f degrees a tick" % [by, worst])
			check(drop < 0.3, "%s: weapon moves at most %.2f a tick" % [by, drop])
			check(not c.dodging and before.length() < 0.001 and lowered < 0.01, "%s: level again at the end" % by)
