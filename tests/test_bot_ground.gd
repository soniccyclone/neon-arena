extends TestBase
## The chart of the ground for bots (`BotGround`) against the engine's own answers, on both maps: where it says yes, a ray down and the navmesh say yes too.

const MAPS: Array[String] = ["res://game/maps/arena/arena.tscn", "res://game/maps/rooftops/rooftops.tscn"]
const PLACES: int = 60000


func setup() -> void:
	Game.config = MatchConfig.new()
	Game.reset_match()


func test_the_chart_is_never_wrong() -> void:
	for map: String in MAPS:
		var scene: Node3D = (load(map) as PackedScene).instantiate() as Node3D
		add_child(scene)
		await BotSim.wait_for_navigation(get_tree())
		var region: NavigationRegion3D = scene.find_children("*", "NavigationRegion3D", true, false)[0] as NavigationRegion3D
		var ground: BotGround = BotGround.new()
		ground.survey(region)
		check(ground.is_ready(true), "a chart of " + map)
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 71
		var corners: PackedVector3Array = region.navigation_mesh.get_vertices()
		var known: int = 0
		var wrong_floor: int = 0
		var wrong_mesh: int = 0
		for i: int in PLACES:
			# Near a corner of the mesh, where edges and steps are, up to a jump above it.
			var place: Vector3 = region.global_transform * corners[rng.randi() % corners.size()] \
					+ Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-0.3, 1.2), rng.randf_range(-3.0, 3.0))
			var lowest: float = maxf(place.y - rng.randf_range(0.5, 2.0), KillZone.drop_level)
			if ground.is_floor_below(place, lowest):
				known += 1
				var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(place + Vector3.UP, place + Vector3.DOWN * 40.0, Layers.WORLD))
				wrong_floor += int(hit.is_empty() or hit.position.y <= lowest)
			if ground.is_on_mesh(place, 0.29):
				var on_mesh: Vector3 = NavigationServer3D.map_get_closest_point(region.get_navigation_map(), place)
				wrong_mesh += int(absf(on_mesh.y - place.y) >= 0.9 or Vector2(on_mesh.x - place.x, on_mesh.z - place.z).length_squared() >= 0.09)
		check(known > PLACES / 10, "it knows many places of %s: %d of %d" % [map, known, PLACES])
		check(wrong_floor == 0, "a ray finds the floor wherever it says so on %s, but for %d" % [map, wrong_floor])
		check(wrong_mesh == 0, "and the navmesh, but for %d" % wrong_mesh)
		scene.free()
		await get_tree().physics_frame
