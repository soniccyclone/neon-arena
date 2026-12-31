extends SceneTree
## Research for ticket #79: is a map of convex blocks solid where today's is? Rays straight down on a grid find every surface with room for a crouched body above it, one below the other; and shots
## from the places of a real match say whether a bullet meets the same thing.
##   godot --headless --path . -s tools/blocks_ground.gd -- [--grid=0.21] [--shots=40000]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	var world: GDScript = load("res://tools/blocks_world.gd")
	for map: String in world.MAPS:
		var kept: Array = []
		var states: Array = FileAccess.open(world.FOLDER + map + "_states.dat", FileAccess.READ).get_var()
		for kind: String in ["mesh", "blocks", "rounded, one by one"]:
			var branch: Node3D = Node3D.new()
			root.add_child(branch)
			world.build(branch, map, kind)
			for i: int in 3:
				await physics_frame
			var got: Array = [_floors(args.get("grid", "0.21").to_float()), _shots(states, args.get("shots", "40000").to_int())]
			branch.free()
			await physics_frame
			if kind == "mesh":
				kept = got
				continue
			var tops: int = 0
			var other: int = 0
			var worst: float = 0.0
			var where: PackedStringArray = []
			for key: Vector2 in kept[0]:
				var a: PackedFloat64Array = kept[0][key]
				var b: PackedFloat64Array = got[0][key]
				tops += a.size()
				if a.size() != b.size():
					other += 1
					if where.size() < 6:
						where.append("%s: %s, now %s" % [key, a, b])
					continue
				for i: int in a.size():
					worst = maxf(worst, absf(a[i] - b[i]))
			print("%s, %s: %d columns, %d surfaces; other surfaces in %d columns, else at most %.5f m apart %s" % [map, kind, kept[0].size(), tops, other, worst, where])
			var off: int = 0
			var far: float = 0.0
			for i: int in kept[1].size():
				var apart: float = absf(kept[1][i] - got[1][i])
				off += int(apart > 0.01)
				if apart > 0.01:
					print("    shot %d: %.3f, now %.3f" % [i, kept[1][i], got[1][i]])
				far = maxf(far, apart)
			print("    shots: %d of %d meet something more than 1 cm nearer or farther, at most %.3f m" % [off, kept[1].size(), far])
	quit()


func _floors(grid: float) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	ray.hit_back_faces = false
	var columns: Dictionary = {}
	for x: int in range(int(-60.0 / grid), int(60.0 / grid)):
		for z: int in range(int(-60.0 / grid), int(60.0 / grid)):
			var at: Vector2 = Vector2(x * grid + 0.0137, z * grid + 0.0071)
			var tops: PackedFloat64Array = []
			var above: float = INF
			ray.from = Vector3(at.x, 60.0, at.y)
			ray.to = Vector3(at.x, -60.0, at.y)
			for i: int in 24:
				var hit: Dictionary = space.intersect_ray(ray)
				if hit.is_empty():
					break
				if hit.normal.y > 0.1:
					# Two tops within a millimetre are one: where pieces meet, or lie on each other.
					# What lies closer than a crouched body below another top is inside something, or nothing to stand on.
					if above - hit.position.y > 1.24:
						tops.append(hit.position.y)
					above = hit.position.y
				ray.from.y = hit.position.y - 0.002
			columns[at] = tops
	return columns


func _shots(states: Array, count: int) -> PackedFloat64Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 79
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var far: PackedFloat64Array = []
	for i: int in count:
		var from: Vector3 = states[rng.randi() % states.size()][0] + Vector3.UP * 1.62
		var way: float = rng.randf() * TAU
		var to: Vector3 = from + Vector3(cos(way), rng.randf_range(-0.4, 0.4), sin(way)).normalized() * 100.0
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
		far.append(100.0 if hit.is_empty() else from.distance_to(hit.position))
	return far
