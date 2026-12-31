extends TestBase
## The shock hammer: the swing, its shockwave, the throw and who gets the credit, its charges, and bots with and against it.

const HAMMER: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
const KATANA: WeaponDef = preload("res://game/weapons/defs/katana.tres")
const SPOT: Vector3 = Vector3(0, 0, 11)
## Ticks from the press to the hit, both included.
var hit_ticks: int = ceili(HAMMER.melee_hit_delay / DT) + 1


func _armed(at: Vector3 = SPOT, team: int = 0) -> Character:
	var c: Character = spawn(at, team)
	c.weapons.take(HAMMER, 5, 0)
	step([c], seconds(HAMMER.draw_time) + 1)
	return c


## Presses and runs everybody until just after the hit.
func _smash(c: Character, others: Array[Character] = []) -> void:
	c.intent.fire_pressed = true
	step([c], hit_ticks)
	step(others, 1)


func _ids(c: Character) -> Array:
	return c.weapons.weapons.map(func(w: WeaponInstance) -> StringName: return w.def.id)


func _wall(at: Vector3, size: Vector3) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	add_child(body)
	body.global_position = at
	await get_tree().physics_frame
	await get_tree().physics_frame


func test_the_swing_kills_at_full_health() -> void:
	var c: Character = _armed()
	var near: Character = spawn(SPOT + Vector3(0.2, 0, -2.0), 1)
	var beside: Character = spawn(SPOT + Vector3(-0.8, 0, -1.6), 1)
	var behind: Character = spawn(SPOT + Vector3(0, 0, 1.5), 1)
	var with: Array[StringName] = []
	near.died.connect(func(_k: Character, id: StringName, _h: bool) -> void: with.append(id))
	_smash(c)
	check(not near.alive and not beside.alive, "both in front die")
	check(with == [&"hammer"] and c.kills == 2, "credited to the hammer")
	check(behind.alive and behind.health == Character.MAX_HEALTH - HAMMER.shockwave_damage, "the one behind only gets the shockwave: %.0f" % behind.health)


func test_the_shockwave_takes_a_third() -> void:
	check(HAMMER.shockwave_damage == ceilf(Character.MAX_HEALTH / 3.0), "a third of full health, rounded up")
	var c: Character = _armed()
	c.intent.pitch = -1.2 # At the ground: no lunge.
	var enemy: Character = spawn(SPOT + Vector3(0, 0, -4), 1)
	var out: Character = spawn(SPOT + Vector3(0, 0, -HAMMER.shockwave_ahead - HAMMER.shockwave_radius - 0.2), 1)
	var mate: Character = spawn(SPOT + Vector3(1.5, 0, -1))
	for i: int in 3:
		enemy.respawn(Transform3D(Basis.IDENTITY, SPOT + Vector3(0, 0, -4))) if i == 0 else enemy.set("global_position", SPOT + Vector3(0, 0, -4))
		step([enemy], 1)
		_smash(c)
		check(enemy.alive == (i < 2), "after %d shockwaves: %.0f health" % [i + 1, enemy.health])
		step([c], seconds(HAMMER.fire_interval))
	check(out.health == Character.MAX_HEALTH and out.velocity.length() < 0.1, "nothing beyond the radius")
	check(mate.health == Character.MAX_HEALTH and mate.velocity.length() < 0.1, "nothing for a teammate")
	check(c.health == Character.MAX_HEALTH and c.velocity.length() < 0.1, "nor for the wielder")


func test_the_edge_of_the_shockwave() -> void:
	var c: Character = _armed()
	var centre: Vector3 = SPOT + Vector3(0, 0, -HAMMER.shockwave_ahead)
	var inside: Character = spawn(centre + Vector3(HAMMER.shockwave_radius - 0.1, 0, 0), 1)
	var outside: Character = spawn(centre + Vector3(-HAMMER.shockwave_radius - 0.1, 0, 0), 1)
	_smash(c)
	check(inside.health == Character.MAX_HEALTH - HAMMER.shockwave_damage, "just inside is hurt: %.0f" % inside.health)
	check_near(Vector2(inside.velocity.x, inside.velocity.z).length(), HAMMER.knockback_speed * HAMMER.knockback_at_edge, 0.3, "and thrown")
	check(outside.health == Character.MAX_HEALTH and outside.velocity.length() < 0.1, "just outside is not touched")


func test_walls_block_it() -> void:
	await _wall(SPOT + Vector3(0, 1.5, -2.6), Vector3(8, 3, 0.2))
	var c: Character = _armed()
	var enemy: Character = spawn(SPOT + Vector3(0, 0, -3.6), 1)
	var open: Character = spawn(SPOT + Vector3(3, 0, -0.8), 1)
	_smash(c)
	check(enemy.health == Character.MAX_HEALTH, "behind the wall")
	check(open.health < Character.MAX_HEALTH, "on this side")
	# Right in front of the wall the centre stays on this side of it.
	c.global_position = SPOT + Vector3(0, 0, -2.0)
	step([c], seconds(HAMMER.fire_interval))
	var centres: Array[Vector3] = []
	c.shockwave_released.connect(func(_w: WeaponInstance, at: Vector3, _v: Array[Character]) -> void: centres.append(at))
	_smash(c)
	check(centres.size() == 1 and centres[0].z > SPOT.z - 2.5 and enemy.health == Character.MAX_HEALTH, "smashing against it: %s" % [centres])


