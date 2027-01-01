extends TestBase
## The open edges of the arena: thrown into the sea, walking off, what is left afterwards, and bots near the water.

const HAMMER: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
## Name -> where the victim stands, and the way to the water.
const EDGES: Dictionary[String, Array] = {
	"pier": [Vector3(-2.2, 1.0, 37.0), Vector3.LEFT],
	"pier head": [Vector3(0.6, 1.0, 45.2), Vector3.BACK],
	"quay": [Vector3(16, 1.0, 35.0), Vector3.BACK],
	"cliff path": [Vector3(-7, 2.8, -36.6), Vector3.FORWARD],
	"yard": [Vector3(-52.2, 1.0, 10), Vector3.LEFT],
}

var reports: Array[Array] = []


func setup() -> void:
	Game.config = MatchConfig.new()
	Game.config.time_limit_sec = 0.0
	Game.reset_match()
	level = (load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(level)
	await BotSim.wait_for_navigation(get_tree())
	Game.start_match()
	Game.kill_reported.connect(_note)


func _exit_tree() -> void:
	Game.kill_reported.disconnect(_note)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 64
	Engine.max_physics_steps_per_frame = 8


func _note(killer: Character, victim: Character, id: StringName, _headshot: bool) -> void:
	reports.append([killer, victim, id])


func _ticks(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _fast() -> void:
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 512
	Engine.max_physics_steps_per_frame = 32


func _until_dead(c: Character) -> void:
	for i: int in seconds(4.0):
		await get_tree().physics_frame
		if not c.alive:
			return


func test_thrown_in_by_the_hammer() -> void:
	for edge: String in EDGES:
		reports.clear()
		var at: Vector3 = EDGES[edge][0]
		var out: Vector3 = EDGES[edge][1]
		var from: Vector3 = at - out * 3.4
		if edge == "pier head":
			from = at - out * 3.0
		var enemy: Character = spawn(at + Vector3.UP * 0.1, 1)
		var c: Character = spawn(from + Vector3.UP * 0.1, 0, rad_to_deg(atan2(-out.x, -out.z)))
		c.weapons.take(HAMMER, 5, 0)
		step([c], seconds(HAMMER.draw_time) + 1)
		var score: int = Game.scores[0]
		enemy.set_physics_process(true)
		c.set_physics_process(true)
		c.intent.pitch = -1.2 # At the ground: aimed at somebody this near it would be a lunge and a kill.
		c.intent.fire_pressed = true
		await _until_dead(enemy)
		check(reports.size() == 1 and reports[0] == [c, enemy, &"hammer"], "%s: %s" % [edge, reports])
		check(enemy.in_sea and c.kills == 1 and Game.scores[0] == score + 1 and enemy.deaths == 1, "%s: a kill in the water" % edge)
		c.free()
		enemy.free()


func test_walking_off_is_a_suicide() -> void:
	var c: Character = spawn(Vector3(16, 1.1, 34.5), 0, 180.0)
	var splashes: Array[Vector3] = []
	var sounds: Array[AudioStream] = []
	var hear: Callable = func(stream: AudioStream, _at: Vector3, _positional: bool) -> void: sounds.append(stream)
	c.splashed.connect(func(at: Vector3) -> void: splashes.append(at))
	Fx.sounds.requested.connect(hear)
	var feed: KillFeed = KillFeed.new()
	add_child(feed)
	c.set_physics_process(true)
	c.intent.move = Vector2(0, 1)
	await _until_dead(c)
	Fx.sounds.requested.disconnect(hear)
	check(reports == [[null, c, &"sea"]], "nobody gets it: %s" % [reports])
	check(c.deaths == 1 and c.kills == 0 and Game.scores == [0, 0], "a death on the scoreboard and nothing else")
	check(feed._rows.size() == 1 and feed._rows[0].sea and feed._rows[0].killer == "" and feed._rows[0].victim == c.display_name, "marked in the feed")
	check(splashes.size() == 1 and splashes[0].y == 0.0 and sounds.count(SoundBank.SPLASH) == 1, "one splash: %s" % [splashes])
	check(WeaponPickup.get_drops().is_empty(), "the guns are gone")
	for i: int in seconds(3.0):
		await get_tree().physics_frame
		check(c.global_position.y > -0.35, "the body does not sink away: %.2f" % c.global_position.y) if i % 16 == 0 else null
	check_near(c.global_position.y, 0.1, 0.1, "it floats")
	# The way back must not count as falling in again.
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(42.5, 1.1, 7)))
	await _ticks(20)
	check(c.alive and not c.in_sea and c.deaths == 1, "alive after the respawn")


## A throw wears off once the victim has found its feet again.
func test_walking_off_long_after_a_throw() -> void:
	var by: Character = spawn(Vector3(10, 1.1, 28))
	var c: Character = spawn(Vector3(16, 1.1, 30), 1, 180.0)
	c.apply_knockback(Vector3(0, 4, 0), by, &"hammer")
	c.set_physics_process(true)
	await _ticks(seconds(0.5 + c.tuning.knockback_recover_sec))
	c.intent.move = Vector2(0, 1)
	await _until_dead(c)
	check(reports == [[null, c, &"sea"]], "its own fault: %s" % [reports])


