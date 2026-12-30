extends TestBase
## Roles, lanes and vantage points of the bots: who gets what, and what they do with it. Sped-up physics frames, as in test_bots.gd.

const SPEED: int = 16
const VOLT: WeaponDef = preload("res://game/weapons/defs/volt_rifle.tres")
const SNIPER: WeaponDef = preload("res://game/weapons/defs/sniper.tres")
const HAMMER: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
const MAPS: Array[String] = ["res://game/maps/arena/arena.tscn", "res://game/maps/rooftops/rooftops.tscn"]
const LONG: BotRole.Kind = BotRole.Kind.LONG
const CLOSE: BotRole.Kind = BotRole.Kind.CLOSE
const MID: BotRole.Kind = BotRole.Kind.MID

var _tuning: BotTuning = BotBrain.TUNING


func setup() -> void:
	await super.setup()
	Game.config.time_limit_sec = 0.0
	Game.config.kill_limit = 0
	Engine.physics_ticks_per_second = 64 * SPEED
	Engine.max_physics_steps_per_frame = SPEED * 4
	Engine.time_scale = SPEED


func _exit_tree() -> void:
	Engine.physics_ticks_per_second = 64
	Engine.max_physics_steps_per_frame = 8
	Engine.time_scale = 1.0


func _open(map: String) -> void:
	level.free()
	level = (load(map) as PackedScene).instantiate() as Node3D
	add_child(level)
	await _run(0.1)
	await BotSim.wait_for_navigation(get_tree())


func _run(duration: float) -> void:
	for i: int in seconds(duration):
		await get_tree().physics_frame


func _run_until(done: Callable, limit_sec: float) -> bool:
	for i: int in seconds(limit_sec):
		if done.call():
			return true
		await get_tree().physics_frame
	return false


func _bot(at: Vector3, team: int, seed_value: int, live: bool = true) -> BotBrain:
	var c: Character = spawn(at, team)
	c.set_physics_process(live)
	var brain: BotBrain = BotBrain.new()
	brain.seed_value = seed_value
	c.add_child(brain)
	return brain


func _at(marker: String) -> Vector3:
	return (level.get_node("Markers/" + marker) as Node3D).global_position


## A whole team at its spawns, standing still, thinking.
func _team(size: int, first_seed: int = 1) -> Array[BotBrain]:
	var brains: Array[BotBrain] = []
	for i: int in size:
		brains.append(_bot(_at("spawn_t0_%02d" % (i + 1)), 0, first_seed + i, false))
	Game.start_match()
	return brains


func _count(brains: Array[BotBrain], kind: BotRole.Kind) -> int:
	return brains.filter(func(b: BotBrain) -> bool: return b.role == kind).size()


## One bot in a role of the test's choice, for as long as it lives.
func _loner(at: Vector3, kind: BotRole.Kind, weapon: WeaponDef = null) -> BotBrain:
	var brain: BotBrain = _bot(at, 0, 5)
	Game.start_match()
	await _run(0.1)
	if weapon != null:
		brain.character.weapons.take(weapon, weapon.magazine_size, weapon.reserve_ammo)
	brain.world.squads[0]._next_review = INF # Which would make a bot on its own MID again.
	brain.set_role(kind)
	brain.lane = 0
	return brain


func test_a_team_has_all_roles() -> void:
	await _open(MAPS[0])
	for first: int in [1, 40, 80]:
		var brains: Array[BotBrain] = _team(8, first)
		await _run(1.0)
		check(_count(brains, LONG) == 2 and _count(brains, CLOSE) == 2 and _count(brains, MID) == 4,
				"8 bots: %d long, %d close, %d mid" % [_count(brains, LONG), _count(brains, CLOSE), _count(brains, MID)])
		for lane: int in BotWorld.LANES:
			check(brains.any(func(b: BotBrain) -> bool: return b.lane == lane), "somebody in lane %d" % lane)
		var flanks: Array = brains.filter(func(b: BotBrain) -> bool: return b.role == CLOSE).map(func(b: BotBrain) -> int: return b.lane)
		flanks.sort()
		check(flanks == [0, BotWorld.LANES - 1], "one flanker on each side: %s" % [flanks])
		# The long-range bots are the ones it suits best.
		var worst: float = brains.filter(func(b: BotBrain) -> bool: return b.role == LONG).map(func(b: BotBrain) -> float: return b.personality.get_fit(LONG)).min()
		for brain: BotBrain in brains:
			check(brain.role != MID or brain.personality.get_fit(LONG) <= worst, "personality decides")
		for brain: BotBrain in brains:
			brain.character.free()
		Game.reset_match()


