extends TestBase
## The shotgun: its pattern and what it takes to kill with it by distance and by aim, one hit for all pellets, shells one by one, the pump, and that nothing
## about moving spreads it.

const SHOTGUN: WeaponDef = preload("res://game/weapons/defs/shotgun.tres")
const HIGH: Vector3 = Vector3(100, 50, 0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 64
	Engine.max_physics_steps_per_frame = 8


func _armed(at: Vector3 = Vector3(0, 0, 12), magazine: int = 6, reserve: int = 12) -> Character:
	var c: Character = spawn(at)
	c.weapons.take(SHOTGUN, magazine, reserve)
	step([c], seconds(SHOTGUN.draw_time) + 2)
	return c


func _rig(c: Character) -> PlayerController:
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.set_physics_process(false)
	return rig


func _press(c: Character, ticks: int = 1) -> void:
	c.intent.fire_pressed = true
	step([c], ticks)


func _record(c: Character) -> Array[ShotResult]:
	var shots: Array[ShotResult] = []
	c.fired.connect(func(_w: WeaponInstance, shot: ShotResult) -> void: shots.append(shot))
	return shots


## Degrees between a pellet and the view.
func _off(pellet: ShotResult, view: Vector3) -> float:
	return rad_to_deg((pellet.end - pellet.from).angle_to(view))


## A floor far above the test level, for ranges it has no room for.
func _plank() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(40, 1, 200)
	body.add_child(shape)
	body.position = HIGH
	add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame


# --- Numbers ------------------------------------------------------------------------------------

func test_the_numbers_of_the_ticket() -> void:
	check(SHOTGUN.pellets == 8 and SHOTGUN.damage == 16.0 and SHOTGUN.headshot_multiplier == 1.25, "eight pellets of 16, a quarter more to the head")
	check(SHOTGUN.fire_interval == 0.85 and not SHOTGUN.automatic, "the pace")
	check(SHOTGUN.magazine_size == 6 and SHOTGUN.reload_per_round and SHOTGUN.rounds_per_cell == 1, "six shells, one at a time")
	check_near(SHOTGUN.get_damage_at(10.0), 16.0, 0.001, "full up to 10 m")
	check_near(SHOTGUN.get_damage_at(20.0), 12.8, 0.001, "in a straight line")
	check_near(SHOTGUN.get_damage_at(30.0), 9.6, 0.001, "to 60 % at 30 m")
	check_near(SHOTGUN.get_damage_at(90.0), 9.6, 0.001, "and no less")


func test_the_pattern() -> void:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	var exact: PackedVector2Array = PelletPattern.get_offsets(8, 0.0, 1.0, dice)
	check(exact.size() == 8 and exact[0] == Vector2.ZERO and exact[1].is_equal_approx(Vector2.UP * -1.0), "one in the middle, the first of the ring above it")
	for i: int in range(1, 8):
		check_near(exact[i].length(), 1.0, 0.0001, "on the edge of the cone")
		check_near(exact[i].distance_to(exact[i % 7 + 1]), 2.0 * sin(PI / 7.0), 0.0001, "and evenly round it")
	dice.seed = 5
	check(PelletPattern.get_offsets(8, 0.0, 1.0, dice) == exact, "without jitter always the same")
	for turn: int in 200:
		var moved: PackedVector2Array = PelletPattern.get_offsets(8, SHOTGUN.pellet_jitter, 1.0, dice)
		for i: int in 8:
			if moved[i].length() > 1.0001 or moved[i].distance_to(exact[i] * (1.0 - SHOTGUN.pellet_jitter)) > SHOTGUN.pellet_jitter + 0.0001:
				check(false, "pellet %d is at %s" % [i, moved[i]])
	check(moved_apart(dice), "but a little different each time")


func moved_apart(dice: RandomNumberGenerator) -> bool:
	return PelletPattern.get_offsets(8, SHOTGUN.pellet_jitter, 1.0, dice) != PelletPattern.get_offsets(8, SHOTGUN.pellet_jitter, 1.0, dice)


## Shots until an enemy `metres` away is dead, `aside` metres beside the middle of the chest, as the fewest and the most of many tries.
func _shots_to_kill(metres: float, aside: float, dice: RandomNumberGenerator) -> Vector2i:
	var c: Character = _armed(HIGH + Vector3(0, 0.55, 80))
	var enemy: Character = spawn(c.global_position + Vector3(0, 0, -metres), 1)
	var range_seen: Vector2i = Vector2i(99, 0)
	for attempt: int in 40:
		var angle: float = dice.randf() * TAU if aside > 0.0 else 0.0
		aim(c, enemy.get_aim_point() + Vector3(cos(angle) * aside, sin(angle) * aside, 0))
		step([c], 1)
		var left: float = Character.MAX_HEALTH
		var shots: int = 0
		while left > 0.0 and shots < 30:
			shots += 1
			var ways: PackedVector3Array = PelletPattern.get_directions(c.get_aim_basis(), SHOTGUN, SHOTGUN.spread_base, dice)
			left -= Hitscan.shoot_pellets(c, c.get_eye_position(), ways, SHOTGUN.max_range).get_damage_to(enemy, SHOTGUN)
		range_seen = Vector2i(mini(range_seen.x, shots), maxi(range_seen.y, shots))
	c.free()
	enemy.free()
	return range_seen


## The table for the hand-over is what this prints.
func test_shots_to_kill_by_distance_and_aim() -> void:
	await _plank()
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 83
	print("      shots to kill from the hip: metres, then the fewest and the most by how far beside the chest the aim is (0, 10, 20, 30 cm)")
	for metres: float in [2.0, 3.0, 5.0, 6.0, 7.0, 8.0, 10.0, 12.0, 15.0, 20.0, 25.0, 30.0, 40.0]:
		var row: String = "      %4.0f m " % metres
		for aside: float in [0.0, 0.1, 0.2, 0.3]:
			var seen: Vector2i = _shots_to_kill(metres, aside, dice)
			row += "   %2d-%2d" % [seen.x, seen.y]
			if aside == 0.0 and metres <= 6.0 or aside <= 0.1 and metres <= 5.0 or aside <= 0.2 and metres <= 2.0:
				check(seen == Vector2i.ONE, "%.0f m, %.1f m off: always one shot, %s" % [metres, aside, seen])
			if aside == 0.0 and metres >= 10.0 and metres <= 15.0:
				check(seen.x >= 2 and seen.y <= 3, "%.0f m: two or three, %s" % [metres, seen])
			if metres >= 20.0:
				check(seen.x >= 3, "%.0f m, %.1f m off: no weapon for this distance, %s" % [metres, aside, seen])
		print(row)


# --- The shot -----------------------------------------------------------------------------------

func test_one_hit_for_all_pellets() -> void:
	var c: Character = _armed()
	var enemy: Character = spawn(Vector3(0, 0, 8), 1)
	var shots: Array[ShotResult] = _record(c)
	var hits: Array[float] = []
	c.hit_landed.connect(func(_v: Character, amount: float, _h: bool, _k: bool) -> void: hits.append(amount))
	enemy.health = 1000.0
	aim(c, enemy.get_aim_point())
	_press(c)
	check(shots.size() == 1 and shots[0].pellets.size() == 8 and shots[0].victim == enemy, "one shot of eight, fired on the tick of the press")
	check(hits == [128.0] and enemy.health == 872.0, "one hit of 128: %s" % [hits])
	check(c.weapons.current.magazine == 5, "for one shell")
	enemy.free()


func test_two_people_side_by_side() -> void:
	var c: Character = _armed(Vector3(0, 0, 14))
	var pair: Array[Character] = [spawn(Vector3(-0.34, 0, 8), 1), spawn(Vector3(0.34, 0, 8), 1)]
	var hits: Dictionary[Character, float] = {}
	var times: Array[int] = [0]
	c.hit_landed.connect(func(v: Character, amount: float, _h: bool, _k: bool) -> void:
		hits[v] = amount
		times[0] += 1)
	aim(c, Vector3(0, 1.17, 0))
	_press(c)
	check(times[0] == 2 and hits.size() == 2, "each is hurt once: %s" % [hits.values()])
	for v: Character in pair:
		check(hits.get(v, 0.0) >= 32.0 and hits.get(v, 0.0) <= 100.0, "by the pellets that hit them: %s" % [hits.values()])


func test_head_pellets_count_a_quarter_more() -> void:
	var c: Character = _armed()
	make_precise(c) # All eight through one hole.
	c.weapons.current.def.pellet_jitter = 0.0
	var enemy: Character = spawn(Vector3(0, 0, 8), 1)
	enemy.health = 1000.0
	var heads: Array[bool] = []
	c.hit_landed.connect(func(_v: Character, _a: float, head: bool, _k: bool) -> void: heads.append(head))
	aim(c, enemy.get_head_position())
	_press(c)
	check_near(enemy.health, 840.0, 0.01, "8 x 20")
	step([c], seconds(SHOTGUN.fire_interval))
	aim(c, enemy.get_aim_point())
	_press(c)
	check_near(enemy.health, 712.0, 0.01, "8 x 16")
	check(heads == [true, false], "told apart: %s" % [heads])


func test_nothing_spreads_it_and_the_sights_tighten_it() -> void:
	var c: Character = _armed()
	check_near(c.weapons.get_spread_deg(), 2.5, 0.0001, "standing")
	c.velocity = Vector3(0, 0, -c.tuning.sprint_speed)
	check_near(c.weapons.get_spread_deg(), 2.5, 0.0001, "running")
	c.global_position.y += 5.0
	step([c], 2)
	check(not c.is_on_floor(), "in the air")
	check_near(c.weapons.get_spread_deg(), 2.5, 0.0001, "flying")
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 12)))
	c.weapons.take(SHOTGUN, 6, 12)
	step([c], seconds(SHOTGUN.draw_time) + 2)
	c.intent.aim = true
	step([c], seconds(SHOTGUN.aim_in_time) + 1)
	check_near(c.weapons.get_spread_deg(), 1.8, 0.0001, "in the sights")
	var shots: Array[ShotResult] = _record(c)
	var view: Vector3 = c.get_aim_direction()
	_press(c)
	for pellet: ShotResult in shots[0].pellets:
		check(_off(pellet, view) <= 1.8001, "a pellet %.2f degrees off" % _off(pellet, view))


