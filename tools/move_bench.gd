extends SceneTree
## What one tick of one character costs in each situation, and how far it gets, on a level built for it out of triangles, as the maps are: with the engine's
## mover and with the one in C++ (`PerfSwitches.native_mover`).
##   godot --headless --path . -s tools/move_bench.gd -- [--rounds=20]
## "us" is `Character._physics_process`, the least of all rounds. "asks" are questions put to the physics engine per tick: for the mover in C++ counted
## (sweeps, contacts, rays; `NeonMotor.take_counts()`), and where it leaves a move to `move_and_slide`, as for the engine's mover, at least so many tests of
## the body as there were slides, and one more for the floor. The tests of the step rules (`_move`) come on top in both and are not counted.

const DT: float = 1.0 / 64.0
const TICKS: int = 48
const WAYS: int = 8
const LEFT_TO_ENGINE: int = 4 # The ways from here on: neon_mover.h.

var _faces: PackedVector3Array = []
var _rows: Array[Array] = []
var _own: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_build(_get_limit())
	for i: int in 4:
		await physics_frame
	var switches: GDScript = load("res://game/perf/perf_switches.gd")
	var rounds: int = (root.get_node("CmdArgs").extra as Dictionary).get("rounds", "20").to_int()
	print("%-34s %8s %8s   %-24s %-24s %s" % ["", "us", "us", "asks, engine", "asks, C++", "way over the ground, height, ticks on the floor"])
	print("%-34s %8s %8s" % ["", "engine", "C++"])
	for row: Array in _rows:
		var out: Array[Dictionary] = []
		for on: bool in [false, true]:
			switches.turn("native_mover", on)
			_own = on
			out.append(await _measure(row, rounds))
		print("%-34s %8.1f %8.1f   %-24s %-24s %.3f %.3f m, %.3f %.3f m, %d %d" % [row[0], out[0].usec, out[1].usec, out[0].asks, out[1].asks,
				out[0].way, out[1].way, out[0].high, out[1].high, out[0].floor, out[1].floor])
	quit()


func _get_limit() -> float:
	var c: Node = (load("res://game/character/character.tscn") as PackedScene).instantiate()
	root.add_child(c)
	var limit: float = rad_to_deg(c.floor_max_angle)
	c.free()
	return limit


## [name, where, keys, speed at the start, ticks before the measured ones, whose head it stands on]
func _add(what: String, at: Vector3, keys: Dictionary, velocity: Vector3 = Vector3.ZERO, before: int = 24, head: bool = false) -> void:
	_rows.append([what, at, keys, velocity, before, head])


func _build(limit: float) -> void:
	_box(Vector3(0, -0.5, 0), Vector3(60, 1, 60))
	_add("standing still", Vector3(0, 0, 0), {})
	_add("running free", Vector3(0, 0, 20), {"move": Vector2(0, 1)})
	_add("sprinting free", Vector3(3, 0, 20), {"move": Vector2(0, 1), "sprint": true})
	_add("in the air, steering", Vector3(6, 12, 20), {"move": Vector2(1, 1), "sprint": true}, Vector3(0, 6, -8), 2)
	_box(Vector3(12, 3, 0), Vector3(1, 6, 50))
	_add("along a wall, pressed to it", Vector3(11.05, 0, 20), {"move": Vector2(1, 1), "sprint": true})
	_add("straight against a wall", Vector3(11.0, 0, 5), {"move": Vector2(1, 0), "sprint": true})
	_box(Vector3(-12, 3, -10), Vector3(20, 6, 1))
	_box(Vector3(-12, 3, 0), Vector3(1, 6, 20))
	_add("into an inner corner", Vector3(-11, 0, -7), {"move": Vector2(-1, 1), "sprint": true})
	_box(Vector3(-20, 2.4, 12), Vector3(10, 1, 24))
	_add("jumping under a 1.9 m ceiling", Vector3(-20, 0, 20), {"move": Vector2(0, 1), "sprint": true, "hop": true}, Vector3.ZERO, 40)
	_add("slide", Vector3(0, 0, 25), {"move": Vector2(0, 1), "sprint": true, "slide": true}, Vector3.ZERO, 40)
	_add("dodge roll", Vector3(3, 0, 25), {"move": Vector2(0, 1), "roll": true}, Vector3.ZERO, 40)
	_add("bunny hops", Vector3(6, 0, 25), {"move": Vector2(0, 1), "sprint": true, "hop": true}, Vector3.ZERO, 40)
	_add("hammer throw, 20 m/s", Vector3(0, 0, 25), {"throw": Vector3(0, 6, -20)}, Vector3.ZERO, 4)
	_add("standing on a head", Vector3(-3, 1.82, 5), {}, Vector3.ZERO, 24, true)
	for i: int in 30:
		_box(Vector3(100, 0.1 + 0.2 * i - 0.5, -0.35 * i), Vector3(6, 1, 0.35 + 0.35 * (30 - i) * 2.0))
	_box(Vector3(100, -0.5, 20), Vector3(6, 1, 20))
	_add("up stairs, sprint", Vector3(100, 0, 14), {"move": Vector2(0, 1), "sprint": true}, Vector3.ZERO, 40)
	var slopes: Array[float] = [10.0, 30.0, limit - 1.0, limit + 1.0, limit + 8.0]
	for i: int in slopes.size():
		var foot: Vector3 = Vector3(200 + 20 * i, 0, 0)
		_box(foot + Vector3(0, -0.5, 10), Vector3(10, 1, 20))
		var top: Vector3 = Vector3(0, tan(deg_to_rad(slopes[i])) * 20.0, -20)
		_quad(foot + Vector3(-5, 0, 0), foot + Vector3(5, 0, 0), foot + Vector3(5, 0, 0) + top, foot + Vector3(-5, 0, 0) + top)
		_add("up a slope of %.0f deg" % slopes[i], foot + Vector3(0, 0, 3), {"move": Vector2(0, 1), "sprint": true}, Vector3.ZERO, 32)
		if i < 3:
			_add("down a slope of %.0f deg" % slopes[i], foot + top * 0.8 + Vector3(0, 0.5, 0), {"move": Vector2(0, -1)}, Vector3.ZERO, 32)
	_box(Vector3(300, -0.5, 10), Vector3(10, 1, 30))
	_box(Vector3(300, 2.0, 0), Vector3(0.1, 0.1, 40))
	_add("along a beam 10 cm wide", Vector3(300, 2.06, 15), {"move": Vector2(0, 1)}, Vector3.ZERO, 16)
	_box(Vector3(310, 1.0, 0), Vector3(4, 2, 40))
	_add("along a ledge, half over it", Vector3(312.3, 2.0, 18), {"move": Vector2(0, 1)}, Vector3.ZERO, 16)
	_add("running off a ledge", Vector3(310, 2.0, 18), {"move": Vector2(1, 0), "sprint": true}, Vector3.ZERO, 8)
	var body: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var mesh: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	mesh.set_faces(_faces)
	shape.shape = mesh
	body.add_child(shape)
	root.add_child(body)