func test_the_throw() -> void:
	var c: Character = _armed()
	var centre: Vector3 = SPOT + Vector3(0, 0, -HAMMER.shockwave_ahead)
	for off: Vector3 in [Vector3(0, 0, 1.3), Vector3(3, 0, 0), Vector3(-3, 0, -3)]:
		var enemy: Character = spawn(centre + off, 1)
		_smash(c)
		var flat: Vector3 = Vector3(enemy.velocity.x, 0, enemy.velocity.z)
		var share: float = lerpf(1.0, HAMMER.knockback_at_edge, off.length() / HAMMER.shockwave_radius)
		check(flat.normalized().dot(off.normalized()) > 0.99, "%s: away from the centre: %s" % [off, flat])
		check_near(flat.length(), HAMMER.knockback_speed * share, 0.2, "%s: speed" % off)
		check_near(enemy.velocity.y, HAMMER.knockback_lift * share, 0.2, "%s: lift" % off)
		var from: Vector3 = enemy.global_position
		step([enemy], 3)
		check(not enemy.is_on_floor() and enemy.global_position.y > from.y + 0.05, "%s: off the ground" % off)
		step([enemy], seconds(1.5))
		check(enemy.is_on_floor() and enemy.get_horizontal_speed() < 0.1, "%s: lands and stops" % off)
		check(enemy.global_position.distance_to(from) > 2.5, "%s: thrown %.1f m" % [off, enemy.global_position.distance_to(from)])
		enemy.free()
		c.weapons.current.magazine = 5
		step([c], seconds(HAMMER.fire_interval))


func test_the_thrown_keep_control() -> void:
	var still: Character = spawn(Vector3(0, 0, 6))
	var strafing: Character = spawn(Vector3(0, 0, 6))
	for c: Character in [still, strafing]:
		c.apply_knockback(Vector3(0, 5.5, -11))
	for i: int in 25:
		# A turn into the held strafe key.
		strafing.intent.yaw = -deg_to_rad(i * 1.5)
		strafing.intent.move = Vector2(1, 0)
		step([still, strafing], 1)
	check(strafing.velocity.x > still.velocity.x + 2.0, "air-strafes: %s, without %s" % [strafing.velocity, still.velocity])
	check(not strafing.is_on_floor(), "still flying")
	strafing.intent.move = Vector2(1, 0)
	strafing.intent.dodge = true
	step([strafing], 1)
	check(strafing.dodging, "dodges in the air")
	# Hops on without losing the speed.
	still.intent.jump = false
	while not still.is_on_floor():
		step([still], 1)
	var speed: float = still.get_horizontal_speed()
	still.intent.jump = true
	step([still], 1)
	check_near(still.get_horizontal_speed(), speed, 0.01, "a jump on landing keeps the speed")
	check(still.velocity.y > 4.0, "and is a jump")


## A large empty floor, so that nothing is in the way of a throw.
func _floor() -> Vector3:
	await _wall(Vector3(0, 59.5, 0), Vector3(90, 1, 90))
	return Vector3(0, 60, 0)


## Throws a victim `distance` from the centre of a shockwave and runs a second with `hold(intent, tick)`. It faces the wielder.
## Returns [farthest it got along the throw, speed along the throw at the end, sideways way].
func _throw(at: Vector3, distance: float, hold: Callable) -> Array[float]:
	var c: Character = _armed(at)
	var enemy: Character = spawn(at + Vector3(0, 0, -HAMMER.shockwave_ahead - distance), 1, 180.0)
	c.weapons._release_shockwave(HAMMER, [])
	var from: Vector3 = enemy.global_position
	var farthest: float = 0.0
	for i: int in seconds(1.0):
		hold.call(enemy.intent, i)
		step([enemy], 1)
		farthest = maxf(farthest, from.z - enemy.global_position.z)
	var result: Array[float] = [farthest, -enemy.velocity.z, absf(enemy.global_position.x - from.x)]
	c.free()
	enemy.free()
	return result


func _hold(move: Vector2, dodge_at: int = -1) -> Callable:
	return func(intent: CharacterIntent, tick: int) -> void:
		intent.move = move
		intent.sprint = true
		intent.dodge = tick == dodge_at


func test_nobody_resists_the_throw() -> void:
	var at: Vector3 = await _floor()
	for distance: float in [1.5, 4.0, 7.4]:
		var still: float = _throw(at, distance, _hold(Vector2.ZERO))[0]
		check(still > 2.0, "%.1f m: thrown %.1f m" % [distance, still])
		for move: Vector2 in [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, -1)]:
			var held: Array[float] = _throw(at, distance, _hold(move))
			check(held[0] > still * 0.88, "%.1f m, holding %s: %.1f of %.1f m" % [distance, move, held[0], still])
		check(_throw(at, distance, _hold(Vector2(0, 1)))[1] < 1.0, "%.1f m: but nobody slides on after a second" % distance)
		check(_throw(at, distance, _hold(Vector2(1, 0)))[2] > 2.0, "%.1f m: steering sideways works" % distance)
		check(_throw(at, distance, _hold(Vector2(0, -1)))[0] > still + 1.0, "%.1f m: running along adds to it" % distance)
		for tick: int in [0, 3, 16]:
			var back: Array[float] = _throw(at, distance, _hold(Vector2(0, 1), tick))
			check(back[0] > still * 0.88, "%.1f m, dodging back at %d: %.1f of %.1f m" % [distance, tick, back[0], still])
		var across: Array[float] = _throw(at, distance, _hold(Vector2(1, 0), 3))
		check(across[0] > still * 0.88 and across[2] > 5.0, "%.1f m: a dodge goes across, on top of the throw: %s" % [distance, across])


func test_control_comes_back() -> void:
	var at: Vector3 = await _floor()
	var c: Character = spawn(at)
	c.apply_knockback(Vector3(0, 5.5, 11)) # Looks and runs against it.
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], seconds(c.tuning.knockback_hold_sec) - 1)
	check(c.velocity.z > 8.0, "held: %s" % c.velocity)
	var most: float = 0.0
	for i: int in seconds(c.tuning.knockback_fade_sec):
		var before: float = c.velocity.z
		step([c], 1)
		most = maxf(most, before - c.velocity.z)
	check(most < 2.5, "not with a jolt: %.1f m/s in one tick" % most)
	step([c], seconds(0.2))
	check_near(-c.velocity.z, c.tuning.sprint_speed, 0.3, "and runs as always")
	# A wall ends it early: no waiting for the time.
	await _wall(at + Vector3(0, 2, 3), Vector3(20, 6, 0.4))
	c.respawn(Transform3D(Basis.IDENTITY, at + Vector3(0, 0, 1.5)))
	step([c], 4)
	c.apply_knockback(Vector3(0, 5.5, 11))
	c.intent.move = Vector2(0, 1)
	step([c], seconds(0.3))
	check(c.velocity.z < 0.0 and c.global_position.z < at.z + 2.4, "off the wall at once: %s" % c.velocity)