func test_shoots_in_a_slide_and_a_jump() -> void:
	for air: bool in [false, true]:
		var c: Character = _armed(Vector3(0, 0, 14))
		var shots: Array[ShotResult] = _record(c)
		c.velocity = Vector3(0, 6.0 if air else 0.0, -9.0)
		c.intent.jump = air
		c.intent.crouch = not air
		step([c], 3)
		check(c.is_on_floor() != air, "air %s" % air)
		_press(c)
		check(shots.size() == 1, "air %s: on the tick of the press" % air)
		c.free()


# --- Shells ---------------------------------------------------------------------------------------

func test_the_pace_and_the_shells() -> void:
	var c: Character = _armed()
	var shots: Array[ShotResult] = _record(c)
	for i: int in seconds(SHOTGUN.fire_interval * 2.0) + 2:
		_press(c)
	check(shots.size() == 3, "three in two intervals however fast one clicks: %d" % shots.size())
	step([c], seconds(SHOTGUN.fire_interval))
	c.intent.fire = true
	step([c], seconds(SHOTGUN.fire_interval * 3.0))
	check(shots.size() == 4, "and holding the button fires once more: %d" % shots.size())
	c.intent.fire = false
	check(c.weapons.current.magazine == 2, "two left")
	c.intent.reload = true
	step([c], 1)
	step([c], seconds(SHOTGUN.reload_time) + 1)
	check(c.weapons.is_reloading() and c.weapons.current.magazine == 3 and c.weapons.current.reserve == 11, "one shell in")
	step([c], 5)
	_press(c)
	check(shots.size() == 5 and not c.weapons.is_reloading() and c.weapons.current.magazine == 2, "a shot breaks off the reload at once")