func test_small_teams_and_loners() -> void:
	await _open(MAPS[0])
	for size: int in [1, 2, 4]:
		var brains: Array[BotBrain] = _team(size)
		await _run(1.0)
		check(_count(brains, MID) >= mini(size, 2), "%d bots: %d mid" % [size, _count(brains, MID)])
		for brain: BotBrain in brains:
			brain.character.free()
		Game.reset_match()


func test_weapons_change_roles_but_never_a_whole_team() -> void:
	await _open(MAPS[0])
	var brains: Array[BotBrain] = _team(8)
	await _run(1.0)
	var squad: BotSquad = brains[0].world.squads[0]
	var mids: Array = brains.filter(func(b: BotBrain) -> bool: return b.role == MID)
	(mids[0] as BotBrain).character.weapons.take(VOLT, VOLT.magazine_size, 0)
	squad.review(_tuning)
	check((mids[0] as BotBrain).role == LONG, "who holds the rifle takes the long range")
	(mids[1] as BotBrain).character.weapons.take(HAMMER, HAMMER.magazine_size, 0)
	squad.review(_tuning)
	check((mids[1] as BotBrain).role == CLOSE, "who holds the hammer goes close")
	for brain: BotBrain in brains:
		brain.character.weapons.take(SNIPER, SNIPER.magazine_size, 0)
	squad.review(_tuning)
	check(_count(brains, LONG) <= 3 and _count(brains, MID) >= 2, "eight sniper rifles do not make eight snipers: %d" % _count(brains, LONG))
	# Without the weapon the extra one goes back.
	for brain: BotBrain in brains:
		brain.character.weapons.get_in_slot(WeaponDef.Slot.PRIMARY).magazine = 0
		brain.character.weapons.get_in_slot(WeaponDef.Slot.PRIMARY).reserve = 0
	squad.review(_tuning)
	squad.review(_tuning)
	check(_count(brains, LONG) == 2, "back to its share: %d" % _count(brains, LONG))


func test_the_dead_leave_their_place_to_the_next() -> void:
	await _open(MAPS[0])
	var brains: Array[BotBrain] = _team(8)
	await _run(1.0)
	var old: BotBrain = brains.filter(func(b: BotBrain) -> bool: return b.role == LONG)[0]
	var world: BotWorld = old.world
	check(await _run_until(func() -> bool: return world.vantages.get_claimed(0, old.id) >= 0 or old.get_state_name() == "grab", 3.0), "a long-range bot has something to do")
	world.vantages.claim(0, 0, old.id)
	old.character.kill()
	await _run(0.2)
	check(world.vantages.get_claimed(0, old.id) == -1, "the point is given back")
	check(not world.vantages.is_free(0, 0, brains[0].id) and world.vantages.is_free(0, 1, brains[0].id), "and rests, for this team")
	check(world.squads[0].members.size() == 7 and world.squads[0].count(LONG) == 1, "one place is free")
	old.character.respawn(Transform3D(Basis.IDENTITY, _at("spawn_t0_01")))
	await _run(1.0)
	check(world.squads[0].count(LONG) == 2, "filled at the next spawn")


func test_lanes_answer_the_enemy() -> void:
	await _open(MAPS[0])
	var brains: Array[BotBrain] = _team(8)
	await _run(1.0)
	var squad: BotSquad = brains[0].world.squads[0]
	var somebody: BotSquad.Member = squad.members.values()[0]
	var before: float = squad._get_load(2, somebody)
	for i: int in 4:
		brains[0].world.report(0, brains[0].world.points[brains[0].world.lane_of.find(2)] + Vector3(0, 0, i * 9.0))
	check(brains[0].world.count_sightings(0, 2) >= 1 and squad._get_load(2, somebody) < before, "enemies seen in a lane call for help there")


