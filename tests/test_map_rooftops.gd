extends TestBase
## The rooftop map: markers and bodies, spawns, routes, high places, the drop around and between the roofs, and a match of bots.

const MAP: String = "res://game/maps/rooftops/rooftops.tscn"
const BODIES: Array[String] = ["RoofsBody", "FrontsBody", "BridgesBody", "HutsBody", "WallsBody", "PlantBody", "ParapetsBody",
		"TowersBody", "SiteBody", "CraneBody", "BelowBody"]
const SPOTS: Array[String] = ["water_tower_0", "water_tower_1", "tower_walk_0", "billboard_0", "catwalk_1", "stair_house_0", "corner_tower_1",
		"rotor", "radio_hut", "hotel_roof", "hotel_sign", "site_floor_0", "crane_jib", "crane_cab", "crane_load"]
const PICKUPS: Dictionary[String, StringName] = {"pickup_07": &"sniper", "pickup_08": &"sniper", "pickup_09": &"hammer",
		"pickup_10": &"heavy_pistol", "pickup_11": &"volt_rifle", "pickup_12": &"volt_rifle",
		"pickup_19": &"shotgun", "pickup_20": &"shotgun"}
## The lowest roof, and what lies beyond the outermost walls (a crane's jib reaches out over the south).
const LOWEST_ROOF: float = 4.0
const EDGE: Vector2 = Vector2(54.6, 39.0)
## The lowest thing drawn, and as far out from the middle as a fall can end: nobody goes farther sideways on the way down.
const STREET: float = -46.0
const FALL_REACH: Vector2 = Vector2(110.0, 95.0)
const TIME_SCALE: int = 8
## Name -> where a bot starts, and the way over the edge.
const RIMS: Dictionary[String, Array] = {
	"home": [Vector3(-50.6, 6.05, -16.0), Vector3.LEFT],
	"high roof": [Vector3(-27.0, 8.55, -21.8), Vector3.LEFT],
	"helipad": [Vector3(-5.8, 8.55, -16.5), Vector3.LEFT],
	"middle roof": [Vector3(-15.7, 6.05, 6.8), Vector3.RIGHT],
	"hotel": [Vector3(-4.4, 6.05, 4.0), Vector3.LEFT],
	"low roof": [Vector3(-26.6, 4.05, 28.6), Vector3.BACK],
	"site floor": [Vector3(-4.6, 7.25, 30.5), Vector3.BACK],
}

var map: Rooftops


func setup() -> void:
	Game.config = MatchConfig.new()
	Game.config.time_limit_sec = 0.0
	Game.config.kill_limit = 0
	Game.reset_match()
	map = (load(MAP) as PackedScene).instantiate() as Rooftops
	add_child(map)
	# The map of the test before leaves the navigation server a few frames late.
	await _frames(5)
	await BotSim.wait_for_navigation(get_tree())


func _exit_tree() -> void:
	_fast(false)


func _fast(on: bool) -> void:
	Engine.physics_ticks_per_second = 64 * (TIME_SCALE if on else 1)
	Engine.max_physics_steps_per_frame = TIME_SCALE * 4 if on else 8
	Engine.time_scale = TIME_SCALE if on else 1


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _live(at: Vector3, team: int = 0) -> Character:
	var c: Character = spawn(at, team)
	c.set_physics_process(true)
	return c


func _place(marker: String) -> Vector3:
	return (map.get_node("Markers/" + marker) as Node3D).global_position


func _nav_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)
	return path if not path.is_empty() and _flat(path[path.size() - 1], to) < 0.7 else PackedVector3Array()


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Every upward face below this place, from the top down.
func _floors(x: float, z: float) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var from: Vector3 = Vector3(x, 60.0, z)
	while found.size() < 12:
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, Vector3(x, -60.0, z), Layers.WORLD)
		query.hit_back_faces = false
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			break
		if hit.normal.y > 0.3:
			found.append(hit.position)
		from = hit.position + Vector3.DOWN * 0.02
	return found


func test_what_the_map_has() -> void:
	for body: String in BODIES:
		check(map.get_node_or_null("Map/City/" + body) is StaticBody3D, "%s is solid" % body)
	for spot: String in SPOTS:
		check(map.get_node_or_null("Markers/spot_" + spot) is Marker3D, "marker spot_%s" % spot)
	for pad: String in PICKUPS:
		var there: Array = WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.global_position.distance_to(_place(pad)) < 1.0)
		check(there.size() == 1 and (there[0] as WeaponPickup).def.id == PICKUPS[pad], "%s has a %s" % [pad, PICKUPS[pad]])