func test_taking_dropping_and_keeping_a_spent_one() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 1, 0)
	check(c.weapons.get_weapon(&"smg") == null, "in place of the machine gun")
	_press(c)
	step([c], seconds(SHOTGUN.fire_interval) + 2)
	var held: WeaponInstance = c.weapons.get_weapon(&"shotgun")
	check(held != null and held.is_depleted() and c.weapons.current != held, "spent it stays, and another weapon comes up")
	check(c.weapons.take_ammo(SHOTGUN, 30) == 12 and held.reserve == 12, "rounds from a pad fill it")
	var old: WeaponInstance = c.weapons.take(WeaponDef.find(&"smg"), 30, 90)
	check(old == held, "it leaves only for another weapon")


func test_the_rack_shows_the_shells() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 4, 0)
	var body: AvatarVisual = c.visual as AvatarVisual
	body._process(DT)
	check(body._rack != null and body._rack.rounds.size() == 6, "six places")
	check(body._rack.get_shown(3) == CellRack.Look.LIVE and body._rack.get_shown(4) == CellRack.Look.GONE, "four of them full")
	_press(c)
	body._process(DT)
	check(body._rack.get_shown(3) == CellRack.Look.GONE, "one less after a shot")


# --- The picture ----------------------------------------------------------------------------------