func test_vantage_markers() -> void:
	for map: String in MAPS:
		await _open(map)
		var brain: BotBrain = _bot(_at("spawn_t0_01"), 0, 1)
		Game.start_match()
		await _run(0.2)
		var spots: BotVantages = brain.world.vantages
		var markers: Array[Node] = get_tree().get_nodes_in_group(&"vantage_point")
		check(markers.size() >= 8 and spots.points.size() == markers.size(), "%s: all markers in use" % map)
		var nav: RID = get_world_3d().navigation_map
		for node: Node3D in markers:
			var near: Vector3 = NavigationServer3D.map_get_closest_point(nav, node.global_position)
			check(Vector2(near.x - node.global_position.x, near.z - node.global_position.z).length() < 0.45 and absf(near.y - node.global_position.y) < 0.6,
					"%s off navmesh: %s vs %s" % [node.name, node.global_position, near])
			for team: int in 2:
				var path: PackedVector3Array = NavigationServer3D.map_get_path(nav, _at("spawn_t%d_01" % team), near, true)
				check(not path.is_empty() and path[-1].distance_to(near) < 0.7, "team %d can walk to %s" % [team, node.name])
		for team: int in 2:
			var own: int = 0
			for i: int in spots.points.size():
				own += int(spots.suits(i, brain.world.get_front(team)))
			check(own >= 4, "%s: %d points for team %d" % [map, own, team])
		brain.character.free()
		Game.reset_match()


func test_claims_are_exclusive_per_team() -> void:
	var spots: BotVantages = BotVantages.new()
	spots.add(Vector3.ZERO, Vector3.RIGHT, &"a")
	spots.add(Vector3.UP * 4.0, Vector3.LEFT, &"b")
	spots.claim(0, 0, 11)
	check(not spots.is_free(0, 0, 12) and spots.is_free(0, 0, 11) and spots.is_free(0, 1, 12), "one per team")
	spots.claim(1, 0, 11)
	check(spots.is_free(0, 0, 12) and spots.get_claimed(0, 11) == 1, "one point per bot")
	spots.release(0, 11, 20.0)
	check(not spots.is_free(1, 0, 12) and spots.is_free(1, 1, 12), "rests after use")
	check(spots.suits(0, Vector3.RIGHT) and not spots.suits(0, Vector3.LEFT), "a point looks one way")


func test_a_sniper_takes_a_vantage_point_and_moves_on() -> void:
	await _open(MAPS[1])
	var brain: BotBrain = await _loner(_at("spawn_t0_01"), LONG, SNIPER)
	check(await _run_until(func() -> bool: return brain.perch.is_holding(), 40.0), "gets to a point (at %s, %s)" % [brain.character.global_position, brain.get_state_name()])
	var first: int = brain.perch.get_point()
	if first < 0:
		return
	check(brain.world.vantages.get_claimed(0, brain.id) == first, "and has claimed it")
	check(await _run_until(func() -> bool: return brain.perch.moves > 0, _tuning.vantage_idle_sec + 3.0), "leaves when there is nobody to shoot at")
	check(brain.perch.last_reason == "idle", "for that reason: " + brain.perch.last_reason)
	check(await _run_until(func() -> bool: return brain.perch.is_holding(), 40.0) and brain.perch.get_point() != first, "for another point")
	var shooter: Character = spawn(brain.character.global_position - brain.world.vantages.facings[maxi(0, brain.perch.get_point())] * 15.0, 1)
	var moves: int = brain.perch.moves
	brain.character.take_damage(5.0, shooter, &"smg")
	shooter.free()
	check(await _run_until(func() -> bool: return brain.perch.moves > moves, 6.0) and brain.perch.last_reason == "shot at", "shot from behind, it moves: " + brain.perch.last_reason)
	check(await _run_until(func() -> bool: return brain.perch.is_holding(), 40.0), "to a third")
	moves = brain.perch.moves
	var contact: BotContact = BotContact.new()
	contact.who = _bot(_at("spawn_t1_01"), 1, 3, false).character
	contact.life = brain.world.noise_of(contact.who).life
	contact.position = brain.character.global_position + Vector3(3, 0, 0)
	contact.last_known = brain.now + 0.5
	brain.senses.contacts[contact.who.get_instance_id()] = contact
	check(await _run_until(func() -> bool: return brain.perch.moves > moves, 4.0) and brain.perch.last_reason == "flanked", "somebody near is a reason too: " + brain.perch.last_reason)


