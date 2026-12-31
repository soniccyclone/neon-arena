extends SceneTree
## A crowd of bodies that do anything at all, for as long as asked: looks for whoever ends up inside the map, below it, or stuck, with the engine's mover
## and with the one in C++ (`PerfSwitches.native_mover`).
##   godot --headless --path . -s tools/mover_soak.gd -- [--seconds=600] [--bodies=24] [--seed=1]
## Runs, sprints, hops, rolls, slides and crouches at random, and hammer throws at the highest speed there is, every few seconds. Two teams, so bodies meet
## bodies and stand on heads. After every tick each hull, 5 mm smaller all round, is tried against the map: nothing may be in it. A mesh has no inside, so
## whoever got through a wall is found by the line from where they were to where they are: that may cross no wall either.

const DT: float = 1.0 / 64.0
const SHRINK: float = 0.005
const MAPS: Dictionary[String, String] = {"arena": "res://game/maps/arena/arena.tscn", "rooftops": "res://game/maps/rooftops/rooftops.tscn"}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	var switches: GDScript = load("res://game/perf/perf_switches.gd")
	for map: String in MAPS:
		for on: bool in [false, true]:
			switches.turn("native_mover", on)
			await _soak(map, on, args)
	quit()


func _soak(map: String, on: bool, args: Dictionary) -> void:
	var scene: Node = (load(MAPS[map]) as PackedScene).instantiate()
	root.add_child(scene)
	for i: int in 4:
		await physics_frame
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = args.get("seed", "1").to_int()
	var places: Array[Node] = []
	for group: String in ["spawn_team0", "spawn_team1", "cover_point"]:
		places.append_array(get_nodes_in_group(group))
	var crowd: Array[Node] = []
	for i: int in args.get("bodies", "24").to_int():
		var c: Node = (load("res://game/character/character.tscn") as PackedScene).instantiate()
		c.team = i % 2
		scene.add_child(c)
		c.set_physics_process(false)
		c.respawn((places[rng.randi() % places.size()] as Node3D).global_transform)
		crowd.append(c)
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var hull: CylinderShape3D = CylinderShape3D.new()
	hull.margin = 0.0
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = hull
	query.collision_mask = 1
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	var inside: int = 0
	var inside_long: int = 0
	var worst: int = 0
	var through: int = 0
	var fell: int = 0
	var fastest: float = 0.0
	var odd: int = 0
	var heads: int = 0
	var in_for: Dictionary = {}
	var ticks: int = int(args.get("seconds", "600").to_float() * 64.0)
	for tick: int in ticks:
		for c: Node in crowd:
			var intent: Object = c.intent
			if rng.randf() < 0.05:
				intent.move = Vector2(rng.randi_range(-1, 1), rng.randi_range(-1, 1) if rng.randf() < 0.3 else 1)
				intent.sprint = rng.randf() < 0.85
			intent.yaw = wrapf(intent.yaw + rng.randf_range(-0.12, 0.12), -PI, PI)
			if rng.randf() < 0.04:
				intent.crouch = not intent.crouch
			intent.jump = rng.randf() < 0.06
			intent.dodge = rng.randf() < 0.02
			if rng.randf() < 0.004:
				var way: float = rng.randf() * TAU
				c.apply_knockback(Vector3(cos(way) * 20.0, rng.randf_range(0.0, 9.0), sin(way) * 20.0))
				intent.dodge = rng.randf() < 0.5
				intent.jump = rng.randf() < 0.5
			var before: Vector3 = c.global_position
			var height: float = c.get_hull_height()
			c._physics_process(DT)
			var at: Vector3 = c.global_position
			fastest = maxf(fastest, before.distance_to(at) * 64.0)
			if not at.is_finite() or not c.velocity.is_finite():
				odd += 1
				c.respawn((places[rng.randi() % places.size()] as Node3D).global_transform)
				continue
			hull.radius = c.tuning.hull_radius - SHRINK
			hull.height = c.get_hull_height() - SHRINK * 2.0
			query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * c.get_hull_height() * 0.5)
			if not space.intersect_shape(query, 1).is_empty():
				inside += 1
				in_for[c] = in_for.get(c, 0) + 1
				worst = maxi(worst, in_for[c])
				inside_long += int(in_for[c] == 16)
			else:
				in_for[c] = 0
			# From the middle of the hull to the middle: a step up or down cannot take that through anything, a wall can.
			var middle: float = minf(height, c.get_hull_height()) * 0.5
			ray.from = before + Vector3.UP * middle
			ray.to = at + Vector3.UP * middle
			if before.distance_squared_to(at) > 1e-6 and not space.intersect_ray(ray).is_empty():
				through += 1
			for other: Node in crowd:
				heads += int(other.team != c.team and c.is_on_floor() and absf(at.y - other.global_position.y - other.get_hull_height()) < 0.02
						and Vector2(at.x - other.global_position.x, at.z - other.global_position.z).length() < 0.7)
			if at.y < -40.0 or c.stamina.exhausted:
				# Over the edge of the map, or into the sea, which is allowed; somewhere else again.
				fell += int(at.y < -40.0)
				c.stamina.reset()
				if at.y < -40.0:
					c.respawn((places[rng.randi() % places.size()] as Node3D).global_transform)
		if tick % 8 == 0:
			await physics_frame # Now and then, for the world to take in where everybody is. move_and_slide goes by the time of the frame it is called in.
	print("%s, %s mover: %d bodies, %d s. In the map: %d ticks of %d, longest %d in a row, over 1/4 s %d times. Through a wall: %d. No number: %d. Off the map: %d. On a head: %d ticks. Fastest %.1f m/s" % [
			map, "own" if on else "engine", crowd.size(), ticks / 64, inside, ticks * crowd.size(), worst, inside_long, through, odd, fell, heads, fastest])
	scene.free()
	await process_frame
