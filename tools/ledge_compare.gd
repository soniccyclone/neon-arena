extends SceneTree
## Steps, edges, ledges, seams and narrow gaps, one by one, with the engine's mover and its settings as they come, and with each switch for them
## (game/perf/perf_switches.gd):   godot --headless --path . -s tools/ledge_compare.gd
## Per kind of place: how many snags there were (more than half the speed gone from one tick to the next), in how many of the tries somebody ended up elsewhere (up or not, through or not, fallen or not), and the largest distance.

const SWITCHES: Array[String] = ["", "native_mover", "hull_margin", "fewer_pushouts", "no_edge_removal"]
const DT: float = 1.0 / 64.0
## Every try has its own patch of world, this far from the next.
const APART: float = 60.0

var _character: PackedScene
var _switches: GDScript
var _level: Node3D
## Kind of place -> name of the try -> [position after each tick, made it, snags].
var _results: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_character = load("res://game/character/character.tscn")
	_switches = load("res://game/perf/perf_switches.gd")
	var kept: Dictionary = {}
	_switches.turn("native_mover", false) # What all are held against is the engine's mover.
	for switch: String in SWITCHES:
		if switch != "":
			_switches.turn(switch, true)
		_level = Node3D.new()
		root.add_child(_level)
		_results = {}
		await _try_all()
		_level.free()
		await process_frame
		if switch == "":
			kept = _results
			print("the engine's mover:")
			_count(kept)
		else:
			print("\n%s:" % switch)
			_compare(kept, _results)
			_switches.turn(switch, false)
	quit()


func _count(results: Dictionary) -> void:
	for kind: String in results:
		var tries: Dictionary = results[kind]
		print("  %-26s %3d tries, %3d made it, %d snags" % [kind, tries.size(), tries.values().filter(func(t: Array) -> bool: return t[1]).size(), _count_snags(tries)])


func _count_snags(tries: Dictionary) -> int:
	var sum: int = 0
	for one: Array in tries.values():
		sum += one[2]
	return sum


func _compare(before: Dictionary, after: Dictionary) -> void:
	for kind: String in before:
		var other: PackedStringArray = []
		var worst: float = 0.0
		var over: int = 0
		for name: String in before[kind]:
			var a: Array = before[kind][name]
			var b: Array = after[kind][name]
			var off: float = 0.0
			for i: int in a[0].size():
				off = maxf(off, a[0][i].distance_to(b[0][i]))
			worst = maxf(worst, off)
			over += int(off > 0.001)
			if a[1] != b[1]:
				other.append("%s: %s" % [name, "no longer" if a[1] else "now"])
		print("  %-26s %3d tries: snags %d -> %d, %3d over 1 mm, largest %.4f m, %d end otherwise%s" % [kind, before[kind].size(), _count_snags(before[kind]), _count_snags(after[kind]), over, worst, other.size(),
				"" if other.is_empty() else " (" + ", ".join(other.slice(0, 8)) + ")"])


# --- The places ---------------------------------------------------------------------------------