## The cover point in the middle of the bot's view that is about so far away.
func _find_in_view(brain: BotBrain, distance: float) -> Vector3:
	var eye: Vector3 = brain.character.get_eye_position()
	var facing: Vector3 = brain.world.vantages.facings[brain.perch.get_point()]
	var best: Vector3 = Vector3.INF
	for p: Vector3 in brain.world.points:
		var to: Vector3 = p + Vector3.UP * 1.2 - eye
		if to.normalized().dot(facing) > 0.8 and not brain.senses.is_blocked(eye, eye + to) \
				and absf(to.length() - distance) < absf(best.distance_to(eye) - distance):
			best = p
	return best


func test_shoots_from_the_point_without_leaving_it() -> void:
	await _open(MAPS[1])
	var brain: BotBrain = await _loner(_at("vantage_07"), LONG, SNIPER)
	brain.perch.leave("test")
	for i: int in brain.world.vantages.points.size(): # Only this one.
		brain.world.vantages.bad_points[i] = brain.world.vantages.names[i] != &"vantage_07"
		if brain.world.vantages.names[i] == &"vantage_07":
			brain.world.vantages.bad_points.erase(i)
	brain.world.vantages.reset()
	brain.perch.reset()
	check(await _run_until(func() -> bool: return brain.perch.is_holding(), 10.0), "on the point")
	var place: Vector3 = _at("vantage_07")
	var enemy: Character = spawn(_find_in_view(brain, 22.0), 1)
	enemy.health = 100000.0
	var shots: Array[int] = [0]
	brain.character.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void: shots[0] += 1)
	var farthest: float = 0.0
	for i: int in seconds(12.0):
		await get_tree().physics_frame
		if brain.perch.is_holding():
			farthest = maxf(farthest, brain.character.global_position.distance_to(place))
	check(shots[0] >= 2, "shoots at who it sees: %d" % shots[0])
	check(farthest < BotPerch.ON_POINT + 0.5, "from there: up to %.1f m off" % farthest)


func test_goes_far_for_the_weapon_of_its_role() -> void:
	await _open(MAPS[0])
	var mid: BotBrain = await _loner(_at("spawn_t0_04"), MID)
	mid.set_physics_process(false)
	var volt: WeaponPickup = WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.def == VOLT and p.global_position.x < 0.0)[0]
	for pickup: WeaponPickup in WeaponPickup.all:
		mid._grab._verdicts[pickup.get_instance_id()] = Vector2i(pickup.appearance, 0)
	check(mid._grab.score() == 0.0, "a mid-range bot that does not care stays away")
	mid.set_role(LONG)
	check(mid._grab.score() > 0.0 and BotRole.is_long_range(mid._grab._goal.def), "a long-range bot goes")
	mid.character.global_position = _at("spawn_t0_01")
	mid.set_role(CLOSE)
	check(mid._grab._is_for_role(WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.def == HAMMER)[0]) and not mid._grab._is_for_role(volt), "a flanker wants the hammer")


func test_leaves_a_weapon_to_whom_it_belongs() -> void:
	await _open(MAPS[0])
	var brains: Array[BotBrain] = _team(8)
	await _run(1.0)
	var squad: BotSquad = brains[0].world.squads[0]
	var mid: BotBrain = brains.filter(func(b: BotBrain) -> bool: return b.role == MID)[0]
	check(squad.is_spoken_for(VOLT, mid), "a sniper without a rifle comes first")
	for brain: BotBrain in brains:
		if brain.role == LONG:
			check(not squad.is_spoken_for(VOLT, brain), "it may take it itself")
			brain.character.weapons.take(VOLT, VOLT.magazine_size, 0)
	check(not squad.is_spoken_for(VOLT, mid), "once they are armed anybody may")