func test_the_hold_can_be_switched_off() -> void:
	var at: Vector3 = await _floor()
	var tuning: MovementTuning = load("res://game/tuning/movement.tres")
	var hold: float = tuning.knockback_hold_sec
	tuning.knockback_hold_sec = 0.0
	check(_throw(at, 1.5, _hold(Vector2(0, 1)))[0] < 1.0, "0: running into it cancels the throw")
	tuning.knockback_hold_sec = hold
	tuning.knockback_dodge_escapes = true
	check(_throw(at, 1.5, _hold(Vector2(0, 1), 3))[0] < 1.0, "a dodge that may escape does")
	tuning.knockback_dodge_escapes = false
	check(_throw(at, 1.5, _hold(Vector2(0, 1), 3))[0] > 5.0, "and does not by default")


## Hops, slides, dodges, turns and steers at random: exactly the same places with the hold on and off.
func test_nothing_changes_without_a_throw() -> void:
	var at: Vector3 = await _floor()
	var tuning: MovementTuning = load("res://game/tuning/movement.tres")
	var hold: float = tuning.knockback_hold_sec
	var ways: Array[PackedVector3Array] = []
	for value: float in [hold, 0.0]:
		tuning.knockback_hold_sec = value
		var c: Character = spawn(at)
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 48
		var way: PackedVector3Array = []
		for i: int in seconds(12.0):
			if i % 12 == 0:
				c.intent.move = Vector2(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
				c.intent.sprint = rng.randf() < 0.7
				c.intent.crouch = rng.randf() < 0.3
			c.intent.yaw += rng.randf_range(-0.05, 0.08)
			c.intent.jump = rng.randf() < 0.4
			c.intent.dodge = rng.randf() < 0.03
			step([c], 1)
			way.append(c.global_position)
			way.append(c.velocity)
		ways.append(way)
		c.free()
	tuning.knockback_hold_sec = hold
	check(ways[0] == ways[1], "the same to the last bit")
	check(ways[0][-2].distance_to(at) > 1.0, "and it did move")


func test_a_throw_ends_slides_and_rolls() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], seconds(0.5))
	c.intent.crouch = true
	step([c], 4)
	check(c.sliding, "sliding")
	c.apply_knockback(Vector3(8, 5, 0))
	check(not c.sliding, "no longer")
	step([c], 5)
	check(not c.sliding and not c.is_on_floor() and c.velocity.x > 7.0, "flies: %s" % c.velocity)
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 14)))
	step([c], 4)
	c.intent.move = Vector2(0, 1)
	c.intent.dodge = true
	step([c], 5)
	check(c.dodging, "rolling")
	c.apply_knockback(Vector3(8, 5, 0))
	check(not c.dodging, "no longer")
	step([c], 5)
	check(not c.dodging and not c.is_on_floor() and c.velocity.x > 7.0, "flies: %s" % c.velocity)
	check(-c.velocity.z < c.tuning.run_speed + 0.1, "without the speed of the roll: %s" % c.velocity)


func test_the_speed_limit_makes_room_for_the_flight_only() -> void:
	var cap: float = load("res://game/tuning/movement.tres").max_horizontal_speed
	var c: Character = spawn(Vector3(0, 0, 18))
	c.velocity = Vector3(0, 0, -9)
	c.apply_knockback(Vector3(0, 5.5, -9))
	step([c], 1)
	var start: float = c.get_horizontal_speed()
	check(start > cap + 2.0 and start <= c.tuning.knockback_max_speed, "faster than the limit in flight: %.1f" % start)
	var most: float = 0.0
	while not c.is_on_floor():
		c.intent.move = Vector2(1, 0)
		c.intent.yaw -= deg_to_rad(1.0)
		step([c], 1)
		most = maxf(most, c.get_horizontal_speed())
	check(most <= start + 0.01, "but steering adds nothing above it: %.1f" % most)
	c.intent.jump = true
	step([c], 1)
	check(c.get_horizontal_speed() <= cap + 0.01, "and the ground ends it: %.1f" % c.get_horizontal_speed())


func test_the_world_finishes_it_for_the_wielder() -> void:
	var c: Character = _armed()
	var zone: KillZone = KillZone.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(20, 3, 3)
	zone.add_child(shape)
	add_child(zone)
	zone.global_position = SPOT + Vector3(0, 1, -8.0)
	var enemy: Character = spawn(SPOT + Vector3(0, 0, -3.2), 1)
	var reports: Array[Array] = []
	var record: Callable = func(k: Character, v: Character, id: StringName, _h: bool) -> void: reports.append([k, v, id])
	Game.kill_reported.connect(record)
	Game.start_match()
	c.weapons.current.magazine = 1
	_smash(c)
	enemy.set_physics_process(true)
	for i: int in 90:
		enemy.intent.yaw = PI # Running for the wielder does not save it.
		enemy.intent.move = Vector2(0, 1)
		enemy.intent.sprint = true
		await get_tree().physics_frame
		if not enemy.alive:
			break
	Game.kill_reported.disconnect(record)
	check(reports.size() == 1 and reports[0] == [c, enemy, &"hammer"], "thrown into it: %s" % [reports])
	check(c.kills == 1 and Game.scores[0] == 1, "a kill on the scoreboard")
	# The feed shows the hammer even when it is put away by now.
	step([c], seconds(HAMMER.fire_interval))
	check(c.weapons.current.def != HAMMER, "the hammer is spent")
	var feed: KillFeed = KillFeed.new()
	add_child(feed)
	feed._on_kill_reported(c, enemy, &"hammer", false)
	check(feed._rows[0].def == HAMMER and feed._rows[0].killer == c.display_name, "its icon in the feed")