func test_spawns_and_cover() -> void:
	for team: int in 2:
		var side: float = -1.0 if team == 0 else 1.0
		var nodes: Array[Node] = get_tree().get_nodes_in_group("spawn_team%d" % team)
		check(nodes.size() >= 8, "room for a whole team")
		for node: Node3D in nodes:
			check(node.global_position.x * side > 0.0 and -node.global_basis.z.x * side < -0.5, "%s is on its side and faces the enemy" % node.name)
			var c: Character = spawn(node.global_position, team, rad_to_deg(node.global_rotation.y))
			step([c], seconds(0.5))
			check(c.is_on_floor() and c.global_position.distance_to(node.global_position) < 0.4, "%s: lands on the roof (%s)" % [node.name, c.global_position])
			c.intent.move = Vector2(0, 1)
			step([c], seconds(0.5))
			check(_flat(c.global_position, node.global_position) > 1.0, "%s: can walk off" % node.name)
			c.free()
	var starts: Array[Vector3] = [_place("spawn_t0_01"), _place("spawn_t1_01")]
	for group: String in ["spawn_team0", "spawn_team1", "cover_point"]:
		for node: Node3D in get_tree().get_nodes_in_group(group):
			var at: Vector3 = node.global_position
			var near: Vector3 = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, at)
			check(_flat(near, at) < 0.45 and absf(near.y - at.y) < 0.6, "%s off navmesh: %s vs %s" % [node.name, at, near])
			for start: Vector3 in starts:
				check(not _nav_path(start, at).is_empty(), "%s unreachable from %s" % [node.name, start])


## Nobody starts in the sights of the other side.
func test_no_spawn_sees_an_enemy_spawn() -> void:
	for a: Node3D in get_tree().get_nodes_in_group(&"spawn_team0"):
		for b: Node3D in get_tree().get_nodes_in_group(&"spawn_team1"):
			var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(a.global_position + Vector3.UP * 1.6,
					b.global_position + Vector3.UP * 1.6, Layers.WORLD)
			check(not get_world_3d().direct_space_state.intersect_ray(query).is_empty(), "%s sees %s" % [a.name, b.name])


## North over the helipad, through the middle past the hotel, south over the building site.
func test_three_ways_across() -> void:
	for middle: Vector3 in [Vector3(0, 8.5, -18), Vector3(0, 6, -6.5), Vector3(0, 4, 19)]:
		for team: int in 2:
			var path: PackedVector3Array = _nav_path(_place("spawn_t%d_01" % team), middle)
			check(not path.is_empty(), "team %d gets to %s" % [team, middle])
			for point: Vector3 in path:
				check(point.x * (team * 2 - 1) > -8.0, "without crossing the middle elsewhere (%s)" % point)


## Everything drawn is solid: whoever gets up there stands on it.
func test_high_places_hold_a_player() -> void:
	var placed: Dictionary[String, Character] = {}
	for spot: String in SPOTS:
		placed[spot] = _live(_place("spot_" + spot) + Vector3.UP * 0.6)
	await _frames(100)
	for spot: String in placed:
		var c: Character = placed[spot]
		check(c.alive and c.is_on_floor() and absf(c.global_position.y - _place("spot_" + spot).y) < 0.4, "%s: stands at %s" % [spot, c.global_position])


## The gaps are there to be jumped: the narrow ones with a sprint, the wide one in the north only by whoever brings more speed.
func test_gaps_can_be_jumped() -> void:
	# From, where the roof ends, where the next begins, speed at the take-off (0: a sprint), across.
	for jump: Array in [[Vector3(-20.5, 6.05, -2.3), -13.0, -8.0, 0.0, true], [Vector3(-24.0, 8.55, -23.3), -16.5, -8.0, 0.0, false],
			[Vector3(-24.0, 8.55, -23.3), -16.5, -8.0, 13.0, true]]:
		var c: Character = spawn(jump[0], 0, -90.0)
		c.intent.move = Vector2(0, 1)
		c.intent.sprint = true
		var off: bool = false
		for i: int in seconds(3.0):
			if not off and c.global_position.x > jump[1] - 0.3:
				off = true
				c.intent.jump = true
				if jump[3] > 0.0:
					c.velocity.x = jump[3]
			step([c], 1)
			if off and (c.is_on_floor() and c.global_position.x > jump[2] - 0.5 or c.global_position.y < 0.0):
				break
		var across: bool = c.global_position.x > jump[2] - 0.5 and c.global_position.y > LOWEST_ROOF
		check(off and across == jump[4], "from %s at %s m/s: ends at %s" % [jump[0], jump[3], c.global_position])
		c.free()