## The way of a flanker: along the outer edge and past the middle, where a mid-range bot of the same lane never is.
func test_a_flanker_goes_round() -> void:
	for map: String in MAPS:
		await _open(map)
		var ways: Array[Vector2] = [] # Mean distance from the middle between the edges (0..0.5), greatest depth.
		for kind: BotRole.Kind in [MID, CLOSE]:
			var brain: BotBrain = await _loner(_at("spawn_t0_01"), kind)
			for pickup: WeaponPickup in WeaponPickup.all:
				pickup.available = false
			var sum: float = 0.0
			var count: int = 0
			var deepest: float = 0.0
			for i: int in seconds(60.0):
				await get_tree().physics_frame
				var at: Vector3 = brain.character.global_position
				var depth: float = brain.get_depth(at)
				deepest = maxf(deepest, depth)
				if i % 16 == 0 and depth > 0.2 and depth < 0.7 and not brain._roam._turned_in:
					sum += absf((at.dot(brain.world._across) - brain.world._across_from) / brain.world._across_size - 0.5)
					count += 1
			ways.append(Vector2(sum / maxi(1, count), deepest))
			brain.character.free()
			Game.reset_match()
		print("      from the middle line, deepest: mid %s, close %s" % [ways[0], ways[1]])
		check(ways[1].x > ways[0].x or ways[1].x > 0.33, "%s: keeps to the edge: %s" % [map, ways])
		check(ways[1].y > 0.6 and ways[1].y > ways[0].y, "%s: gets behind the enemy's line: %s" % [map, ways])


func test_one_flanker_at_a_time() -> void:
	await _open(MAPS[0])
	var brains: Array[BotBrain] = _team(8)
	await _run(1.0)
	var squad: BotSquad = brains[0].world.squads[0]
	squad.reset()
	var close: Array = brains.filter(func(b: BotBrain) -> bool: return b.role == CLOSE)
	check(squad.may_raid(close[0]) and squad.may_raid(close[0]), "the first goes, and keeps going")
	check(not squad.may_raid(close[1]), "the second waits")
	squad.end_raid((close[0] as BotBrain).id)
	check(not squad.may_raid(close[1]), "a while")
	Game.time_elapsed += _tuning.raid_interval_sec * 1.4
	check(squad.may_raid(close[1]), "then it is its turn")


func test_difficulty_is_how_well_not_whether() -> void:
	check(_tuning.easy.relocate_sec > _tuning.normal.relocate_sec and _tuning.normal.relocate_sec > _tuning.hard.relocate_sec, "better bots move on sooner")
	check(_tuning.easy.stalk_chance < _tuning.normal.stalk_chance and _tuning.normal.stalk_chance < _tuning.hard.stalk_chance, "and time their attack better")
	await _open(MAPS[0])
	var brains: Array[BotBrain] = []
	for i: int in 8:
		brains.append(_bot(_at("spawn_t0_%02d" % (i + 1)), 0, i + 1, false))
		brains[i].difficulty = MatchConfig.Difficulty.EASY
	Game.start_match()
	await _run(1.0)
	check(_count(brains, LONG) == 2 and _count(brains, CLOSE) == 2, "easy bots have roles too")


## Both maps, 150 s of 8 against 8. Before there were roles, over 16 minutes each: rooftops 17 % of the time in the middle third, 8 to 9 % on vantage points and
## 28 % on high ground; arena 20 to 22 %, 4 % and 14 %; next to no kills with katana and hammer (3 to 5 %) on either.
func test_bots_use_the_map() -> void:
	for map: String in MAPS:
		await _open(map)
		var sim: BotSim = BotSim.new()
		sim.base_seed = 1 + _seed
		add_child(sim)
		sim.start(8)
		await _run(150.0)
		var census: BotCensus = sim.census
		var rooftops: bool = map == MAPS[1]
		print("      " + census.get_report().replace("\n", "\n      "))
		check(census.get_vantage_time() > (0.115 if rooftops else 0.065), "%s: %.1f %% on vantage points" % [map, 100.0 * census.get_vantage_time()])
		check(census.get_high_time() > (0.27 if rooftops else 0.155), "%s: %.1f %% on high ground" % [map, 100.0 * census.get_high_time()])
		check(census.vantages.size() >= 9, "%s: %d points used" % [map, census.vantages.size()])
		check(census.get_coverage() > 0.55, "%s: %.0f %% of the map" % [map, 100.0 * census.get_coverage()])
		for role: int in 3:
			check(census.roles[role].get("samples", 0) > 0.12 * census.samples, "%s: somebody is %s" % [map, BotRole.NAMES[role]])
		check(census.roles[LONG].get("holding", 0) > 0.1 * census.roles[LONG]["samples"], "%s: snipers hold points" % map)
		check(sim.get_worst_perched_sec() < 20.0, "%s: but not for ever without a step: %.1f s" % [map, sim.get_worst_perched_sec()])
		check(sim.get_mean_tick_ms() < 2.0, "%s: %.2f ms a tick" % [map, sim.get_mean_tick_ms()])
		sim.free()
		Game.reset_match()
