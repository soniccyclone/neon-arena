extends SandboxTestBase
## One fall is one death: over the edge of a roof and into the sea, in a match and in the sandbox, however soon the player returns.
## The body keeps falling after death, and comes to rest at the bottom of the kill zone. If it is still inside the zone when it is put on a
## spawn, the zone may report it once more.

## Map -> where the player starts and the kind of death. They walk south (yaw 180), over the edge.
const EDGES: Dictionary[StringName, Array] = {
	&"rooftops": [Vector3(-26.0, 4.05, 30.0), &"world"],
	&"arena": [Vector3(16.0, 1.1, 34.5), &"sea"],
}
## While the body is on its way through the zone below the roofs, and once it lies on the street (after about 1.2 s).
const DELAYS: Array[float] = [0.0, 0.5, 1.0, 3.0]

var reports: Array[Array] = []


func setup() -> void:
	super()
	Game.kill_reported.connect(_note)


func _exit_tree() -> void:
	Game.kill_reported.disconnect(_note)
	_fast(false)


func _note(killer: Character, victim: Character, id: StringName, _headshot: bool) -> void:
	reports.append([killer, victim, id])


## Eight ticks to a frame, as when the game hangs behind.
func _fast(on: bool) -> void:
	Engine.time_scale = 8.0 if on else 1.0
	Engine.physics_ticks_per_second = 512 if on else 64
	Engine.max_physics_steps_per_frame = 32 if on else 8


## A real match without bots, with the usual wait for the respawn.
func test_one_death_in_a_match() -> void:
	Game.config.map = &"rooftops"
	Game.config.bot_count = 0
	var session: MatchSession = MatchSession.new()
	session.warmup_sec = 0.0
	add_child(session)
	await _ticks(3)
	var feed: KillFeed = KillFeed.new()
	add_child(feed)
	session.controller.spectate = true
	var player: Character = session.player
	var splashes: Array[Vector3] = []
	player.splashed.connect(func(at: Vector3) -> void: splashes.append(at))
	player.respawn(Transform3D(Basis(Vector3.UP, PI), EDGES[&"rooftops"][0]))
	_fast(true)
	await _walk_off(player)
	check(not player.alive and reports == [[null, player, &"world"]], "its own fault: %s" % [reports])
	check(feed._rows.size() == 1 and not feed._rows[0].sea, "one line in the feed, without waves")
	await _ticks(seconds(Game.config.respawn_delay_sec) - 8)
	check(not player.alive and player.is_on_floor() and absf(player.global_position.y + 46.0) < 0.1, "on the street: %s" % player.global_position)
	check(KillZone.sea_level == -INF and not player.in_sea and splashes.is_empty(), "no water under a street")
	await _ticks(16)
	check(player.alive, "back after %s s" % Game.config.respawn_delay_sec)
	var on_spawn: bool = get_tree().get_nodes_in_group("spawn_team%d" % player.team).any(
			func(spot: Node3D) -> bool: return _flat(spot.global_position, player.global_position) < 0.3)
	check(on_spawn, "on a spawn: %s" % player.global_position)
	await _ticks(seconds(2.0))
	check(player.alive and player.is_on_floor() and player.deaths == 1 and reports.size() == 1, "and stays alive: %d deaths" % player.deaths)
	check(Game.scores == [0, 0], "nobody scores: %s" % [Game.scores])
	session.free()


func test_one_death_however_soon_the_respawn() -> void:
	for map: StringName in EDGES:
		for delay: float in DELAYS:
			var player: Character = await _open_edge(map, delay)
			await _walk_off(player)
			await _ticks(seconds(delay + 2.0))
			check(reports == [[null, player, EDGES[map][1]]], "%s, back after %s s: %s" % [map, delay, reports])
			check(player.alive and player.deaths == 1 and player.is_on_floor(), "%s, %s s: alive after one death, not %d" % [map, delay, player.deaths])
	await _close()


## Shot over the edge: it is the body that falls into the zone, and out of it with the respawn.
func test_a_falling_body_does_not_die_again() -> void:
	for map: StringName in EDGES:
		for delay: float in [0.5, 1.0, 1.5]:
			var player: Character = await _open_edge(map, delay)
			await _walk_off(player, -1.0)
			player.kill()
			await _ticks(seconds(delay + 2.0))
			check(reports.size() == 1 and player.alive and player.deaths == 1, "%s, back after %s s: %s" % [map, delay, reports])
	await _close()


## The pit of the test map has a floor of its own, below the kill zone.
func test_the_pit_of_the_test_map_has_a_floor() -> void:
	var tools: SandboxTools = await _open({"map": "sandbox", "player": {"at": [24, 0.5, -54]}, "world": {"respawn_delay_sec": 30}})
	app.session.controller.spectate = true
	await _ticks(seconds(3.0))
	var player: Character = tools.player
	check(not player.alive and player.is_on_floor() and player.global_position.y > -SandboxMap.DEPTH, "lies in the pit at %s" % player.global_position)
	await _close()


func _open_edge(map: StringName, delay: float) -> Character:
	var at: Vector3 = EDGES[map][0]
	var tools: SandboxTools = await _open({"map": String(map), "player": {"at": [at.x, at.y, at.z], "yaw": 180},
			"world": {"respawn": "spawn_t0_01", "respawn_delay_sec": delay}})
	await _ticks(10)
	app.session.controller.spectate = true
	reports.clear()
	return tools.player


## Forward until dead, or until falling this fast.
func _walk_off(c: Character, fall_speed: float = -INF) -> void:
	for i: int in seconds(4.0):
		c.intent.move = Vector2(0, 1)
		await get_tree().physics_frame
		if not c.alive or c.velocity.y < fall_speed:
			break
	c.intent.move = Vector2.ZERO