func test_the_credit_runs_out() -> void:
	var c: Character = _armed()
	var killers: Array[Character] = []
	var enemy: Character = spawn(SPOT + Vector3(0, 0, -4), 1)
	enemy.died.connect(func(k: Character, _id: StringName, _h: bool) -> void: killers.append(k))
	enemy.apply_knockback(Vector3(0, 5, -5), c, &"hammer")
	step([enemy], seconds(0.5))
	check(enemy.knocked_by == c, "in the air")
	step([enemy], seconds(0.3 + enemy.tuning.knockback_recover_sec))
	check(enemy.knocked_by == null, "on its feet again")
	enemy.kill_by_world()
	enemy.respawn(Transform3D(Basis.IDENTITY, SPOT + Vector3(0, 0, -4)))
	enemy.apply_knockback(Vector3(0, 5, 0), c, &"hammer")
	for i: int in seconds(enemy.tuning.knockback_credit_sec) + 2:
		enemy.intent.jump = i % 2 == 0 # Never on the ground for long.
		step([enemy], 1)
	check(enemy.knocked_by == null, "after %.0f s in any case" % enemy.tuning.knockback_credit_sec)
	enemy.apply_knockback(Vector3(0, 5, 0), c, &"hammer")
	enemy.respawn(Transform3D(Basis.IDENTITY, SPOT + Vector3(0, 0, -4)))
	enemy.kill_by_world()
	check(killers == [null, null], "nobody gets those: %s" % [killers])


func test_charges_go_at_the_impact() -> void:
	var c: Character = _armed()
	var hammer: WeaponInstance = c.weapons.current
	for left: int in [4, 3, 2, 1, 0]:
		c.intent.fire_pressed = true
		step([c], hit_ticks - 2)
		check(hammer.magazine == left + 1, "not before the hit: %d" % hammer.magazine)
		step([c], 2)
		check(hammer.magazine == left, "a miss costs one as well: %d left" % hammer.magazine)
		check(c.weapons.current == hammer, "in hand to the end of the swing")
		step([c], seconds(HAMMER.fire_interval) - hit_ticks + 2)
	check(_ids(c) == [&"smg", &"pistol", &"hammer"] and c.weapons.get_in_slot(3) == hammer, "spent, and still in its slot: %s" % [_ids(c)])
	check(c.weapons.current.def.id == &"smg", "the machine gun comes up")
	check(WeaponPickup.get_drops().is_empty(), "nothing on the ground")
	c.respawn(Transform3D(Basis.IDENTITY, SPOT))
	check(_ids(c) == [&"smg", &"pistol", &"katana"], "a new life has a katana again")


func test_a_cancelled_swing_costs_nothing() -> void:
	for charges: int in [5, 1]:
		var c: Character = _armed()
		c.weapons.current.magazine = charges
		var enemy: Character = spawn(SPOT + Vector3(0, 0, -1.8), 1)
		c.intent.fire_pressed = true
		step([c], hit_ticks - 2)
		c.intent.select_weapon = &"smg"
		step([c], seconds(1.0))
		check(enemy.health == Character.MAX_HEALTH, "no hit, like the katana")
		check(c.weapons.get_weapon(&"hammer") != null and c.weapons.get_weapon(&"hammer").magazine == charges, "all %d charges still there" % charges)
		equip(c, &"hammer")
		c.intent.fire_pressed = true
		step([c], hit_ticks - 2)
		c.kill()
		var lying: Array[WeaponPickup] = WeaponPickup.get_drops().filter(func(p: WeaponPickup) -> bool: return p.def == HAMMER)
		check(lying.size() == 1 and lying[0].get_rounds() == charges, "also after a death in mid-swing")
		c.free()
		enemy.free()
		for p: WeaponPickup in WeaponPickup.get_drops():
			p._remove()
	# Swapped for a katana on the ground in mid-swing.
	var other: Character = _armed()
	_lay_katana(SPOT)
	other.intent.fire_pressed = true
	step([other], hit_ticks - 2)
	other.intent.use = true
	step([other], 5)
	var left: Array[WeaponPickup] = WeaponPickup.get_drops().filter(func(p: WeaponPickup) -> bool: return p.available)
	check(other.weapons.current.def == KATANA and left.size() == 1 and left[0].get_rounds() == 5, "swapped away with all of them")


func test_a_switch_after_the_last_hit() -> void:
	var c: Character = _armed()
	c.weapons.current.magazine = 1
	c.intent.fire_pressed = true
	step([c], hit_ticks)
	c.intent.select_weapon = &"pistol"
	step([c], 1)
	check(c.weapons.current.def.id == &"pistol" and _ids(c) == [&"smg", &"pistol", &"hammer"], "it stays: %s" % [_ids(c)])
	c.intent.select_last = true
	step([c], 1)
	check(c.weapons.current.def == HAMMER, "Q leads back to it")
	step([c], seconds(2.0))
	check(c.weapons.current.def == HAMMER, "drawn spent it stays in hand, like an empty gun")