func _try_all() -> void:
	var at: Vector3 = Vector3.ZERO
	var plans: Array[Array] = []
	for height: float in [0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.35, 0.4, 0.43, 0.44, 0.45, 0.46, 0.48, 0.5]:
		for angle: float in [0.0, 30.0, 55.0, 75.0]:
			for speed: String in ["walk", "run", "sprint"]:
				plans.append(["step up", "%.2f m, %d deg, %s" % [height, angle, speed], [_box(Vector3(0, height * 0.5, -10), Vector3(40, height, 14))],
						Vector3(0, 0, 0), angle, speed, "", 1.6, func(p: Vector3) -> bool: return p.y > height - 0.03])
	for height: float in [0.2, 0.3, 0.4]:
		for depth: float in [0.25, 0.4, 0.7]:
			for speed: String in ["walk", "run", "sprint"]:
				var boxes: Array = []
				for i: int in 5:
					boxes.append(_box(Vector3(0, height * (i + 1) * 0.5, -3 - depth * i - 5), Vector3(12, height * (i + 1), 10)))
				plans.append(["stairs", "%.1f x %.2f m, %s" % [height, depth, speed], boxes, Vector3.ZERO, 0.0, speed, "", 1.8, func(p: Vector3) -> bool: return p.y > height * 5 - 0.05])
	for height: float in [0.6, 0.8, 1.0, 1.1, 1.14, 1.16, 1.3, 1.5, 1.6]:
		for lead: float in [0.6, 1.0, 1.4, 1.8, 2.2]:
			for speed: String in ["run", "sprint"]:
				plans.append(["jump onto a ledge", "%.2f m from %.1f m, %s" % [height, lead, speed], [_box(Vector3(0, height * 0.5, -10), Vector3(40, height, 14))],
						Vector3(0, 0, 0), 0.0, speed, "jump at %f" % (-3.0 + lead), 1.6, func(p: Vector3) -> bool: return p.y > height - 0.03])
	for over: float in [0.02, 0.1, 0.2, 0.3, 0.34, 0.36, 0.37, 0.38, 0.4]:
		for angle: float in [0.0, 20.0, 45.0]:
			# The middle of the hull is `over` past the edge of a block 2 m high, turned by `angle`.
			var block: Array = _box(Vector3(0, 1, 0), Vector3(4, 2, 4))
			plans.append(["standing over an edge", "%.2f m, %d deg" % [over, angle], [block], Vector3(0, 2.0, -2.0 - over), angle, "still", "", 1.0,
					func(p: Vector3) -> bool: return p.y > 1.9])
	for angle: float in [0.0, 30.0, 60.0, 80.0]:
		for speed: String in ["walk", "run", "sprint"]:
			plans.append(["off an edge", "%d deg, %s" % [angle, speed], [_box(Vector3(0, 1, 2), Vector3(30, 2, 9))], Vector3(0, 2.0, 0), angle, speed, "", 1.2,
					func(p: Vector3) -> bool: return p.y < 1.0])
	for width: float in [0.77, 0.78, 0.8, 0.82, 0.84, 0.9, 1.0]:
		for aside: float in [0.0, 0.05, 0.2]:
			plans.append(["narrow gap", "%.2f m, %.2f aside" % [width, aside], [_box(Vector3(-5 - width * 0.5, 2, -4), Vector3(10, 4, 3)), _box(Vector3(5 + width * 0.5, 2, -4), Vector3(10, 4, 3))],
					Vector3(aside, 0, 0), 0.0, "run", "", 2.0, func(p: Vector3) -> bool: return p.z < -5.6])
	for room: float in [1.7, 1.79, 1.8, 1.82, 1.85, 1.9, 2.2]:
		for step: float in [0.0, 0.2, 0.4]:
			plans.append(["under a low roof", "%.2f m, step %.1f" % [room, step], [_box(Vector3(0, step * 0.5 - 0.001, -8), Vector3(20, step + 0.002, 10)), _box(Vector3(0, step + room + 0.5, -8), Vector3(20, 1, 10))],
					Vector3.ZERO, 0.0, "run", "", 1.6, func(p: Vector3) -> bool: return p.z < -4.0])
	for angle: float in [5.0, 20.0, 45.0, 70.0]:
		for speed: String in ["run", "sprint", "hop"]:
			plans.append(["seams of the floor", "%d deg, %s" % [angle, speed], [["grid", 1.3, 0.0]], Vector3(0.1, 0.0, 0.2), angle, speed, "", 1.6, func(p: Vector3) -> bool: return p.length() > 1.0])
			plans.append(["seams of a slope", "%d deg, %s" % [angle, speed], [["grid", 1.3, 0.3]], Vector3(0.1, 0.05, 0.2), angle, speed, "", 1.6, func(p: Vector3) -> bool: return p.length() > 1.0])
			var wall: Array = []
			for i: int in 14: # Side by side, as in the maps.
				wall.append(_box(Vector3(-9 + i * 1.5, 2, -2.5), Vector3(1.5, 4, 1)))
			plans.append(["along a wall in pieces", "%d deg, %s" % [90 - angle, speed], wall, Vector3(0, 0, -1), -90.0 + angle, speed, "", 1.4, func(p: Vector3) -> bool: return absf(p.x) > 3.0])
	for steep: float in [20.0, 40.0, 45.0, 47.0, 55.0]:
		for speed: String in ["walk", "run", "sprint"]:
			var ramp: Array = _box(Vector3(0, 0, -6), Vector3(12, 1, 12))
			ramp.append(deg_to_rad(steep))
			plans.append(["ramps", "%d deg, %s" % [steep, speed], [ramp], Vector3.ZERO, 0.0, speed, "", 1.6, func(p: Vector3) -> bool: return p.y > 1.5])
	for plan: Array in plans:
		_build(at, plan[2], (plan[2] as Array).all(func(b: Array) -> bool: return b[0] is String))
		plan.append(at)
		at.x += APART
		if at.x > APART * 24:
			at = Vector3(0, 0, at.z + APART)
	for i: int in 3:
		await physics_frame
	var c: Node = _character.instantiate()
	_level.add_child(c)
	c.set_physics_process(false)
	for plan: Array in plans:
		_play(c, plan)