func test_eight_tracers_and_no_heap_of_sparks() -> void:
	var c: Character = _armed(Vector3(0, 0, 0))
	aim(c, Vector3(0, 1.6, -30))
	var tracers: int = Fx._next_tracer
	var sparks: int = Fx._next_impact
	_press(c)
	check(posmod(Fx._next_tracer - tracers, Fx.TRACER_POOL) == 8, "a tracer for each pellet")
	var many: int = posmod(Fx._next_impact - sparks, Fx.IMPACT_POOL)
	var enemy: Character = spawn(Vector3(0, 0, -2.0), 1)
	step([c], seconds(SHOTGUN.fire_interval))
	aim(c, enemy.get_aim_point())
	sparks = Fx._next_impact
	_press(c)
	var few: int = posmod(Fx._next_impact - sparks, Fx.IMPACT_POOL)
	check(many <= 9 and few >= 1 and few <= 4, # One of them is the shell that leaves the gun.
			 "sparks far away %d, up close %d" % [many, few])


## After a shot the pump goes back and home again before the next one, the left hand with it, and the right one stays where it is.
func test_the_pump() -> void:
	for aimed: bool in [false, true]:
		var c: Character = _armed()
		var view: Viewmodel = _rig(c).viewmodel
		c.intent.aim = aimed
		for i: int in 80:
			step([c], 1)
			view._process(DT)
		var model: Node3D = view._models[&"shotgun"]
		var pump: Node3D = model.find_child("pump", true, false) as Node3D
		var rest: Vector3 = CellRack.get_place(pump, model).origin
		_press(c)
		var most: float = 0.0
		for i: int in seconds(SHOTGUN.fire_interval) - 1:
			view._process(DT)
			step([c], 1)
			var back: Vector3 = CellRack.get_place(pump, model).origin - rest
			most = maxf(most, back.z)
			if absf(back.x) > 0.0001 or absf(back.y) > 0.0001 or back.z < -0.0001:
				check(false, "aimed %s: the pump went to %s" % [aimed, back])
			var left: Vector3 = model.transform.affine_inverse() * view._arms.get_palm(FirstPersonArms.LEFT)
			if left.distance_to(SHOTGUN.left_hand_offset + Vector3(0, 0, back.z)) > 0.002:
				check(false, "aimed %s, tick %d: the left hand is off the pump" % [aimed, i])
			var right: Vector3 = model.transform.affine_inverse() * view._arms.get_palm(FirstPersonArms.RIGHT)
			if right.distance_to(SHOTGUN.right_hand_offset) > 0.002:
				check(false, "aimed %s, tick %d: the right hand left the grip" % [aimed, i])
		check_near(most, SHOTGUN.pump_travel, 0.003, "aimed %s: drawn back all the way" % aimed)
		check(CellRack.get_place(pump, model).origin.distance_to(rest) < 0.001, "aimed %s: and home again" % aimed)
		c.free()


func test_has_a_name_and_an_icon() -> void:
	check(WeaponDef.find(&"shotgun") == SHOTGUN and SHOTGUN.display_name == "SHOTGUN", "by its id")
	check(not Geometry2D.triangulate_polygon(SHOTGUN.icon_polygon).is_empty(), "an icon that can be filled")
	for point: Vector2 in SHOTGUN.icon_polygon:
		check(Rect2(0, 0, 100, 40).has_point(point), "inside its box: %s" % point)