## It is what an empty gun is: to be seen, drawn, clicked with, left for another one, found again and filled up.
func test_a_spent_hammer() -> void:
	var c: Character = _armed()
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.set_physics_process(false)
	var enemy: Character = spawn(SPOT + Vector3(0, 0, -1.8), 1)
	c.weapons.current.magazine = 0
	var log: Array[String] = []
	c.melee_swung.connect(func(_w: WeaponInstance) -> void: log.append("swing"))
	c.shockwave_released.connect(func(_w: WeaponInstance, _at: Vector3, _v: Array[Character]) -> void: log.append("wave"))
	c.dry_fired.connect(func(w: WeaponInstance) -> void: log.append("dry %s" % w.def.id))
	c.intent.fire_pressed = true
	step([c], 1)
	check(log == ["dry hammer"], "a press clicks on its tick: %s" % [log])
	step([c], seconds(1.5))
	check(log == ["dry hammer"] and enemy.health == Character.MAX_HEALTH, "and does nothing else")
	equip(c, &"smg")
	rig.selector.press_slot(3)
	check(rig.selector.is_open and rig.selector.highlighted.def == HAMMER, "3 finds it")
	check(rig.hud.selector_view._weapon_color(rig.selector.highlighted, true) == Color(HudStyle.DANGER, 0.8), "red, as an empty gun")
	rig.selector.close()
	# Left for a katana, and taken again.
	_lay_katana(c.global_position)
	var rifle: WeaponPickup = WeaponPickup.place(level, preload("res://game/weapons/defs/sniper.tres"))
	rifle.set_physics_process(false)
	rifle.global_position = c.global_position + Vector3(0, 0, 0.8)
	aim(c, WeaponPickup.get_drops()[0].get_centre())
	step([c], 1)
	check(WeaponPickup.find_usable(c).def == KATANA, "a katana in place of a spent hammer is as good as anything")
	rifle.free()
	c.intent.use = true
	step([c], 1)
	check(c.weapons.get_in_slot(3).def == KATANA, "the katana")
	var left: WeaponPickup = WeaponPickup.get_drops()[0]
	check(left.def == HAMMER and left.is_spent() and left.time_left > 0.0, "the spent hammer lies there, for as long as any other")
	check(left.is_held_back(c) and WeaponPickup.find_usable(c) == null, "and has to wait")
	left.tick(WeaponPickup.TUNING.retake_delay_sec)
	rig.hud.use_prompt._process(DT)
	check(rig.hud.use_prompt.text == "SWAP FOR SHOCK HAMMER (EMPTY)", rig.hud.use_prompt.text)
	c.intent.use = true
	step([c], 1)
	check(c.weapons.get_in_slot(3).def == HAMMER and c.weapons.get_in_slot(3).is_depleted(), "taken again, still spent")
	# Charges.
	var pad: WeaponPickup = WeaponPickup.place(level, HAMMER)
	pad.set_physics_process(false)
	pad.global_position = c.global_position
	pad.tick(DT)
	check(c.weapons.get_in_slot(3).magazine == 5 and not pad.available, "walking over another one fills it up")
	equip(c, &"hammer")
	aim(c, enemy.get_aim_point())
	_smash(c)
	check(log.has("wave") and not enemy.alive, "and it works again")
	c.weapons.current.magazine = 0
	for p: WeaponPickup in WeaponPickup.get_drops():
		p._remove()
	c.kill()
	check(WeaponPickup.get_drops().all(func(p: WeaponPickup) -> bool: return p.def != HAMMER), "the dead leave no spent weapons")


## Only a loadout without a melee weapon leaves the slot empty.
func test_an_empty_melee_slot() -> void:
	var c: Character = _armed()
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.set_physics_process(false)
	c.weapons.get_weapon(&"smg").magazine = 0
	c.weapons.get_weapon(&"smg").reserve = 0
	c.weapons.current.magazine = 1
	c.intent.fire_pressed = true
	step([c], seconds(HAMMER.fire_interval) + 2)
	check(c.weapons.current.def.id == &"pistol", "past the empty machine gun to the pistol")
	c.weapons.weapons.erase(c.weapons.get_weapon(&"hammer"))
	c.weapons.last = c.weapons.get_weapon(&"smg")
	rig.selector.press_slot(3)
	check(not rig.selector.is_open, "3 does nothing")
	rig.selector.cycle(1)
	check(rig.selector.highlighted.def.id == &"smg", "the wheel goes round past it")
	rig.selector.cycle(1)
	check(rig.selector.highlighted.def.id == &"pistol", "and on")
	for i: int in 5:
		rig.hud.selector_view._process(DT)
		rig.viewmodel._process(DT)
		await get_tree().process_frame
	rig.selector.close()
	# The pistol runs dry as well: nothing left to change to.
	c.weapons.current.magazine = 1
	c.weapons.current.reserve = 0
	c.intent.fire_pressed = true
	step([c], 30)
	check(c.weapons.current.def.id == &"pistol", "stays with the empty pistol")
	_lay_katana(c.global_position)
	rig.hud.use_prompt._process(DT)
	check(rig.hud.use_prompt.text == "TAKE KATANA", rig.hud.use_prompt.text)
	var before: int = WeaponPickup.get_drops().size()
	step([c], 40)
	c.intent.use = true
	step([c], 1)
	check(_ids(c) == [&"smg", &"pistol", &"katana"] and c.weapons.current.def == KATANA, "E takes it")
	check(WeaponPickup.get_drops().size() == before - 1, "and leaves nothing")
	rig.hud.use_prompt._process(DT)
	_lay_katana(c.global_position)
	rig.hud.use_prompt._process(DT)
	check(rig.hud.use_prompt.text.is_empty(), "no katana for a katana")
	check(not WeaponPickup.use(c) and c.weapons.current.def == KATANA, "nor by E")
	c.kill()
	check(c.weapons.weapons.size() == 3, "dead with it")


func test_a_katana_does_not_get_in_the_way() -> void:
	var c: Character = _armed()
	_lay_katana(SPOT + Vector3(0, 0, -0.8))
	check(WeaponPickup.find_usable(c).def == KATANA, "offered to someone with a hammer")
	WeaponPickup.place(level, preload("res://game/weapons/defs/sniper.tres")).global_position = SPOT + Vector3(0, 0, 0.8)
	check(WeaponPickup.find_usable(c).def.id == &"sniper", "but behind anything else, even when looked at")


func _lay_katana(at: Vector3) -> void:
	var from: Character = spawn(at)
	WeaponPickup.drop(from, WeaponInstance.new(KATANA)).set_physics_process(false)
	from.free()