func _box(middle: Vector3, size: Vector3) -> Array:
	return [middle, size]


func _build(at: Vector3, parts: Array, no_floor: bool) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1 # Layers.WORLD
	body.position = at
	_level.add_child(body)
	if not no_floor:
		parts = parts + [_box(Vector3(0, -0.5, 0), Vector3(50, 1, 50))]
	for part: Array in parts:
		var shape: CollisionShape3D = CollisionShape3D.new()
		# Triangles, as the maps are.
		var faces: PackedVector3Array = []
		if part[0] is String:
			var cell: float = part[1]
			for x: int in range(-16, 16):
				for z: int in range(-16, 16):
					var q: Array[Vector3] = []
					for corner: Vector2 in [Vector2(x, z), Vector2(x + 1, z), Vector2(x + 1, z + 1), Vector2(x, z + 1)]:
						q.append(Vector3(corner.x * cell, -corner.y * cell * part[2], corner.y * cell))
					faces.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
		else:
			var box: BoxMesh = BoxMesh.new()
			box.size = part[1]
			faces = box.get_faces()
			var place: Transform3D = Transform3D(Basis.IDENTITY, part[0])
			if part.size() > 2: # A ramp: its foot is at z = -1.
				place = Transform3D(Basis(Vector3.RIGHT, part[2]), Vector3(0, 0, -1)) * Transform3D(Basis.IDENTITY, Vector3(0, -part[1].y * 0.5, -part[1].z * 0.5))
			for i: int in faces.size():
				faces[i] = place * faces[i]
		var mesh: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		mesh.set_faces(faces)
		shape.shape = mesh
		body.add_child(shape)


func _play(c: Node, plan: Array) -> void:
	var at: Vector3 = plan[9]
	var speed: String = plan[5]
	var jump_at: float = (plan[6] as String).trim_prefix("jump at ").to_float() if plan[6] != "" else -INF
	c.respawn(Transform3D(Basis(Vector3.UP, -deg_to_rad(plan[4])), at + plan[3]))
	c.stamina.refill() if c.stamina.has_method("refill") else null
	var way: PackedVector3Array = []
	var jumped: bool = false
	var snags: int = 0
	c.intent.move = Vector2.ZERO if speed == "still" else Vector2(0, 0.45 if speed == "walk" else 1.0)
	c.intent.sprint = speed in ["sprint", "hop"]
	for i: int in int(plan[7] * 64.0):
		c.intent.jump = false
		if jump_at > -INF and not jumped and c.global_position.z - at.z < jump_at:
			jumped = true
			c.intent.jump = true
		elif speed == "hop" and i % 2 == 0:
			c.intent.jump = true
		var speed_before: float = c.get_horizontal_speed()
		c._physics_process(DT)
		snags += int(speed_before > 1.5 and c.get_horizontal_speed() < speed_before * 0.5)
		way.append(c.global_position - at)
	c.intent.clear()
	if not _results.has(plan[0]):
		_results[plan[0]] = {}
	_results[plan[0]][plan[1]] = [way, plan[8].call(way[-1]), snags]
