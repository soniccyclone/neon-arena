extends SceneTree
## What a sum and a question to the engine cost in script and in C++ (native/src/neon_bench.cpp):
##   godot --headless --path . -s tools/native_bench.gd
## `godot` loads the debug library and runs scripts with their checks: what players have is faster in both, see "The C++ part" in
## docs/ARCHITECTURE.md. Every row is the best of five rounds, because the others also hold what else the machine did.

const TURNS: int = 100000
const CALLS: int = 100000
const ROUNDS: int = 5
const DELTA: float = 1.0 / 64.0

var _fast: Object


static func make_velocities() -> PackedVector3Array:
	var velocities: PackedVector3Array = []
	for i: int in 16:
		velocities.append(Vector3(i * 0.5 - 4.0, 0.0, 3.0 - i * 0.25))
	return velocities


## The same as `NeonBench::drive`.
static func drive(velocities: PackedVector3Array, turns: int, delta: float) -> PackedVector3Array:
	velocities = velocities.duplicate()
	var count: int = velocities.size()
	for turn: int in turns:
		var wish: Vector3 = Vector3(0.6, 0.0, 0.8) if turn & 64 else Vector3(-0.8, 0.0, 0.6)
		for i: int in count:
			var v: Vector3 = velocities[i]
			var speed: float = v.length()
			if speed > 0.001:
				var drop: float = maxf(speed, 2.0) * 5.0 * delta
				v *= maxf(speed - drop, 0.0) / speed
			var missing: float = 7.0 + i * 0.1 - v.dot(wish)
			if missing > 0.0:
				v += wish * minf(60.0 * delta, missing)
			velocities[i] = v.limit_length(6.5)
	return velocities


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	print("C++ part: %s   engine: %s" % [Native.describe(), "debug" if OS.is_debug_build() else "release"])
	_fast = Native.make(&"NeonBench")
	_drive()
	await _engine()
	quit()


func _drive() -> void:
	var start: PackedVector3Array = make_velocities()
	print("\n16 characters, friction + acceleration + limit, %d turns" % TURNS)
	var result: Array[PackedVector3Array] = [[], []]
	var script: float = _best(func() -> void: result[0] = drive(start, TURNS, DELTA))
	_row("script", script, TURNS, "a turn of 16")
	if _fast == null:
		return
	var native: float = _best(func() -> void: result[1] = _fast.drive(start, TURNS, DELTA))
	_row("C++", native, TURNS, "a turn of 16")
	print("  %.0f times as fast, results %s" % [script / native, "the same to the last bit" if result[0] == result[1] else "DIFFER"])


func _engine() -> void:
	var level: Node3D = (load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate()
	root.add_child(level)
	var body: CharacterBody3D = CharacterBody3D.new()
	var hull: CollisionShape3D = CollisionShape3D.new()
	var cylinder: CylinderShape3D = CylinderShape3D.new()
	cylinder.radius = 0.4
	cylinder.height = 1.8
	hull.shape = cylinder
	hull.position.y = 0.9
	body.add_child(hull)
	root.add_child(body)
	var ray: RayCast3D = RayCast3D.new()
	ray.enabled = false
	root.add_child(ray)
	var spawn: Node3D = get_nodes_in_group(&"spawn_team0")[0]
	body.global_position = spawn.global_position + Vector3.UP * 0.05
	ray.global_position = spawn.global_position + Vector3.UP * 1.6
	ray.target_position = Vector3(0.0, -3.0, -1.0)
	for i: int in 3:
		await physics_frame

	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray.global_position, ray.global_position + ray.target_position)
	query.exclude = [body.get_rid()]
	var motion: PhysicsTestMotionParameters3D = PhysicsTestMotionParameters3D.new()
	motion.from = body.global_transform
	motion.motion = Vector3(0.1, -0.02, 0.0)
	var result: PhysicsTestMotionResult3D = PhysicsTestMotionResult3D.new()
	var rid: RID = body.get_rid()

	print("\nOne call, %d in a row" % CALLS)
	var empty: float = _best(func() -> void:
		for i: int in CALLS:
			pass)
	_row("script: loop alone", empty, CALLS)
	_row("script: a function of its own", _best(func() -> void:
		for i: int in CALLS:
			_nothing(i)) - empty, CALLS)
	if _fast != null:
		_row("script -> C++, method of an object", _best(func() -> void:
			for i: int in CALLS:
				_fast.nothing(i)) - empty, CALLS)
		_row("script -> C++, static by name", _best(func() -> void:
			for i: int in CALLS:
				ClassDB.class_call_static(&"NeonBench", &"nothing_static", i)) - empty, CALLS)
		# Only a script made at run time may name the class. The compiler then knows the method and calls it directly.
		var typed: GDScript = GDScript.new()
		typed.source_code = "extends RefCounted\nfunc run(fast: NeonBench, calls: int) -> void:\n\tfor i: int in calls:\n\t\tfast.nothing(i)\n"
		typed.reload()
		var caller: RefCounted = typed.new()
		_row("script -> C++, typed", _best(func() -> void: caller.run(_fast, CALLS)) - empty, CALLS)
	_row("script -> engine, Node3D.position", _best(func() -> void:
		for i: int in CALLS:
			body.get_position()) - empty, CALLS)
	if _fast != null:
		_row("C++ -> engine, Node3D.position", _best(func() -> void: _fast.positions(body, CALLS)), CALLS)
	var asks: Dictionary[String, Array] = {
		"intersect_ray": [func() -> void:
			for i: int in CALLS:
				space.intersect_ray(query), func() -> int: return _fast.rays(space, query, CALLS)],
		"RayCast3D.force_raycast_update": [func() -> void:
			for i: int in CALLS:
				ray.force_raycast_update()
				ray.is_colliding(), func() -> int: return _fast.ray_node(ray, CALLS)],
		"body_test_motion": [func() -> void:
			for i: int in CALLS:
				PhysicsServer3D.body_test_motion(rid, motion, result), func() -> int: return _fast.motions(rid, motion, result, CALLS)],
	}
	for what: String in asks:
		_row("script -> engine, " + what, _best(asks[what][0]) - empty, CALLS)
		if _fast != null:
			_row("C++ -> engine, " + what, _best(asks[what][1]), CALLS)
			print("    (hits: %d of %d)" % [asks[what][1].call(), CALLS])
	level.free()


func _nothing(value: int) -> int:
	return value


## Microseconds of the quickest round.
func _best(work: Callable) -> float:
	var best: float = INF
	for i: int in ROUNDS:
		var from: int = Time.get_ticks_usec()
		work.call()
		best = minf(best, Time.get_ticks_usec() - from)
	return best


func _row(what: String, usec: float, count: int, unit: String = "a call") -> void:
	print("  %-48s %9.1f ms %9.0f ns %s" % [what, usec / 1000.0, usec * 1000.0 / count, unit])
