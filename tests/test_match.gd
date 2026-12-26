extends TestBase


func test_kill_is_reported_and_scored() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var b: Character = spawn(Vector3(0, 0, 4), 1)
	Game.start_match()
	var reports: Array[Array] = []
	var on_kill: Callable = func(k: Character, v: Character, w: StringName, h: bool) -> void: reports.append([k, v, w, h])
	Game.kill_reported.connect(on_kill)
	b.take_damage(60.0, a, &"smg")
	b.take_damage(60.0, a, &"smg", true)
	b.take_damage(60.0, a, &"smg")
	Game.kill_reported.disconnect(on_kill)
	check(reports == [[a, b, &"smg", true]], "exactly one report with the right details")
	check(Game.scores == [1, 0], "team score")
	check(a.kills == 1 and b.deaths == 1, "personal stats")
	check(not b.alive and b.health == 0.0, "victim is dead")
	check(b.collision_layer == 0, "corpses do not block")


func test_corpse_ignores_shots_and_respawn_restores() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var b: Character = spawn(Vector3(0, 0, 4), 1)
	b.weapons.current.magazine = 1
	b.kill(a, &"smg")
	step([b], 60)
	var shot: ShotResult = Hitscan.shoot(a, a.get_eye_position(), (Vector3(0, 0.75, 4) - a.get_eye_position()).normalized(), 50.0)
	check(shot.victim == null, "bullets pass a corpse")
	b.respawn(Transform3D(Basis(Vector3.UP, 1.0), Vector3(3, 0, 3)), 0.5)
	check(b.alive and b.health == 100.0, "alive with full health")
	check_near(b.yaw, 1.0, 0.001, "faces the spawn direction")
	check(b.weapons.current.magazine == b.weapons.current.def.magazine_size, "fresh ammo")
	check(b.take_damage(10.0, a, &"smg") == 0.0, "spawn protection")
	step([b], seconds(0.6))
	check(b.take_damage(10.0, a, &"smg") == 10.0, "protection ends")


func test_world_kill_gives_no_score() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	Game.start_match()
	a.kill()
	check(Game.scores == [0, 0] and a.deaths == 1 and a.kills == 0, "death counted, nobody scores")


func test_kill_limit_ends_match() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 1)
	var b: Character = spawn(Vector3(0, 0, 4), 0)
	Game.config.kill_limit = 2
	Game.start_match()
	var winners: Array[int] = []
	var on_end: Callable = func(team: int) -> void: winners.append(team)
	Game.match_ended.connect(on_end)
	for i: int in 3:
		b.kill(a, &"pistol")
		b.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 4)))
	Game.match_ended.disconnect(on_end)
	check(winners == [1], "ends once, amber wins")
	check(Game.scores == [0, 2], "kills after the end do not score")


func test_time_limit_ends_match() -> void:
	Game.config.time_limit_sec = 1.0
	Game.start_match()
	for i: int in seconds(0.9):
		Game._physics_process(DT)
	check(Game.state == Game.MatchState.PLAYING, "still playing")
	for i: int in seconds(0.2):
		Game._physics_process(DT)
	check(Game.state == Game.MatchState.ENDED and Game.get_leading_team() == -1, "time up, draw")


func test_registry_and_spawn_points() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	check(Game.characters == [a], "registered")
	var used: Array[Vector3] = []
	for i: int in 5:
		var at: Transform3D = SpawnPoints.pick(get_tree(), 1)
		check(not used.has(at.origin), "spawn %d is free" % i)
		used.append(at.origin)
		spawn(at.origin, 1)
	a.free()
	check(Game.characters.size() == 5, "unregistered when freed")


func test_kill_zone() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var zone: KillZone = KillZone.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	zone.add_child(shape)
	zone.position = Vector3(0, 0.5, 12)
	add_child(zone)
	for i: int in 5:
		await get_tree().physics_frame
	check(not a.alive, "entering a kill zone is fatal")


func test_navigation_is_baked() -> void:
	var region: NavigationRegion3D = level.get_node("Geometry") as NavigationRegion3D
	check(region.navigation_mesh.get_polygon_count() > 10, "navmesh has polygons")
	var map: RID = region.get_navigation_map()
	var path: PackedVector3Array = []
	for i: int in 200: # The map syncs on worker threads.
		await get_tree().physics_frame
		path = NavigationServer3D.map_get_path(map, Vector3(0, 0, 17), Vector3(-14, 1.5, -15), true)
		if path.size() > 1:
			break
	check(path.size() > 1 and path[-1].distance_to(Vector3(-14, 1.5, -15)) < 1.0, "path climbs to the platform")