func test_timing() -> void:
	var c: Character = _armed()
	var hits: Array[int] = []
	var swings: Array[int] = []
	var tick: Array[int] = [0]
	c.melee_swung.connect(func(_w: WeaponInstance) -> void: swings.append(tick[0]))
	c.shockwave_released.connect(func(_w: WeaponInstance, _at: Vector3, _v: Array[Character]) -> void: hits.append(tick[0]))
	for i: int in 160:
		tick[0] = i
		c.intent.fire_pressed = i % 2 == 0
		step([c], 1)
	check(swings[0] == 0, "starts on the tick of the press")
	check_near((hits[0] - swings[0]) * DT, HAMMER.melee_hit_delay, DT + 0.001, "hit after")
	check_near((swings[1] - swings[0]) * DT, HAMMER.fire_interval, DT + 0.001, "next swing after")
	c.intent.fire_pressed = false
	step([c], seconds(1.2))
	c.weapons.current.magazine = 5
	var before: int = c.weapons.current.magazine
	c.intent.fire = true
	step([c], seconds(2.5))
	check(c.weapons.current.magazine == before - 1, "one swing per press, also when held")


func test_in_the_air_and_in_a_roll() -> void:
	var c: Character = _armed()
	var enemy: Character = spawn(SPOT + Vector3(0, 0, -3.5), 1)
	var centres: Array[Vector3] = []
	c.shockwave_released.connect(func(_w: WeaponInstance, at: Vector3, _v: Array[Character]) -> void: centres.append(at))
	c.intent.jump = true
	step([c], 1)
	_smash(c)
	check(not c.is_on_floor() and enemy.health < Character.MAX_HEALTH, "out of a jump, from %.1f m up" % c.global_position.y)
	check(absf(centres[0].y) < 0.05, "the shockwave runs over the ground: %s" % centres[0])
	c.global_position.y = 6.0
	c.velocity = Vector3.ZERO
	step([c], seconds(HAMMER.fire_interval) - hit_ticks)
	c.global_position.y = 8.0
	c.velocity = Vector3.ZERO
	_smash(c)
	check(centres.size() == 2 and absf(centres[1].y - c.global_position.y) < 0.01, "high up it starts in the air: %s" % [centres])
	# Speed in the air is the same with a smash as without.
	var speeds: Array[float] = []
	for smash: bool in [false, true]:
		c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 18)))
		c.weapons.take(HAMMER, 5, 0)
		step([c], 40)
		equip(c, &"hammer")
		c.intent.move = Vector2(0, 1)
		c.intent.sprint = true
		step([c], seconds(0.6))
		c.intent.jump = true
		c.intent.fire_pressed = smash
		step([c], 30)
		speeds.append(c.get_horizontal_speed())
	check(speeds[0] == speeds[1], "costs no speed: %s" % [speeds])
	c.respawn(Transform3D(Basis.IDENTITY, SPOT))
	c.weapons.take(HAMMER, 5, 0)
	equip(c, &"hammer")
	enemy.respawn(Transform3D(Basis.IDENTITY, SPOT + Vector3(0, 0, -4.6))) # Too far for a lunge.
	c.intent.move = Vector2(0, 1)
	c.intent.dodge = true
	step([c], 1)
	c.intent.move = Vector2.ZERO
	_smash(c)
	check(not enemy.alive, "a roll carries the swing to the target, %.1f m away" % c.global_position.distance_to(enemy.global_position))


func test_swap_restock_and_drop() -> void:
	var marker: Marker3D = Marker3D.new()
	add_child(marker)
	marker.global_position = SPOT
	var pad: WeaponPickup = WeaponPickup.place(marker, HAMMER, 45.0)
	pad.set_physics_process(false)
	var c: Character = spawn(SPOT)
	c.intent.use = true
	step([c], 1)
	check(c.weapons.get_in_slot(3).def == HAMMER and c.weapons.get_weapon(&"hammer").magazine == 5, "E takes it")
	var lying: Array[WeaponPickup] = WeaponPickup.get_drops()
	check(lying.size() == 1 and lying[0].def == KATANA, "the katana is left there")
	lying[0].tick(WeaponPickup.TUNING.retake_delay_sec)
	c.intent.use = true
	step([c], 1)
	check(c.weapons.get_in_slot(3).def == KATANA, "and can be taken back after the wait")
	WeaponPickup.get_drops()[0].tick(WeaponPickup.TUNING.retake_delay_sec)
	c.intent.use = true
	step([c], 1)
	check(c.weapons.get_in_slot(3).def == HAMMER, "and the hammer again")
	pad.tick(44.9)
	check(not pad.available, "not back after 44.9 s")
	pad.tick(0.2)
	check(pad.available and pad.get_rounds() == 5, "a new one after 45 s")
	pad.tick(DT)
	check(pad.get_rounds() == 5, "nothing for a full hammer")
	c.weapons.get_weapon(&"hammer").magazine = 2
	pad.tick(DT)
	check(c.weapons.get_weapon(&"hammer").magazine == 5 and c.weapons.get_weapon(&"hammer").reserve == 0, "walking over one fills it up to five")
	check(pad.available and pad.get_rounds() == 2, "the rest stays")
	for p: WeaponPickup in WeaponPickup.get_drops():
		p._remove()
	c.weapons.get_weapon(&"hammer").magazine = 3
	c.kill()
	var dropped: Array[WeaponPickup] = WeaponPickup.get_drops().filter(func(p: WeaponPickup) -> bool: return p.def == HAMMER)
	check(dropped.size() == 1 and dropped[0].get_rounds() == 3, "the dead drop it with its charges")


func test_the_pad_on_the_map() -> void:
	level.free()
	level = (load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(level)
	var pad: WeaponPickup = WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.get_parent().name == "pickup_03")[0]
	check(pad.def == HAMMER and pad.respawn_sec == 45.0, "the hammer, every 45 s")
	for rifle: WeaponPickup in WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.def.id == &"sniper"):
		check(rifle.respawn_sec == WeaponPickup.TUNING.respawn_sec, "%s: the rifles as before" % rifle.get_parent().name)


