extends TestBase
## The heavy pistol: damage by distance, the default pistol's spread and falloff, its slot, ammo and pad, and bots with it.

const HEAVY: WeaponDef = preload("res://game/weapons/defs/heavy_pistol.tres")
const PISTOL: WeaponDef = preload("res://game/weapons/defs/pistol.tres")
const SPOT: Vector3 = Vector3(0, 0, 8)
const HIGH: Vector3 = Vector3(100, 50, 0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 64
	Engine.max_physics_steps_per_frame = 8


func _armed(at: Vector3) -> Character:
	var c: Character = spawn(at)
	c.weapons.take(HEAVY, HEAVY.magazine_size, HEAVY.reserve_ammo)
	equip(c, HEAVY.id)
	return c


## Characters and pickups together, as on physics frames.
func _run(characters: Array[Character], ticks: int) -> void:
	for i: int in ticks:
		step(characters, 1)
		for pickup: WeaponPickup in WeaponPickup.all.duplicate():
			if not pickup.is_queued_for_deletion():
				pickup.tick(DT)


func _pad(at: Vector3) -> WeaponPickup:
	var marker: Marker3D = Marker3D.new()
	add_child(marker)
	marker.global_position = at
	var pickup: WeaponPickup = WeaponPickup.place(marker, HEAVY)
	pickup.set_physics_process(false)
	return pickup


## A long floor far above the test level, for ranges it has no room for.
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


## Shots at the head or the chest until an enemy `metres` from the muzzle to the point of the hit is dead.
func _shots_to_kill(metres: float, head: bool) -> int:
	var c: Character = _armed(HIGH + Vector3(0, 0.55, 80))
	make_precise(c)
	var enemy: Character = spawn(c.global_position + Vector3(0, 0, -metres), 1)
	var hits: Array[ShotResult] = []
	c.fired.connect(func(_w: WeaponInstance, s: ShotResult) -> void: hits.append(s))
	for attempt: int in 6:
		aim(c, enemy.get_head_position() if head else enemy.get_aim_point())
		if attempt == 0: # The hit is on the near side of the body: move that point to the distance asked for.
			var to: Vector3 = (enemy.get_head_position() if head else enemy.get_aim_point()) - c.get_eye_position()
			var probe: ShotResult = Hitscan.shoot(c, c.get_eye_position(), to.normalized(), HEAVY.max_range)
			enemy.global_position.z -= metres - probe.from.distance_to(probe.end)
			step([enemy], 1)
			aim(c, enemy.get_head_position() if head else enemy.get_aim_point())
		c.intent.fire_pressed = true
		step([c], 1)
		if not enemy.alive:
			break
		step([c], seconds(HEAVY.fire_interval))
	for s: ShotResult in hits:
		check(s.victim == enemy and s.headshot == head, "%.1f m: hits the %s" % [metres, "head" if head else "body"])
		check_near(s.from.distance_to(s.end), metres, 0.06, "distance of the hit")
	var needed: int = hits.size() if not enemy.alive else -1
	c.free()
	enemy.free()
	return needed


func test_damage_by_distance() -> void:
	# metres, body, head: the table of the ticket.
	for row: Array in [[0.0, 40.0, 104.0], [25.0, 40.0, 104.0], [29.5, 38.5, 100.0], [44.0, 33.4, 87.0], [60.0, 28.0, 73.0], [100.0, 28.0, 73.0]]:
		check_near(HEAVY.get_damage_at(row[0]), row[1], 0.1, "body at %.1f m" % row[0])
		check_near(HEAVY.get_damage_at(row[0]) * HEAVY.headshot_multiplier, row[2], 0.3, "head at %.1f m" % row[0])
	check(HEAVY.get_damage_at(0.0) * 2.0 < Character.MAX_HEALTH, "never two body shots")
	check(HEAVY.get_damage_at(44.0) * 3.0 >= Character.MAX_HEALTH and HEAVY.get_damage_at(45.0) * 3.0 < Character.MAX_HEALTH, "three up to 44 m")
	check(HEAVY.get_damage_at(HEAVY.max_range) * HEAVY.headshot_multiplier * 2.0 >= Character.MAX_HEALTH, "two head shots at any range")


func test_shots_to_kill() -> void:
	await _plank()
	for row: Array in [[5.0, true, 1], [25.0, true, 1], [29.4, true, 1], [31.0, true, 2], [5.0, false, 3], [25.0, false, 3], [43.8, false, 3], [46.0, false, 4]]:
		var needed: int = await _shots_to_kill(row[0], row[1])
		check(needed == row[2], "%.1f m, %s: %d shots, expected %d" % [row[0], "head" if row[1] else "body", needed, row[2]])


func test_spread_falloff_and_sights_are_those_of_the_pistol() -> void:
	for field: StringName in [&"spread_base", &"spread_per_shot", &"spread_max", &"spread_recovery", &"spread_moving", &"spread_airborne",
			&"spread_crouch_scale", &"aim_spread_scale", &"aim_spread_moving", &"aim_spread_airborne", &"falloff_start", &"falloff_end",
			&"falloff_min", &"max_range", &"aim_zoom", &"aim_in_time", &"aim_out_time", &"aim_speed_scale", &"can_aim", &"scope", &"automatic"]:
		check(HEAVY.get(field) == PISTOL.get(field), "%s: %s, the pistol has %s" % [field, HEAVY.get(field), PISTOL.get(field)])
	for metres: float in [0.0, 25.0, 40.0, 60.0, 90.0]:
		check_near(HEAVY.get_damage_at(metres) / HEAVY.damage, PISTOL.get_damage_at(metres) / PISTOL.damage, 0.0001, "share left at %.0f m" % metres)
	check(HEAVY.damage > PISTOL.damage and HEAVY.fire_interval > PISTOL.fire_interval, "stronger and slower")
	check(HEAVY.magazine_size < PISTOL.magazine_size and HEAVY.reserve_ammo < PISTOL.reserve_ammo, "with less ammo")


func test_ammo_and_fire_rate() -> void:
	var c: Character = _armed(SPOT)
	var held: WeaponInstance = c.weapons.current
	var shots: Array[int] = [0]
	c.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void: shots[0] += 1)
	c.intent.fire = true
	step([c], seconds(HEAVY.fire_interval) * 3)
	check(shots[0] == 1, "one shot per press, got %d" % shots[0])
	c.intent.fire = false
	for i: int in seconds(HEAVY.fire_interval) * 3:
		c.intent.fire_pressed = true
		step([c], 1)
	check(shots[0] == 4, "no faster than its rate: %d in three intervals" % (shots[0] - 1))
	check(held.magazine == HEAVY.magazine_size - shots[0], "a round each")
	c.intent.reload = true
	step([c], seconds(HEAVY.reload_time) + 3)
	check(held.magazine == HEAVY.magazine_size and held.reserve == HEAVY.reserve_ammo - shots[0], "%d + %d after a reload" % [held.magazine, held.reserve])
	held.magazine = 1
	held.reserve = 0
	c.intent.fire_pressed = true
	step([c], 1)
	step([c], seconds(HEAVY.fire_interval) + 2)
	check(held.is_depleted() and c.weapons.current != held, "empty: another weapon comes up")