func _box(middle: Vector3, size: Vector3) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	for corner: Vector3 in box.get_faces():
		_faces.append(middle + corner)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_faces.append_array([a, c, b, a, d, c])


func _spawn(at: Vector3) -> Node:
	var c: Node = (load("res://game/character/character.tscn") as PackedScene).instantiate()
	root.add_child(c)
	c.set_physics_process(false)
	c.respawn(Transform3D(Basis.IDENTITY, at))
	return c


func _measure(row: Array, rounds: int) -> Dictionary:
	var native: RefCounted = load("res://game/native/native.gd").make(&"NeonMotor")
	var under: Node = _spawn(row[1] - Vector3.UP * row[1].y) if row[5] else null
	var c: Node = _spawn(row[1])
	if under != null:
		under.team = 1
		under._update_collision_layers()
		# A body just put somewhere carries whoever stands on it at the speed of that jump.
		for i: int in 3:
			await physics_frame
	var out: Dictionary = {"usec": INF, "way": 0.0, "high": 0.0, "floor": 0}
	var bodies: int = 0
	var counts: PackedInt64Array = []
	counts.resize(WAYS + 3)
	var keys: Dictionary = row[2]
	for turn: int in rounds:
		c.respawn(Transform3D(Basis.IDENTITY, row[1]))
		c.velocity = row[3]
		var from: Vector3
		var spent: int = 0
		out.floor = 0
		if keys.has("throw"):
			c._physics_process(DT)
			c.apply_knockback(keys.throw)
		for tick: int in row[4] + TICKS:
			var at: int = tick - row[4]
			c.intent.move = keys.get("move", Vector2.ZERO)
			c.intent.sprint = keys.get("sprint", false)
			c.intent.jump = keys.has("hop") and tick > 24 and tick % 2 == 0
			c.intent.crouch = keys.has("slide") and at >= 0
			c.intent.dodge = keys.has("roll") and at == 0
			if at == 0:
				from = c.global_position
				if native != null:
					native.take_counts()
			var began: int = Time.get_ticks_usec()
			c._physics_process(DT)
			if at < 0:
				continue
			spent += Time.get_ticks_usec() - began
			out.floor += int(c.is_on_floor())
			if turn == 0 and not _own:
				bodies += maxi(1, c.get_slide_collision_count()) + int(c.is_on_floor())
		if native != null and turn == 0:
			counts = native.take_counts()
		out.usec = minf(out.usec, float(spent) / TICKS)
		out.way = Vector2(c.global_position.x - from.x, c.global_position.z - from.z).length()
		out.high = c.global_position.y - from.y
	if _own:
		var engine: int = 0
		for i: int in range(LEFT_TO_ENGINE, WAYS):
			engine += counts[i]
		out.asks = "%.2f s %.2f c %.2f r, %.0f%% e" % [float(counts[WAYS]) / TICKS, float(counts[WAYS + 1]) / TICKS, float(counts[WAYS + 2]) / TICKS, 100.0 * engine / TICKS]
	else:
		out.asks = "%.2f body tests" % (float(bodies) / TICKS)
	c.free()
	if under != null:
		under.free()
	return out