## Below the roofs and around them there is no ledge to land on, only the drop. The walls of the buildings go down past the kill zone.
func test_nothing_to_stand_on_below_or_outside() -> void:
	var gaps: int = 0
	for x: int in range(-100, 101, 2):
		for z: int in range(-100, 101, 2):
			var floors: Array[Vector3] = _floors(x + 0.13, z + 0.17)
			floors.assign(floors.filter(func(at: Vector3) -> bool: return at.y > Rooftops.KILL_TOP - 2.0))
			gaps += int(floors.is_empty())
			for at: Vector3 in floors:
				check(at.y > LOWEST_ROOF - 0.1, "a ledge below the roofs at %s" % at)
				check(absf(at.x) < EDGE.x and absf(at.z) < EDGE.y, "something to stand on outside at %s" % at)
	check(gaps > 1000, "looked into %d gaps" % gaps)


## Nothing above the kill zone under this place, with the room that a body needs around it.
func _is_open(at: Vector3) -> bool:
	for by: Vector2 in [Vector2.ZERO, Vector2(0.6, 0), Vector2(-0.6, 0), Vector2(0, 0.6), Vector2(0, -0.6)]:
		var floors: Array[Vector3] = _floors(at.x + by.x, at.z + by.y)
		if not floors.is_empty() and floors[0].y > Rooftops.KILL_TOP:
			return false
	return true


func test_the_fall_kills_everywhere() -> void:
	var fallen: Array[Array] = []
	var record: Callable = func(k: Character, v: Character, id: StringName, _h: bool) -> void: fallen.append([k, v, id])
	Game.kill_reported.connect(record)
	Game.start_match()
	var jumpers: Array[Character] = []
	for x: int in range(-64, 65, 8):
		for z: int in range(-48, 49, 8):
			# Between the roofs too, but not over one. A body needs some room around it.
			if _is_open(Vector3(x + 1.5, 0.0, z + 3.0)):
				jumpers.append(_live(Vector3(x + 1.5, 9.0, z + 3.0), jumpers.size() % 2))
	await _frames(seconds(2.0))
	Game.kill_reported.disconnect(record)
	check(jumpers.size() > 60, "%d jumpers" % jumpers.size())
	for c: Character in jumpers:
		check(not c.alive, "dead: %s" % c.global_position)
	check(fallen.size() == jumpers.size() and fallen.all(func(f: Array) -> bool: return f[0] == null and f[2] == &"world"), "by their own fault")
	check(Game.scores[0] == 0 and Game.scores[1] == 0, "nobody scores")


## The dead do not fall out of the world: over any edge, the body ends up lying on the street far below, with its camera above it.
func test_the_fallen_rest_on_the_street() -> void:
	Game.start_match()
	var fallen: Dictionary[String, Character] = {}
	for rim: String in RIMS:
		var out: Vector3 = RIMS[rim][1]
		var c: Character = _live(RIMS[rim][0], fallen.size() % 2)
		c.rotation.y = atan2(-out.x, -out.z)
		c.intent.yaw = c.rotation.y
		# Thrown clear of the buildings, so that a lower roof does not catch those who start high up.
		c.global_position = RIMS[rim][0] + out * 3.0 + Vector3.UP * 0.5
		if not _is_open(c.global_position):
			c.global_position = Vector3(-64.0 - fallen.size() * 1.5, 9.0, 0.0)
		fallen[rim] = c
	await _frames(seconds(4.5))
	for rim: String in fallen:
		var c: Character = fallen[rim]
		check(not c.alive and c.is_on_floor() and c.global_position.y > STREET - 0.05 and c.global_position.y < Rooftops.KILL_TOP,
				"%s: lies at %s" % [rim, c.global_position])
		check(c.get_eye_position().y > c.global_position.y + 0.3, "%s: the camera is above what it lies on" % rim)
	check(WeaponPickup.get_drops().is_empty(), "their guns are gone, not laid out on the street")
	# Who dies far down, shot in mid-air, leaves nothing down there either.
	var falling: Character = fallen.values()[0]
	check(not WeaponPickup.find_ground(falling, Vector3(-64.0, -12.0, 0.0)).is_finite(), "no ground for a gun below the drop")