func test_hud_and_kick() -> void:
	var c: Character = spawn(SPOT)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.set_physics_process(false)
	WeaponPickup.place(level, HAMMER).global_position = SPOT
	rig.hud.use_prompt._process(DT)
	check(rig.hud.use_prompt.text == "SWAP FOR SHOCK HAMMER", rig.hud.use_prompt.text)
	c.weapons.take(HAMMER, 1, 0)
	check(rig.hud.pickup_notice.detail == "1 CHARGES", rig.hud.pickup_notice.detail)
	equip(c, &"hammer")
	rig._update_camera(DT)
	var level_pitch: float = rig.camera.rotation.x
	_smash(c)
	rig._update_camera(DT)
	var nod: float = level_pitch - rig.camera.rotation.x
	check(nod > deg_to_rad(0.8) and nod < deg_to_rad(3.0) and c.pitch == 0.0, "a small nod of the camera, not of the aim")
	for i: int in seconds(0.4):
		rig._update_camera(DT)
	check(absf(rig.camera.rotation.x - level_pitch) < deg_to_rad(0.05), "over at once")
	rig.selector.press_slot(3)
	step([c], seconds(HAMMER.fire_interval))
	check(c.weapons.current.def.id == &"smg" and rig.selector.highlighted == c.weapons.get_weapon(&"hammer"), "an open selector goes on showing the spent hammer, which is still there")


func test_the_ring_shows_the_radius() -> void:
	var c: Character = _armed()
	var next: int = Fx._next_shockwave
	_smash(c)
	var ring: Fx.Shockwave = Fx._shockwaves[next]
	check(ring.root.visible and ring.root.scale.x == HAMMER.shockwave_radius, "as wide as the shockwave")
	Fx._process(1.0)
	check(not ring.root.visible, "and gone after a moment")


# --- Bots ---------------------------------------------------------------------------------------

func _brain(c: Character, difficulty: MatchConfig.Difficulty, seed_value: int) -> BotBrain:
	var brain: BotBrain = BotBrain.new()
	brain.difficulty = difficulty
	brain.seed_value = seed_value
	c.add_child(brain)
	return brain


func _fast(on: bool) -> void:
	Engine.time_scale = 8.0 if on else 1.0
	Engine.physics_ticks_per_second = 512 if on else 64
	Engine.max_physics_steps_per_frame = 32 if on else 8