func test_swap_drop_and_restock() -> void:
	var pad: WeaponPickup = _pad(SPOT)
	var c: Character = spawn(SPOT)
	equip(c, &"pistol")
	_run([c], 5)
	check(pad.available and c.weapons.current.def == PISTOL, "standing on it changes nothing")
	c.intent.use = true
	_run([c], 1)
	var held: WeaponInstance = c.weapons.get_in_slot(WeaponDef.Slot.SECONDARY)
	check(held.def == HEAVY and c.weapons.current == held and c.weapons.weapons.size() == 3, "E: in place of the pistol")
	check(held.magazine == HEAVY.magazine_size and held.reserve == HEAVY.reserve_ammo, "full")
	var drops: Array[WeaponPickup] = WeaponPickup.get_drops()
	check(drops.size() == 1 and drops[0].def == PISTOL, "the pistol lies there")
	check(not pad.available, "the pad is empty")
	held.reserve = 3
	pad._appear()
	_run([c], 2)
	check(held.reserve == HEAVY.reserve_ammo, "walking over another one fills the reserve: %d" % held.reserve)
	c.kill()
	_run([c], 1)
	check(WeaponPickup.get_drops().any(func(p: WeaponPickup) -> bool: return p.def == HEAVY), "the dead drop it")
	c.respawn(Transform3D(Basis.IDENTITY, SPOT))
	check(c.weapons.get_in_slot(WeaponDef.Slot.SECONDARY).def == PISTOL, "a new life starts with the default pistol")