# --- On the maps ----------------------------------------------------------------------------------

## A mirrored pair in the two homes, a few steps from every spawn.
func test_a_pad_in_each_home() -> void:
	for row: Array in [["res://game/maps/arena/arena.tscn", "pickup_17", "pickup_18"], ["res://game/maps/rooftops/rooftops.tscn", "pickup_19", "pickup_20"]]:
		level.free()
		level = (load(row[0]) as PackedScene).instantiate() as Node3D
		add_child(level)
		var at: Array[Vector3] = []
		for team: int in 2:
			var spot: String = row[1 + team]
			var found: Array[WeaponPickup] = WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.get_parent().name == spot)
			check(found.size() == 1 and found[0].def == SHOTGUN and found[0].respawn_sec == 30.0, "%s: a shotgun, back after 30 s" % spot)
			if found.is_empty():
				return
			at.append(found[0].global_position)
			for home: Node3D in get_tree().get_nodes_in_group("spawn_team%d" % team):
				var far: float = home.global_position.distance_to(at[team])
				check(far > 1.5 and far < 24.0, "%s: %.1f m from %s" % [spot, far, home.name])
		check(at[0].distance_to(at[1] * Vector3(-1, 1, 1)) < 0.1, "mirrored: %s" % [at])


# --- Bots -----------------------------------------------------------------------------------------

## Thinks and walks by itself from now on, at eight times the usual speed.
func _brain(bot: Character) -> BotBrain:
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 512
	Engine.max_physics_steps_per_frame = 32
	bot.set_physics_process(true)
	var brain: BotBrain = BotBrain.new()
	brain.difficulty = MatchConfig.Difficulty.HARD
	brain.seed_value = 3
	bot.add_child(brain)
	return brain


## Closes in on somebody far off without firing the shotgun at them, and kills them with it up close.
func test_bot_comes_close_and_kills() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	var bot: Character = _armed(Vector3(16, 0, 14))
	var enemy: Character = spawn(Vector3(16, 0, -14), 1)
	enemy.health = 100.0
	var brain: BotBrain = _brain(bot)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var ranges: Array[float] = []
	var with: Array[StringName] = []
	bot.fired.connect(func(w: WeaponInstance, _s: ShotResult) -> void:
		if w.def == SHOTGUN:
			ranges.append(bot.global_position.distance_to(enemy.global_position))
		elif enemy.alive:
			enemy.health = 100.0) # The pistol on the way there is not what this is about.
	enemy.died.connect(func(_k: Character, id: StringName, _h: bool) -> void: with.append(id))
	var used_other: bool = false
	for i: int in seconds(20.0):
		await get_tree().physics_frame
		used_other = used_other or bot.weapons.current.def != SHOTGUN
		if not enemy.alive:
			break
	print("      a bot fired it from %s m" % [ranges.map(func(m: float) -> float: return snappedf(m, 0.1))])
	check(with == [&"shotgun"], "a kill with it: %s" % [with])
	check(used_other, "another weapon while the enemy was far off")
	check(not ranges.is_empty() and ranges.max() <= BotBrain.TUNING.shotgun_give_up_range + 0.5, "never from far away")


func test_bot_takes_it_from_a_pad() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	var marker: Marker3D = Marker3D.new()
	add_child(marker)
	marker.global_position = Vector3(-16, 0, 14)
	var pad: WeaponPickup = WeaponPickup.place(marker, SHOTGUN)
	var bot: Character = spawn(Vector3(-16, 0, 6))
	var brain: BotBrain = _brain(bot)
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain._grab._verdicts[pad.get_instance_id()] = Vector2i(pad.appearance, 1)
	brain.role = BotRole.Kind.LONG
	check(not brain._grab._is_better(pad), "not for one who waits for a rifle")
	brain.role = BotRole.Kind.MID
	for i: int in seconds(8.0):
		await get_tree().physics_frame
		if not pad.available:
			break
	check(bot.weapons.get_in_slot(WeaponDef.Slot.PRIMARY).def == SHOTGUN, "in place of the machine gun")
	check(brain.gun.has_shotgun(), "and knows what it has")
