extends TestBase
## The hammer as a power weapon (ticket #100): when it hits, how wide, and the lunge: only at an enemy under the crosshair, in sight and in reach, on top
## of the wielder's own movement and never at the cost of any, out of every move, the same in script and in C++, and for bots by the same rule.

const HAMMER: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
const KATANA: WeaponDef = preload("res://game/weapons/defs/katana.tres")
const MovesRun: GDScript = preload("res://tests/moves_run.gd")
## On a large empty floor of its own, so that nothing is in the way.
const SPOT: Vector3 = Vector3(0, 60, 0)
## A body on the ground at this distance is out of the reach of a blow and well in that of a lunge.
const AWAY: float = 3.8

## Ticks from that of the press to that of the blow.
var hit_ticks: int = ceili(HAMMER.melee_hit_delay / DT)
var _lunges: Array[Array] = []


func setup() -> void:
	await super()
	await _block(SPOT + Vector3(0, -0.5, 0), Vector3(90, 1, 90))


func _block(at: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	body.position = at
	add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame
	return body


func _armed(at: Vector3 = SPOT, team: int = 0) -> Character:
	var c: Character = spawn(at, team)
	c.weapons.take(HAMMER, 5, 0)
	equip(c, &"hammer")
	c.lunged.connect(func(target: Character, distance: float) -> void: _lunges.append([target, distance]))
	_lunges.clear()
	return c


func _swing(c: Character, others: Array[Character] = []) -> void:
	c.intent.fire_pressed = true
	for i: int in hit_ticks + 1:
		step([c], 1)
		step(others, 1)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- The swing ----------------------------------------------------------------------------------

func test_the_clock_of_a_swing() -> void:
	var c: Character = _armed()
	var swings: Array[int] = []
	var hits: Array[int] = []
	var tick: Array[int] = [0]
	c.melee_swung.connect(func(_w: WeaponInstance) -> void: swings.append(tick[0]))
	c.shockwave_released.connect(func(_w: WeaponInstance, _at: Vector3, _v: Array[Character]) -> void: hits.append(tick[0]))
	for i: int in 100:
		tick[0] = i
		c.intent.fire_pressed = true
		step([c], 1)
	check(swings[0] == 0, "on the tick of the press")
	check(hits[0] <= 8, "the blow comes %.3f s after it, less than before (0.188)" % (hits[0] * DT))
	check(swings[1] <= 45, "the next swing %.3f s after it, a miss or not (before: 1.0)" % (swings[1] * DT))
	check(HAMMER.melee_range > KATANA.melee_range and HAMMER.melee_arc_deg > KATANA.melee_arc_deg, "longer and wider than the katana")
	# The pictures come down as the blow lands.
	check_near(HAMMER.swing_sec * Viewmodel.SMASH_HIT, HAMMER.melee_hit_delay, 0.004, "first person")
	check_near(0.4 / HAMMER.swing_clip_speed, HAMMER.melee_hit_delay, 0.004, "as others see it")


func test_the_arc() -> void:
	for degrees: float in [0.0, 40.0, 58.0, 64.0, 90.0, 180.0]:
		for side: float in [-1.0, 1.0]:
			var c: Character = _armed()
			var enemy: Character = spawn(SPOT + Vector3(0, 0, -2.0).rotated(Vector3.UP, deg_to_rad(degrees * side)), 1)
			c.intent.pitch = 1.2 # Over their heads.
			_swing(c)
			check(enemy.alive == (degrees > 61.0), "%.0f degrees: %s" % [degrees * side, "alive" if enemy.alive else "dead"])
			check(_lunges.is_empty(), "%.0f degrees: and no lunge" % degrees)
			c.free()
			enemy.free()


# --- When it lunges -----------------------------------------------------------------------------

func test_only_at_an_enemy_under_the_crosshair() -> void:
	var c: Character = _armed()
	var enemy: Character = spawn(SPOT + Vector3(0, 0, -AWAY), 1)
	var chest: Vector3 = enemy.get_aim_point()
	for spec: Array in [["at the chest", chest, true], ["at the head", enemy.get_head_position(), true], ["at the edge of the body", chest + Vector3(0.27, 0, 0), true],
			["just beside", chest + Vector3(0.45, 0, 0), false], ["over the head", chest + Vector3(0, 1.0, 0), false], ["at the ground before them", chest + Vector3(0, -1.6, 1.8), false],
			["away", chest + Vector3(0, 0, 20), false]]:
		c.respawn(Transform3D(Basis.IDENTITY, SPOT))
		c.weapons.take(HAMMER, 5, 0)
		equip(c, &"hammer")
		enemy.respawn(Transform3D(Basis.IDENTITY, SPOT + Vector3(0, 0, -AWAY)))
		_lunges.clear()
		aim(c, spec[1])
		c.intent.fire_pressed = true
		step([c], 1)
		check(_lunges.size() == int(spec[2]), "%s: %s" % [spec[0], "a lunge on the tick of the click" if spec[2] else "no lunge"])
		step([c], hit_ticks)
		check((_flat(c.global_position, SPOT) > 2.0) == spec[2], "%s: moved %.2f m" % [spec[0], _flat(c.global_position, SPOT)])
		check(enemy.alive != spec[2], "%s: %s" % [spec[0], "alive" if enemy.alive else "dead"])


func test_not_at_these() -> void:
	var c: Character = _armed()
	var other: Character = spawn(SPOT + Vector3(0, 0, -AWAY), 0)
	aim(c, other.get_aim_point())
	_swing(c)
	check(_lunges.is_empty() and _flat(c.global_position, SPOT) < 0.01, "a team-mate")
	other.set_team(1)
	other.kill()
	step([c], seconds(1.0))
	_swing(c)
	check(_lunges.is_empty(), "somebody dead")
	other.free()
	# Somebody behind a team-mate is as open to it as to a bullet.
	var mate: Character = spawn(SPOT + Vector3(0, 0, -2.0), 0)
	other = spawn(SPOT + Vector3(0, 0, -AWAY), 1)
	step([c], seconds(1.0))
	check(c.weapons.find_lunge_target(HAMMER) == other, "a team-mate does not hide them")
	mate.free()
	var wall: StaticBody3D = await _block(SPOT + Vector3(0, 1.5, -1.5), Vector3(4, 3, 0.1))
	_swing(c)
	check(_lunges.is_empty() and _flat(c.global_position, SPOT) < 0.01 and other.health == Character.MAX_HEALTH, "somebody behind a wall")
	wall.free()
	await get_tree().physics_frame
	other.respawn(Transform3D(Basis.IDENTITY, SPOT + Vector3(0, 0, -HAMMER.lunge_reach - 0.7)))
	step([c], seconds(1.0))
	aim(c, other.get_aim_point())
	_swing(c)
	check(_lunges.is_empty() and _flat(c.global_position, SPOT) < 0.01, "somebody out of reach")


func test_without_a_charge_or_with_another_weapon() -> void:
	var c: Character = _armed()
	var enemy: Character = spawn(SPOT + Vector3(0, 0, -AWAY), 1)
	aim(c, enemy.get_aim_point())
	c.weapons.current.magazine = 0
	_swing(c)
	check(_lunges.is_empty() and _flat(c.global_position, SPOT) < 0.01, "a spent hammer does nothing")
	c.respawn(Transform3D(Basis.IDENTITY, SPOT))
	equip(c, &"katana")
	aim(c, enemy.get_aim_point())
	c.intent.fire = true
	step([c], hit_ticks)
	check(_lunges.is_empty() and _flat(c.global_position, SPOT) < 0.01, "nor does the katana lunge")


func test_the_tolerance() -> void:
	check(HAMMER.lunge_tolerance == 0.0, "none, as it comes")
	var c: Character = _armed()
	var enemy: Character = spawn(SPOT + Vector3(0, 0, -AWAY), 1)
	aim(c, enemy.get_aim_point() + Vector3(0.7, 0, 0))
	step([c], 1)
	var def: WeaponDef = HAMMER.duplicate() as WeaponDef
	for spec: Array in [[0.0, false], [0.2, false], [0.4, true]]:
		def.lunge_tolerance = spec[0]
		check((c.weapons.find_lunge_target(def) == enemy) == spec[1], "%.1f m, aiming 0.32 m beside them" % spec[0])
	await _block(SPOT + Vector3(0, 1.5, -1.5), Vector3(4, 3, 0.1))
	check(c.weapons.find_lunge_target(def) == null, "never through a wall")


# --- What it does -------------------------------------------------------------------------------

## Brings somebody into a movement and lets them swing at an enemy, or without one. Everything of it, tick by tick.
func _go(way: String, aimed: bool) -> Dictionary:
	var c: Character = _armed(SPOT + Vector3(0, 0, 20))
	c.intent.sprint = true
	c.intent.move = Vector2(0, 1) if way != "stand" else Vector2.ZERO
	step([c], 40)
	if way in ["jump", "fall"]:
		c.intent.jump = true
		step([c], 8 if way == "jump" else 34)
	elif way == "slide":
		c.intent.crouch = true
		step([c], 6)
	elif way == "dodge":
		c.intent.dodge = true
		step([c], 10)
	elif way == "hop":
		c.velocity = Vector3(3, 5, -13.6)
		step([c], 2)
	var enemy: Character = spawn(Vector3(c.global_position.x, SPOT.y, c.global_position.z - 3.6), 1)
	if not aimed:
		enemy.global_position.x += 30.0
	aim(c, Vector3(c.global_position.x, SPOT.y + 1.2, c.global_position.z - 3.6))
	var from: Vector3 = c.global_position
	var speeds: PackedVector3Array = []
	var pools: PackedFloat64Array = []
	c.intent.fire_pressed = true
	for i: int in hit_ticks + 1:
		step([c], 1)
		speeds.append(c.velocity)
		pools.append(c.stamina.value)
	var result: Dictionary = {"moved": _flat(c.global_position, from), "speeds": speeds, "pools": pools, "dead": not enemy.alive, "lunges": _lunges.duplicate(true),
			"doing": [c.sliding, c.dodging, c.is_on_floor(), c.sprinting]}
	c.free()
	enemy.free()
	return result


func test_out_of_every_move_and_at_no_cost() -> void:
	for native: bool in [true, false]:
		PerfSwitches.turn("native_motor", native)
		for way: String in ["stand", "sprint", "jump", "fall", "hop", "slide", "dodge"]:
			var plain: Dictionary = _go(way, false)
			var with: Dictionary = _go(way, true)
			var said: String = "%s (%s)" % [way, "C++" if native else "script"]
			check(plain.lunges.is_empty() and with.lunges.size() == 1, "%s: one lunge" % said)
			check(with.dead, "%s: the blow lands at the end of it" % said)
			check(with.moved > plain.moved + 0.5, "%s: %.2f m instead of %.2f" % [said, with.moved, plain.moved])
			check(with.pools == plain.pools, "%s: no stamina" % said)
			check(with.doing == plain.doing, "%s: whatever it was doing goes on: %s, %s" % [said, with.doing, plain.doing])
			var least: float = INF
			for i: int in with.speeds.size():
				least = minf(least, Vector2(with.speeds[i].x, with.speeds[i].z).length() - Vector2(plain.speeds[i].x, plain.speeds[i].z).length())
			check(least > -0.001, "%s: never slower than without (%.4f)" % [said, least])
			if way != "fall": # That one may land a tick sooner.
				check(with.speeds == plain.speeds, "%s: the own speed is the same to the last bit, up and down too" % said)
	PerfSwitches.turn("native_motor", PerfSwitches.LIST["native_motor"][0])


func test_other_moves_start_during_it() -> void:
	for act: String in ["jump", "dodge", "steer", "turn"]:
		var c: Character = _armed()
		var enemy: Character = spawn(SPOT + Vector3(0, 0, -AWAY), 1)
		aim(c, enemy.get_aim_point())
		c.intent.fire_pressed = true
		step([c], 2)
		var left: float = c.stamina.value
		c.intent.jump = act == "jump"
		c.intent.dodge = act == "dodge"
		c.intent.move = Vector2(1, 0) if act in ["steer", "dodge"] else Vector2.ZERO
		c.intent.yaw = 0.5 if act == "turn" else 0.0
		step([c], 1)
		match act:
			"jump": check(c.velocity.y > 5.0 and not c.is_on_floor(), "a jump on its tick: %s" % c.velocity)
			"dodge": check(c.dodging and c.stamina.value < left - 20.0, "a roll on its tick")
			"steer": check(c.velocity.x > 0.5, "steering: %s" % c.velocity)
			"turn": check(c.yaw == 0.5, "the view is free")
		step([c], hit_ticks)
		check(_flat(c.global_position, SPOT) > 2.0, "%s: and the lunge goes on: %.2f m" % [act, _flat(c.global_position, SPOT)])
		c.free()
		enemy.free()


func test_it_lands_wherever_they_go() -> void:
	for spec: Array in [["runs away", Vector3(0, 0, -9.5)], ["comes closer", Vector3(0, 0, 9.5)], ["runs to the side", Vector3(9.5, 0, 0)], ["hops away", Vector3(4, 6, -12)]]:
		var c: Character = _armed()
		var enemy: Character = spawn(SPOT + Vector3(0, 0, -HAMMER.lunge_reach - 0.2), 1)
		aim(c, enemy.get_aim_point())
		enemy.velocity = spec[1]
		if spec[1].y == 0.0:
			enemy.intent.yaw = atan2(-spec[1].x, -spec[1].z)
			enemy.intent.move = Vector2(0, 1)
			enemy.intent.sprint = true
		_swing(c, [enemy])
		check(_lunges.size() == 1 and not enemy.alive, "somebody at the limit of it who %s" % spec[0])
		check(c.global_position.distance_to(enemy.global_position) > 0.7, "%s: not into them: %.3f m" % [spec[0], c.global_position.distance_to(enemy.global_position)])
		c.free()
		enemy.free()
	# They die in the middle of it, or are gone: it goes on where it was going.
	for gone: bool in [false, true]:
		var c: Character = _armed()
		var enemy: Character = spawn(SPOT + Vector3(0, 0, -AWAY), 1)
		aim(c, enemy.get_aim_point())
		c.intent.fire_pressed = true
		step([c], 3)
		if gone:
			enemy.free()
		else:
			enemy.kill()
		step([c], hit_ticks)
		check(_flat(c.global_position, SPOT) > 2.0 and c.weapons.current.magazine == 4, "%s in the middle: %.2f m" % ["gone" if gone else "dead", _flat(c.global_position, SPOT)])
		c.free()


func test_no_farther_than_to_them() -> void:
	for distance: float in [0.8, 1.2, 2.0, 3.0]:
		var c: Character = _armed()
		var enemy: Character = spawn(SPOT + Vector3(0.1, 0, -distance), 1)
		aim(c, enemy.get_aim_point())
		_swing(c)
		check(not enemy.alive and _flat(c.global_position, enemy.global_position) > 0.75, "%.1f m: stops %.2f m from them" % [distance, _flat(c.global_position, enemy.global_position)])
		check(absf(c.global_position.x) < 0.1, "%.1f m: not round them" % distance)
		c.free()
		enemy.free()


func test_up_and_down_only_in_the_air() -> void:
	await _block(SPOT + Vector3(0, 0.6, -5.0), Vector3(6, 1.2, 4))
	var c: Character = _armed()
	var enemy: Character = spawn(SPOT + Vector3(0, 1.2, -AWAY), 1)
	aim(c, enemy.get_aim_point())
	_swing(c)
	check(_lunges.size() == 1 and c.is_on_floor() and c.global_position.y < SPOT.y + 0.05, "on the ground it stays there: %s" % c.global_position)
	c.respawn(Transform3D(Basis.IDENTITY, SPOT + Vector3(0, 0.6, 0)))
	c.weapons.take(HAMMER, 5, 0)
	equip(c, &"hammer")
	enemy.respawn(Transform3D(Basis.IDENTITY, SPOT + Vector3(0, 1.2, -AWAY)))
	c.global_position = SPOT + Vector3(0, 0.6, 0)
	c.velocity = Vector3.ZERO
	step([c], 1)
	aim(c, enemy.get_aim_point())
	_lunges.clear()
	var before: float = c.global_position.y
	c.intent.fire_pressed = true
	step([c], hit_ticks + 1)
	var fallen: float = 0.5 * c.tuning.gravity * pow((hit_ticks + 1) * DT, 2.0)
	check(_lunges.size() == 1 and not enemy.alive and c.global_position.y > before - fallen + 0.2, "in the air it goes up to them: %.2f m, without it %.2f" % [
			c.global_position.y - before, -fallen])


func test_walls_ledges_and_the_speed_limit() -> void:
	# A wall beside the way, met at an angle: along it, as anybody that fast. What was the body's own along the wall stays.
	var c: Character = _armed(SPOT + Vector3(20, 0, 0))
	await _block(SPOT + Vector3(20.0, 1.5, -3.0), Vector3(0.4, 3, 4))
	c.global_position = SPOT + Vector3(19.0, 0, -1.0)
	c.lunge(Vector3(10, 0, -18), 8)
	step([c], 12)
	check(c.global_position.x < SPOT.x + 19.45 and c.global_position.z < SPOT.z - 2.5, "along a wall: %s" % c.global_position)
	check(c.get_horizontal_speed() < 0.1, "and nothing of it is left: %s" % c.velocity)
	# Off an edge like any run, in the air from there.
	c.respawn(Transform3D(Basis.IDENTITY, SPOT + Vector3(0, 0, -44.0)))
	c.lunge(Vector3(0, 0, -22), 8)
	step([c], 12)
	check(not c.is_on_floor() and c.global_position.y < SPOT.y - 0.05 and c.global_position.y > SPOT.y - 1.0, "off an edge: %s" % c.global_position)
	# The limit is for the body's own speed, as always.
	c.respawn(Transform3D(Basis.IDENTITY, SPOT))
	c.velocity = Vector3(0, 6, -c.tuning.max_horizontal_speed)
	step([c], 1)
	c.lunge(Vector3(0, 0, -22), 8)
	var from: Vector3 = c.global_position
	step([c], 8)
	check_near(from.z - c.global_position.z, (c.tuning.max_horizontal_speed + 22.0) * 8 * DT, 0.02, "on top of a bunny hop at full speed")
	check_near(c.get_horizontal_speed(), c.tuning.max_horizontal_speed, 0.001, "which goes on")


func test_what_ends_it() -> void:
	for what: String in ["throw", "switch", "death"]:
		var c: Character = _armed()
		var enemy: Character = spawn(SPOT + Vector3(0, 0, -AWAY), 1)
		aim(c, enemy.get_aim_point())
		c.intent.fire_pressed = true
		step([c], 3)
		match what:
			"throw": c.apply_knockback(Vector3(0, 5, 8), enemy, &"hammer")
			"switch": c.intent.select_weapon = &"smg"
			"death": c.kill()
		step([c], 1)
		var at: Vector3 = c.global_position
		step([c], 5)
		check(c.global_position.z > at.z - 0.35, "%s: %s" % [what, c.global_position - at])
		if what == "throw":
			check(c.global_position.z > at.z + 0.4, "a throw is stronger: %s" % (c.global_position - at))
		c.free()
		enemy.free()


# --- Script and C++ -----------------------------------------------------------------------------

## 90 seconds of every move, with lunges in all directions thrown in, also into walls, off roofs, into throws and rolls.
func _play(seed_value: int, each: Callable = Callable()) -> PackedVector3Array:
	var c: Character = spawn(Vector3(0, 0, 15))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var way: PackedVector3Array = MovesRun.play(c, DT, MovesRun.STARTS, seed_value, func(tick: int) -> void:
		if rng.randf() < 0.03:
			c.lunge(Vector3(rng.randf_range(-22, 22), rng.randf_range(-8, 8), rng.randf_range(-22, 22)), rng.randi_range(1, 12))
		if each.is_valid():
			each.call(tick))
	c.free()
	return way


func test_the_same_in_script_and_cpp() -> void:
	PerfSwitches.turn("native_mover", false)
	for seed_value: int in [100, 101, 102]:
		PerfSwitches.turn("native_motor", false)
		var script: PackedVector3Array = _play(seed_value)
		PerfSwitches.turn("native_motor", true)
		check(script == _play(seed_value), "run %d: every place and speed to the last bit" % seed_value)
		check(script == _play(seed_value, func(tick: int) -> void:
			if tick % 37 == 0:
				PerfSwitches.turn("native_motor", not PerfSwitches.native_motor)), "run %d: and changing over in the middle of lunges" % seed_value)
	for name: String in ["native_motor", "native_mover"]:
		PerfSwitches.turn(name, PerfSwitches.LIST[name][0])


func test_nobody_lunges_through_a_wall() -> void:
	await _block(SPOT + Vector3(0, 3, -5), Vector3(40, 6, 0.02))
	for i: int in 60:
		var c: Character = spawn(SPOT + Vector3(0, 0, -1.0 - i * 0.05), 0, -40.0 + i * 1.5)
		c.intent.move = Vector2(0, 1)
		c.intent.dodge = i % 2 == 0
		c.lunge(Vector3(-sin(c.yaw), 0, -cos(c.yaw)) * 23.0, 8)
		step([c], 40)
		check(c.global_position.z > SPOT.z - 4.65 and c.global_position.y > SPOT.y - 0.01, "at a wall 2 cm thick: %s" % (c.global_position - SPOT))
		c.free()


# --- Bots ---------------------------------------------------------------------------------------

func test_bots_lunge_by_the_same_rule() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 512
	Engine.max_physics_steps_per_frame = 32
	var swings: Array[int] = [0]
	var kills: Array[int] = [0]
	var wrong: Array[String] = []
	var lunges: int = 0
	var longest: int = 0
	for round_number: int in 8:
		var bot: Character = _armed(Vector3(16, 0, 11))
		var enemy: Character = spawn(Vector3(16, 0, 4.5), 1, 180.0)
		var brain: BotBrain = BotBrain.new()
		brain.difficulty = MatchConfig.Difficulty.HARD
		brain.seed_value = round_number + 1
		bot.add_child(brain)
		var expected: Array[Character] = [null]
		bot.melee_swung.connect(func(_w: WeaponInstance) -> void:
			swings[0] += 1
			expected[0] = bot.weapons.find_lunge_target(HAMMER))
		bot.lunged.connect(func(target: Character, distance: float) -> void:
			if target != expected[0] or distance > HAMMER.lunge_distance + 0.001:
				wrong.append("%s, %.2f m" % [target, distance]))
		enemy.died.connect(func(_k: Character, id: StringName, _h: bool) -> void: kills[0] += int(id == &"hammer"))
		enemy.set_physics_process(true)
		bot.set_physics_process(true)
		for i: int in 3:
			await get_tree().physics_frame
		brain.skill = brain.skill.duplicate() as BotSkill
		brain.skill.hammer_use = 1.0
		var still: int = 0
		for i: int in seconds(4.0):
			var before: Vector3 = bot.global_position
			await get_tree().physics_frame
			still = still + 1 if bot.global_position.distance_to(before) < 0.001 else 0
			longest = maxi(longest, still)
			if not enemy.alive:
				break
		lunges += _lunges.size()
		bot.free()
		enemy.free()
		for drop: WeaponPickup in WeaponPickup.get_drops():
			drop._remove()
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 64
	Engine.max_physics_steps_per_frame = 8
	print("      8 rounds: %d swings, %d lunges, %d kills" % [swings[0], lunges, kills[0]])
	check(lunges >= 3 and kills[0] >= 5, "%d lunges, %d kills" % [lunges, kills[0]])
	check(wrong.is_empty(), "only at whom a player would: %s" % [wrong])
	check(longest < seconds(1.0), "and does not stand about: %d ticks" % longest)


func test_the_numbers_go_back() -> void:
	# Read through a variable: the numbers of a constant are filled in when the script is compiled.
	var def: WeaponDef = SandboxHammer.DEF
	var before: Array = [def.fire_interval, def.melee_hit_delay, def.melee_arc_deg, def.lunge_distance, def.swing_sec, def.swing_clip_speed]
	for what: String in SandboxHammer.OLD:
		SandboxHammer.set_value(what, SandboxHammer.OLD[what])
	check(def.fire_interval == 1.0 and def.melee_hit_delay == 0.178 and def.melee_arc_deg == 70.0 and def.lunge_distance == 0.0, "as it was")
	check_near(def.swing_clip_speed, 2.25, 0.01, "its picture too")
	var c: Character = _armed()
	var enemy: Character = spawn(SPOT + Vector3(0, 0, -AWAY), 1)
	aim(c, enemy.get_aim_point())
	_swing(c)
	check(_lunges.is_empty(), "no lunge")
	SandboxHammer.reset()
	check(before == [def.fire_interval, def.melee_hit_delay, def.melee_arc_deg, def.lunge_distance, def.swing_sec, def.swing_clip_speed], "and back")