func test_bots_fetch_it() -> void:
	await BotSim.wait_for_navigation(get_tree())
	var marker: Marker3D = Marker3D.new()
	add_child(marker)
	marker.global_position = Vector3(-16, 0, 14)
	var pad: WeaponPickup = WeaponPickup.place(marker, HAMMER)
	var bot: Character = spawn(Vector3(-16, 0, 6))
	var brain: BotBrain = _brain(bot, MatchConfig.Difficulty.NORMAL, 3)
	bot.set_physics_process(true)
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	_fast(true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain._grab._verdicts[pad.get_instance_id()] = Vector2i(0, 1)
	for i: int in seconds(8.0):
		await get_tree().physics_frame
		if not pad.available:
			break
	_fast(false)
	check(bot.weapons.get_in_slot(3).def == HAMMER, "swaps the katana for it")
	check(not brain._grab._is_better(pad), "and wants no second one")


func test_bots_with_a_spent_hammer() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	var bot: Character = _armed(Vector3(-16, 0, 14))
	bot.weapons.current.magazine = 1
	_smash(bot)
	step([bot], seconds(HAMMER.fire_interval))
	var spent: WeaponInstance = bot.weapons.get_in_slot(3)
	check(spent.def == HAMMER and spent.is_depleted(), "carries a spent hammer")
	equip(bot, &"hammer") # The worst case: it is out when the fight begins.
	var dry: Array[int] = [0]
	bot.dry_fired.connect(func(_w: WeaponInstance) -> void: dry[0] += 1)
	var brain: BotBrain = _brain(bot, MatchConfig.Difficulty.HARD, 3)
	_lay_katana(Vector3(-16, 0, 10.5))
	bot.set_physics_process(true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(not brain._grab._is_better(WeaponPickup.get_drops()[0]), "a katana is not worth a detour")
	# A fight at close range is one for the guns.
	var enemy: Character = spawn(Vector3(-16, 0, 11.5), 1, 180.0)
	enemy.died.connect(func(_k: Character, id: StringName, _h: bool) -> void: check(id == &"smg" or id == &"pistol", "shot: %s" % id))
	for i: int in seconds(6.0):
		await get_tree().physics_frame
		if not enemy.alive:
			break
	check(not enemy.alive and bot.weapons.current != spent, "puts it away and wins with the guns")
	check(dry[0] == 0, "without trying to swing it: %d" % dry[0])
	check(bot.weapons.get_in_slot(3) == spent, "it is still there")
	enemy.free()
	for p: WeaponPickup in WeaponPickup.get_drops():
		p._remove()
	for i: int in seconds(1.0):
		await get_tree().physics_frame
	_lay_katana(bot.global_position)
	for i: int in seconds(0.5):
		await get_tree().physics_frame
	check(bot.weapons.get_in_slot(3).def == KATANA, "takes a katana it comes across")
	var left: Array[WeaponPickup] = WeaponPickup.get_drops().filter(func(p: WeaponPickup) -> bool: return p.def == HAMMER)
	check(left.size() == 1 and left[0].is_spent() and not brain._grab._is_better(left[0]), "leaves the spent hammer, and does not want it back")
	for i: int in seconds(1.5):
		await get_tree().physics_frame
	check(bot.weapons.current.def.id == &"smg", "and goes on with the gun in hand: %s" % bot.weapons.current.def.id)


func test_bots_smash_with_it() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	_fast(true)
	var smashed: int = 0
	var direct: int = 0
	var far: int = 0
	for round_number: int in 6:
		var bot: Character = _armed(Vector3(16, 0, 10))
		var enemy: Character = spawn(Vector3(16, 0, 4.5), 1, 180.0)
		var brain: BotBrain = _brain(bot, MatchConfig.Difficulty.HARD, round_number + 1)
		var hits: Array[int] = [0]
		var kills: Array[int] = [0]
		bot.shockwave_released.connect(func(_w: WeaponInstance, _at: Vector3, v: Array[Character]) -> void: hits[0] += int(not v.is_empty() or not enemy.alive))
		enemy.died.connect(func(_k: Character, id: StringName, _h: bool) -> void: kills[0] += int(id == &"hammer"))
		enemy.set_physics_process(true)
		bot.set_physics_process(true)
		for i: int in 3:
			await get_tree().physics_frame
		brain.skill = brain.skill.duplicate() as BotSkill
		brain.skill.hammer_use = 1.0
		for i: int in seconds(4.0):
			await get_tree().physics_frame
			if not enemy.alive:
				break
		smashed += hits[0]
		direct += kills[0]
		bot.free()
		enemy.free()
		for drop: WeaponPickup in WeaponPickup.get_drops():
			drop._remove()
		# Someone at 20 m is a matter for the gun.
		bot = _armed(Vector3(16, 0, 18))
		equip(bot, &"smg")
		enemy = spawn(Vector3(16, 0, -2), 1, 180.0)
		enemy.health = 10000.0
		brain = _brain(bot, MatchConfig.Difficulty.HARD, round_number + 1)
		bot.set_physics_process(true)
		for i: int in seconds(1.5):
			await get_tree().physics_frame
			far += int(bot.weapons.current.def == HAMMER)
		bot.free()
		enemy.free()
	_fast(false)
	print("      %d of 6 rounds: smashes that hit %d, kills by hammer %d" % [6, smashed, direct])
	check(smashed >= 4 and direct >= 3, "%d smashes hit, %d kills" % [smashed, direct])
	check(far == 0, "never drawn for someone at 20 m")


func test_bots_keep_away_from_it() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	_fast(true)
	var after: Dictionary[StringName, float] = {&"hammer": 0.0, &"smg": 0.0}
	for id: StringName in after:
		for round_number: int in 4:
			var bot: Character = spawn(Vector3(16, 0, 8))
			var enemy: Character = _armed(Vector3(16, 0, 2.5), 1)
			equip(enemy, id)
			enemy.intent.yaw = PI
			step([enemy], 1)
			enemy.health = 10000.0
			_brain(bot, MatchConfig.Difficulty.HARD, round_number + 1)
			bot.set_physics_process(true)
			for i: int in seconds(1.6):
				await get_tree().physics_frame
			after[id] += bot.global_position.distance_to(enemy.global_position) / 4.0
			bot.free()
			enemy.free()
	_fast(false)
	check(after[&"hammer"] > after[&"smg"] + 0.8 and after[&"hammer"] > 6.0, "backs off from 5.5 m: %s" % [after])
	var tuning: BotTuning = BotBrain.TUNING
	check(tuning.easy.hammer_use < tuning.normal.hammer_use and tuning.normal.hammer_use < tuning.hard.hammer_use, "used more with skill")
	check(tuning.easy.hammer_caution < tuning.normal.hammer_caution and tuning.normal.hammer_caution < tuning.hard.hammer_caution, "and respected more")


## Nothing else on its mind than running to a place.
class Runner extends BotBehaviour:
	var to: Vector3

	func score() -> float:
		return 99.0

	func tick(_delta: float) -> void:
		brain.nav.go_to(to)
		brain.move = brain.nav.follow()
		brain.sprint = true


func test_bots_running_into_it_are_thrown() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	var centre: Vector3 = Vector3(16, 0, 12.0 - HAMMER.shockwave_ahead)
	for distance: float in [1.5, 4.0, 7.0]:
		var way: Array[float] = []
		for running: bool in [false, true]:
			var c: Character = _armed(Vector3(16, 0, 12))
			var bot: Character = spawn(centre + Vector3(0, 0, -distance - (4.0 if running else 0.0)), 1, 180.0)
			if running:
				var runner: Runner = Runner.new(_brain(bot, MatchConfig.Difficulty.NORMAL, 5))
				runner.to = Vector3(16, 0, 16)
				bot.set_physics_process(true)
				for i: int in 3:
					await get_tree().physics_frame
				runner.brain._behaviours.append(runner)
				for i: int in seconds(3.0):
					await get_tree().physics_frame
					if centre.z - bot.global_position.z <= distance:
						break
				check(bot.velocity.z > 5.0, "runs at it: %s" % bot.velocity)
			bot.set_physics_process(true)
			c.weapons._release_shockwave(HAMMER, [])
			var from: float = bot.global_position.z
			var farthest: float = 0.0
			for i: int in seconds(1.0):
				await get_tree().physics_frame
				farthest = maxf(farthest, from - bot.global_position.z)
			way.append(farthest)
			c.free()
			bot.free()
		check(way[1] > way[0] * 0.88, "from %.1f m: %.1f m, one standing there %.1f m" % [distance, way[1], way[0]])


func test_thrown_bots_find_their_way() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	var bot: Character = spawn(Vector3(-16, 0, 14))
	var brain: BotBrain = _brain(bot, MatchConfig.Difficulty.NORMAL, 5)
	bot.set_physics_process(true)
	_fast(true)
	for i: int in seconds(2.0):
		await get_tree().physics_frame
	for push: Vector3 in [Vector3(10, 5.5, 0), Vector3(-10, 5.5, 0), Vector3(0, 5.5, 10)]:
		bot.apply_knockback(push)
		check(brain.nav._thrown_at >= 0.0, "knows it was thrown")
		var landed: bool = false
		for i: int in seconds(1.5): # It may well jump again within that time.
			await get_tree().physics_frame
			landed = landed or (brain.nav._thrown_at < 0.0 and bot.is_on_floor())
		check(landed and brain.nav._thrown_at < 0.0, "and that it has landed")
		var from: Vector3 = bot.global_position
		var travelled: float = 0.0
		for i: int in seconds(12.0): # It may linger at a point for a while.
			await get_tree().physics_frame
			travelled = maxf(travelled, bot.global_position.distance_to(from))
		check(travelled > 3.0, "walks on, %.1f m" % travelled)
	_fast(false)