func test_presentation_is_its_own() -> void:
	check(WeaponDef.find(&"heavy_pistol") == HEAVY and not HEAVY.display_name.is_empty(), "found by id, has a name")
	check(HEAVY.get_hold_pose() == "pistol", "held like the pistol")
	check(HEAVY.model != null and HEAVY.model != PISTOL.model, "own model")
	check(HEAVY.icon_polygon.size() > 2 and HEAVY.icon_polygon != PISTOL.icon_polygon, "own icon")
	check(not Geometry2D.triangulate_polygon(HEAVY.icon_polygon).is_empty(), "which can be drawn")
	for point: Vector2 in HEAVY.icon_polygon:
		check(Rect2(0, 0, 100, 40).has_point(point), "in its box: %s" % point)
	for field: StringName in [&"fire_sound", &"reload_start_sound", &"reload_mid_sound", &"reload_end_sound", &"draw_sound"]:
		check(HEAVY.get(field) != null and HEAVY.get(field) != PISTOL.get(field), "own %s" % field)
	check(SoundBank.far_version(HEAVY.fire_sound) == SoundBank.HEAVY_PISTOL_FAR and SoundBank.category(HEAVY.fire_sound) == &"gun", "heard far off, as a gun")
	var model: Node3D = HEAVY.instantiate_model()
	add_child(model)
	var muzzle: Node3D = model.find_child(HEAVY.muzzle_node, true, false) as Node3D
	check(muzzle != null and model.to_local(muzzle.global_position).distance_to(HEAVY.muzzle_offset) < 0.002, "the muzzle is where the def says")


func test_the_pad_on_the_arena() -> void:
	level.free()
	level = (load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(level)
	await get_tree().physics_frame
	var found: Array[WeaponPickup] = WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.get_parent().name == "pickup_04")
	check(found.size() == 1 and found[0].def == HEAVY, "pickup_04 is the heavy pistol")
	check(absf(found[0].global_position.x) < 0.1, "on the centre line")
	for other: Node in get_tree().get_nodes_in_group(&"pickup_point"):
		check(other.name == "pickup_04" or (other as Node3D).global_position.distance_to(found[0].global_position) > 5.0, "not beside %s" % other.name)