## Wherever a fall can end there is something solid: nowhere a hole, and every roof drawn below holds a body.
func test_no_way_out_of_the_world() -> void:
	for x: int in range(int(-FALL_REACH.x), int(FALL_REACH.x) + 1, 5):
		for z: int in range(int(-FALL_REACH.y), int(FALL_REACH.y) + 1, 5):
			var floors: Array[Vector3] = _floors(x + 0.13, z + 0.17)
			check(not floors.is_empty() and floors.back().y > STREET - 0.05, "nothing under %d, %d" % [x, z])
	var faces: PackedVector3Array = (map.get_node("Map/Backdrop") as MeshInstance3D).mesh.get_faces()
	var roofs: int = 0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for i: int in range(0, faces.size(), 3):
		var a: Vector3 = faces[i]
		var at: Vector3 = (a + faces[i + 1] + faces[i + 2]) / 3.0
		var level: bool = is_equal_approx(a.y, faces[i + 1].y) and is_equal_approx(a.y, faces[i + 2].y)
		if level and at.y < Rooftops.KILL_TOP and absf(at.x) < FALL_REACH.x and absf(at.z) < FALL_REACH.y:
			roofs += 1
			var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.5,
					Layers.WORLD)
			check(not space.intersect_ray(query).is_empty(), "drawn but not solid at %s" % at)
	check(roofs > 20, "%d roofs and the street below" % roofs)


func test_a_throw_over_the_edge_is_a_kill() -> void:
	var hammer: WeaponDef = load("res://game/weapons/defs/hammer.tres") as WeaponDef
	var c: Character = spawn(Vector3(-26.0, 4.05, 27.8), 0, 180.0)
	c.weapons.take(hammer, 5, 0)
	step([c], seconds(hammer.draw_time) + 1)
	var enemy: Character = spawn(Vector3(-26.0, 4.05, 31.0), 1)
	Game.start_match()
	c.intent.pitch = -1.2 # At the ground: aimed at somebody this near it would be a lunge and a kill.
	c.intent.fire_pressed = true
	step([c], ceili(hammer.melee_hit_delay / DT) + 1)
	check(enemy.alive and enemy.knocked_by == c, "thrown, not yet dead")
	enemy.set_physics_process(true)
	await _frames(seconds(3.0))
	check(not enemy.alive and c.kills == 1 and Game.scores[0] == 1, "a kill for whoever swung it (enemy at %s)" % enemy.global_position)


func _make_bot(at: Vector3) -> BotBrain:
	var bot: Character = _live(at, 1)
	var brain: BotBrain = BotBrain.new()
	brain.difficulty = MatchConfig.Difficulty.HARD
	brain.seed_value = 3
	bot.add_child(brain)
	return brain


## Whatever a behaviour asks for, bots stop at the edge of a roof: sprinting, and with a jump in between.
func test_bots_stop_at_the_edge() -> void:
	check(KillZone.drop_level == Rooftops.KILL_TOP and KillZone.sea_level == -INF, "a drop, but no sea")
	Game.start_match()
	_fast(true)
	for rim: String in RIMS:
		for hop: bool in [false, true]:
			var out: Vector3 = RIMS[rim][1]
			var brain: BotBrain = _make_bot(RIMS[rim][0])
			await _frames(5)
			brain.set_physics_process(false)
			var bot: Character = brain.character
			var start: Vector3 = bot.global_position
			var farthest: float = 0.0
			for i: int in seconds(2.5):
				bot.intent.move_towards(brain.nav.keep_ashore(out))
				bot.intent.sprint = true
				bot.intent.jump = hop and i >= 12 and i < 16
				await get_tree().physics_frame
				farthest = maxf(farthest, (bot.global_position - start).dot(out))
			check(bot.alive and bot.global_position.y > LOWEST_ROOF - 0.1, "%s%s: %s" % [rim, " with a jump" if hop else "", bot.global_position])
			check(farthest > 1.0, "%s: goes up to it (%.1f m)" % [rim, farthest])
			bot.free()