## There is nothing to see under the water, so the camera of the dead never gets there, from however high the body comes down.
func test_the_camera_stays_above_the_water() -> void:
	for height: float in [3.0, 10.0, 25.0]:
		var c: Character = spawn(Vector3(150, height, 150))
		c.set_physics_process(true)
		c.kill()
		var lowest: float = INF
		for i: int in seconds(4.0):
			await get_tree().physics_frame
			lowest = minf(lowest, c.get_eye_position().y)
		check(c.in_sea and lowest > 0.05, "from %s m: the eye gets down to %.2f" % [height, lowest])
		check_near(c.global_position.y, 0.1, 0.1, "from %s m: and floats" % height)
		c.free()


## The third-person camera hangs behind the eye, and looking up it would swing below the surface.
func test_the_third_person_camera_stays_above_the_water() -> void:
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	var c: Character = spawn(Vector3(150, 2, 150))
	c.add_child(rig)
	rig.set_third_person(true)
	rig.set_view(Vector2(0.0, 1.2))
	c.pitch = 1.2
	c.set_physics_process(true)
	c.kill()
	var lowest: float = INF
	for i: int in seconds(2.0):
		await get_tree().physics_frame
		await get_tree().process_frame
		lowest = minf(lowest, rig.camera.global_position.y)
	check(c.in_sea and lowest > 0.1, "the camera gets down to %.2f" % lowest)
	c.free()


## Dropped from above all along the shore, 0.5 to 4 m out: into the water, or onto something drawn that is well above it.
func test_nothing_to_stand_on_in_the_water() -> void:
	var c: Character = spawn(Vector3(0, 30, 0))
	var wet: int = 0
	for i: int in 240:
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 240.0)
		var rim: Vector3 = _find_rim(way)
		for out: float in [0.9, 1.6, 2.5, 4.0]:
			c.respawn(Transform3D(Basis.IDENTITY, Vector3(rim.x, 7.0, rim.z) + way * out))
			for tick: int in seconds(2.0):
				step([c], 1)
				if c.in_sea or c.is_on_floor():
					break
			wet += int(c.in_sea)
			check(c.in_sea or c.global_position.y > 0.9, "stands in the water at %s" % c.global_position)
	check(wet > 850, "%d of 960 in the sea" % wet)


func _find_rim(way: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var at: float = 75.0
	while at > 30.0:
		var from: Vector3 = way * at + Vector3.UP * 30.0
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 40.0, Layers.WORLD))
		if not hit.is_empty() and hit.position.y > 0.9:
			break
		at -= 0.1
	return way * at


## Restarting on the same map: the new one arrives before the old one is gone.
func test_the_sea_outlives_a_change_of_maps() -> void:
	var next: Node3D = (load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(next)
	level.free()
	level = next
	check(KillZone.sea_level == 0.0, "still there: %s" % KillZone.sea_level)
	level.free()
	level = null
	check(KillZone.sea_level == -INF, "gone with the map")


## The boats in the berth are part of the map: a jump from the pier gets onto them.
func test_the_boats_carry_a_player() -> void:
	for boat: Vector3 in [Vector3(-6.5, 3, 40.0), Vector3(7.0, 3, 42.0)]:
		var c: Character = spawn(boat)
		step([c], seconds(1.0))
		check(c.is_on_floor() and c.global_position.y > 0.8, "on deck: %s" % c.global_position)
		c.free()


func _make_bot(at: Vector3, seed_value: int) -> BotBrain:
	var bot: Character = spawn(at, 1)
	var brain: BotBrain = BotBrain.new()
	brain.difficulty = MatchConfig.Difficulty.HARD
	brain.seed_value = seed_value
	bot.add_child(brain)
	bot.set_physics_process(true)
	return brain


## Whatever a behaviour asks for, bots stop at the water: walking, sprinting and with a jump in between.
func test_bots_stop_at_the_edge() -> void:
	_fast()
	for edge: String in EDGES:
		for hop: bool in [false, true]:
			var out: Vector3 = EDGES[edge][1]
			var brain: BotBrain = _make_bot(EDGES[edge][0] - out * (3.0 if hop else 2.5) + Vector3.UP * 0.1, 3)
			await _ticks(5)
			brain.set_physics_process(false)
			var bot: Character = brain.character
			for i: int in seconds(2.5):
				bot.intent.move_towards(brain.nav.keep_ashore(out))
				bot.intent.sprint = true
				bot.intent.jump = hop and i >= 12 and i < 16
				await get_tree().physics_frame
			check(bot.alive and bot.global_position.y > 0.9, "%s%s: %s" % [edge, " with a jump" if hop else "", bot.global_position])
			bot.free()


## A throw that ends on a boat leaves a bot off the navmesh with water all round: it jumps back.
func test_bots_get_off_the_boats() -> void:
	_fast()
	for boat: Vector3 in [Vector3(-6.5, 1.4, 40.0), Vector3(7.0, 1.3, 41.0)]:
		for bot_seed: int in range(1, 5):
			var brain: BotBrain = _make_bot(boat, bot_seed)
			var bot: Character = brain.character
			var back: bool = false
			for i: int in seconds(12.0):
				await get_tree().physics_frame
				var p: Vector3 = bot.global_position
				back = back or (bot.alive and bot.is_on_floor() and (absf(p.x) < 3.2 or p.z < 35.5))
				if back or not bot.alive:
					break
			check(back, "seed %d from %s: back on land, not at %s" % [bot_seed, boat, bot.global_position])
			bot.free()