## Two pads in each team's yard, at the south and north exits, the amber ones the mirror of the cyan ones.
func test_the_pads_in_the_yards() -> void:
	level.free()
	level = (load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(level)
	await get_tree().physics_frame
	for pair: Array in [["pickup_13", "pickup_14"], ["pickup_15", "pickup_16"]]:
		var at: Array[Vector3] = []
		for spot: String in pair:
			var found: Array[WeaponPickup] = WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.get_parent().name == spot)
			check(found.size() == 1, "%s is on the map" % spot)
			if found.is_empty():
				return
			at.append(found[0].global_position)
			check(found[0].def == HEAVY and found[0].respawn_sec == 30.0, "%s: the heavy pistol, back after 30 s" % spot)
			for team: int in 2:
				for point: Node in get_tree().get_nodes_in_group("spawn_team%d" % team):
					check((point as Node3D).global_position.distance_to(found[0].global_position) > WeaponPickup.TUNING.reach + 0.5,
							"%s is not on %s" % [spot, point.name])
		check(at[0].x < -38.0 and at[1].x > 38.0, "one behind each team's wall: %s" % [at])
		check(absf(at[0].x + at[1].x) < 0.1 and absf(at[0].y - at[1].y) < 0.1 and absf(at[0].z - at[1].z) < 0.1, "mirrored: %s" % [at])


## Two bots on real frames: one fetches it from a pad, then kills with it.
func test_bot_takes_and_fires_it() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 512
	Engine.max_physics_steps_per_frame = 32
	var pad: WeaponPickup = _pad(Vector3(-16, 0, 14))
	pad.set_physics_process(true)
	var bot: Character = spawn(Vector3(-16, 0, 6))
	bot.set_physics_process(true)
	var brain: BotBrain = BotBrain.new()
	brain.difficulty = MatchConfig.Difficulty.NORMAL
	brain.seed_value = 3
	bot.add_child(brain)
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain._grab._verdicts[pad.get_instance_id()] = Vector2i(0, 1) # This one does care.
	for i: int in seconds(8.0):
		await get_tree().physics_frame
		if not pad.available:
			break
	check(bot.weapons.get_in_slot(WeaponDef.Slot.SECONDARY).def == HEAVY, "swaps the pistol for it")
	bot.respawn(Transform3D(Basis.IDENTITY, Vector3(16, 0, 18)))
	bot.weapons.take(HEAVY, HEAVY.magazine_size, HEAVY.reserve_ammo)
	# Nothing else, or it may finish with another weapon what the pistol began. `test_when_bots_draw_it` has the choice between them.
	bot.weapons.weapons.assign([bot.weapons.get_weapon(HEAVY.id)])
	bot.weapons.equip(HEAVY.id)
	var with: Array[StringName] = []
	var shots: Array[int] = [0]
	bot.fired.connect(func(w: WeaponInstance, _s: ShotResult) -> void: shots[0] += int(w.def == HEAVY))
	var enemy: Character = spawn(Vector3(16, 0, 0), 1)
	enemy.died.connect(func(_k: Character, id: StringName, _h: bool) -> void: with.append(id))
	for i: int in seconds(60.0):
		await get_tree().physics_frame
		if not enemy.alive:
			break
	check(shots[0] > 0 and with == [HEAVY.id], "%d shots, killed with %s" % [shots[0], with])


func test_when_bots_draw_it() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.start_match()
	var bot: Character = spawn(SPOT)
	var brain: BotBrain = BotBrain.new()
	bot.add_child(brain)
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain.set_physics_process(false)
	var gun: BotGun = brain.gun
	var plain: WeaponInstance = bot.weapons.get_in_slot(WeaponDef.Slot.SECONDARY)
	check(not gun._wants_special_sidearm(plain, 20.0, false), "the default pistol stays the second choice")
	bot.weapons.take(HEAVY, 7, 21)
	var held: WeaponInstance = bot.weapons.get_in_slot(WeaponDef.Slot.SECONDARY)
	check(gun._wants_special_sidearm(held, 20.0, false), "at middle range")
	check(not gun._wants_special_sidearm(held, 4.0, true) and not gun._wants_special_sidearm(held, 80.0, true), "not up close nor far away")
	held.magazine = 0
	check(not gun._wants_special_sidearm(held, 20.0, false), "not when it has to be loaded first")
	check(gun._has_to_load_special_sidearm(), "which it does once the fight is over")
	held.reserve = 0
	check(not gun._has_to_load_special_sidearm(), "as long as there are rounds")