## Their care does not save them from the hammer.
func test_bots_are_thrown_off() -> void:
	var hammer: WeaponDef = load("res://game/weapons/defs/hammer.tres") as WeaponDef
	var c: Character = spawn(Vector3(-26.0, 4.05, 27.8), 0, 180.0)
	c.weapons.take(hammer, 5, 0)
	step([c], seconds(hammer.draw_time) + 1)
	Game.start_match()
	var bot: Character = _make_bot(Vector3(-26.0, 4.05, 31.0)).character
	await _frames(2)
	bot.global_position = Vector3(-26.0, 4.05, 31.0)
	c.intent.pitch = -1.2 # At the ground: aimed at somebody this near it would be a lunge and a kill.
	c.intent.fire_pressed = true
	step([c], ceili(hammer.melee_hit_delay / DT) + 1)
	await _frames(seconds(3.0))
	check(not bot.alive and c.kills == 1 and Game.scores[0] == 1, "a kill for whoever swung it (bot at %s)" % bot.global_position)


## A player goes where they like: nothing turns them back.
func test_players_are_not_held_back() -> void:
	Game.start_match()
	for rim: String in RIMS:
		var out: Vector3 = RIMS[rim][1]
		var c: Character = spawn(RIMS[rim][0], 0, rad_to_deg(atan2(-out.x, -out.z)))
		c.intent.move = Vector2(0, 1)
		c.intent.sprint = true
		step([c], seconds(1.8))
		# From the high roof a sprint carries over to the home below it.
		check(c.global_position.y < RIMS[rim][0].y - 1.5, "%s: over the edge, not at %s" % [rim, c.global_position])
		c.free()


## A cover point must also hide a crouched head behind whatever covers it at waist height.
func test_cover_hides_a_crouched_player() -> void:
	var tuning: MovementTuning = load("res://game/tuning/movement.tres") as MovementTuning
	var covered: int = 0
	for node: Node3D in get_tree().get_nodes_in_group(&"cover_point"):
		var solid: Array[bool] = []
		for i: int in 16:
			var waist: Dictionary = _ray(node.global_position + Vector3.UP * 0.8, i, 1.5)
			solid.append(not waist.is_empty() and absf((waist.normal as Vector3).y) <= 0.5)
		for i: int in 16:
			if solid[i] and solid[(i + 1) % 16] and solid[(i + 15) % 16]:
				covered += 1
				check(not _ray(node.global_position + Vector3.UP * tuning.crouch_height, i, 2.1).is_empty(), "%s exposed in direction %d" % [node.name, i])
	check(covered > 150, "cover points have cover next to them (%d rays)" % covered)


func _ray(from: Vector3, direction: int, length: float) -> Dictionary:
	var to: Vector3 = from + Vector3.FORWARD.rotated(Vector3.UP, TAU * direction / 16.0) * length
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD))


## Characters are lit by the moon here, and by the evening sun again on the next map.
func test_light_is_put_back() -> void:
	var sun: Vector3 = ProjectSettings.get_setting("shader_globals/world_sun")["value"]
	check(Rooftops.LIGHT[&"world_sun"] != sun, "another light than the project's")
	map.free()
	for key: StringName in Rooftops.LIGHT:
		check(RenderingServer.global_shader_parameter_get(key) in [null, ProjectSettings.get_setting("shader_globals/%s" % key)["value"]], "%s is back" % key)
	map = null


func test_match_8v8() -> void:
	var sim: BotSim = BotSim.new()
	sim.base_seed = _seed
	add_child(sim)
	_fast(true)
	sim.start(8)
	await _frames(seconds(60.0))
	_fast(false)
	print("      " + sim.get_report().get_slice("\n", 0))
	check(Game.scores[0] > 0 and Game.scores[1] > 0, "both sides score: %s" % [Game.scores])
	# Bots look out for the edges (BotNav.keep_ashore): none fell in 30 minutes of six seeds. One is left to chance.
	check(sim.world_deaths <= 1, "%d of 16 fall in a minute" % sim.world_deaths)
	var worst: BotSim.Track = sim.get_worst_still()
	check(worst.worst_still_sec < 7.0, "nobody stands still for long: %.1f s at %s" % [worst.worst_still_sec, worst.worst_at])
	var world: BotWorld = sim.tracks[0].brain.world
	for lane: int in BotWorld.LANES:
		check(world.lane_of.count(lane) >= 15, "lane %d has %d points" % [lane, world.lane_of.count(lane)])
