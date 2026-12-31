extends "res://tools/mover_proof.gd"
## Research for ticket #79: does it make a difference to a player whether the map is made of triangle meshes or of convex blocks, and which shape the body has?
## The inputs of `tests/moves_run.gd` (every move there is, 90 s a run) from the spawn points of both maps, each run on today's map with today's body and then on the other.
##   godot --headless --path . --fixed-fps 64 -s tools/blocks_walk.gd -- [--runs=6] [--maps=arena,rooftops] [--tries=mesh|cylinder|own;blocks, one by one|cylinder|own]
## A try is map|body|mover: a name of tools/blocks_world.gd, a body of tools/blocks_bench.gd, `own` (the one in C++) or `engine`. The game's own mover knows
## the cylinder only, so other bodies go with the engine's, and are held against today's body with the engine's as well.
## "nudged" is today's map and body, begun 1 mm aside: what next to nothing makes of the same inputs. All else is to be read against that.
## in the map: ticks in which a hull 5 mm smaller all round is in something. through a wall: ticks whose way, middle to middle, crosses the map.

const TRIES: Array[String] = ["mesh|cylinder|own|nudged", "blocks|cylinder|own", "blocks, one by one|cylinder|own", "rounded, one by one|cylinder|own", "mesh, one by one|cylinder|own",
		"mesh|cylinder|engine|nudged", "mesh|cylinder, margin|engine", "mesh|capsule|engine", "mesh|box|engine", "blocks, one by one|cylinder|engine", "blocks, one by one|capsule|engine"]
const SHRINK: float = 0.005

var _body: String = "cylinder"
var _space: PhysicsDirectSpaceState3D
var _query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
var _small: CylinderShape3D = CylinderShape3D.new()
var _ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _was: Vector3
var _was_fast: float = 0.0
var _marks: Dictionary[String, int] = {}


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	var world: GDScript = load("res://tools/blocks_world.gd")
	_small.margin = 0.0
	_query.shape = _small
	_query.collision_mask = 1
	_ray.collision_mask = 1
	_ray.hit_back_faces = false
	for map: String in (args.get("maps", "arena,rooftops") as String).split(","):
		var scene: Node3D = (load(LEVELS[map]) as PackedScene).instantiate()
		root.add_child(scene)
		scene.child_entered_tree.connect(func(c: Node) -> void: c.ready.connect(_dress.bind(c), CONNECT_ONE_SHOT))
		for body: Node in scene.get_node("Map").find_children("*", "StaticBody3D", true, false):
			body.free()
		var runs: int = args.get("runs", "6").to_int()
		var bases: Dictionary[String, Array] = {}
		print("\n%s, %d stretches of 6 s each" % [map, runs * TICKS / STRETCH])
		print("  %-46s %-12s %-26s %-10s %-9s %-9s %-7s %-7s %s" % ["", "same events", "apart: median, 3/4, 90 %", "speed m/s", "in air", "far down", "snags", "in map", "through"])
		for line: String in (args.get("tries", ";".join(TRIES)) as String).split(";"):
			var what: PackedStringArray = line.split("|")
			load("res://game/perf/perf_switches.gd").turn("native_mover", what[2] == "own")
			if not bases.has(what[2]):
				bases[what[2]] = await _play_all(scene, world, map, "mesh", "cylinder", runs, 0.0)
				_line("today's map and body, %s mover" % what[2], bases[what[2]], bases[what[2]])
			_line(line, bases[what[2]], await _play_all(scene, world, map, what[0], what[1], runs, 0.001 if what.size() > 3 else 0.0))
		scene.free()
		await process_frame
	quit()


## The hull as asked, which goes on following the height of the game's.
func _dress(c: Node) -> void:
	if _body == "cylinder":
		return
	var shape: Shape3D = load("res://tools/blocks_bench.gd").make_shape(_body, c._hull.height)
	c._hull.changed.connect(func() -> void:
		if shape is BoxShape3D:
			shape.size.y = c._hull.height
		else:
			shape.height = c._hull.height)
	c._collision.shape = shape


func _play_all(scene: Node, world: GDScript, map: String, kind: String, body: String, runs: int, nudge: float) -> Array:
	var branch: Node3D = Node3D.new()
	scene.get_node("Map").add_child(branch)
	world.build(branch, map, kind)
	for i: int in 4:
		await physics_frame
	_space = root.world_3d.direct_space_state
	_body = body
	_marks = {"in": 0, "through": 0, "snags": 0}
	var results: Array = []
	for number: int in runs:
		_was = Vector3.INF
		results.append(_play(scene, map, 64 + number, nudge))
	branch.free()
	await physics_frame
	return [results, _marks]


func _after(tick: int) -> void:
	super(tick)
	var at: Vector3 = _c.global_position
	var height: float = _c.get_hull_height()
	_small.radius = _c.tuning.hull_radius - SHRINK
	_small.height = height - SHRINK * 2.0
	_query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * height * 0.5)
	_marks["in"] += int(not _space.intersect_shape(_query, 1).is_empty())
	var speed: float = _c.get_horizontal_speed()
	if tick % STRETCH != 0:
		_ray.from = _was + Vector3.UP * minf(height, 1.25) * 0.5
		_ray.to = at + Vector3.UP * minf(height, 1.25) * 0.5
		if _ray.from.distance_squared_to(_ray.to) > 1e-6 and not _space.intersect_ray(_ray).is_empty():
			_marks["through"] += 1
		_marks["snags"] += int(_was_fast > 1.5 and speed < _was_fast * 0.5)
	_was = at
	_was_fast = speed


func _line(name: String, a: Array, b: Array) -> void:
	var sums: Dictionary[String, float] = {}
	var offs: PackedFloat64Array = []
	var highs: PackedFloat64Array = []
	var steps: PackedFloat64Array = []
	for i: int in a[0].size():
		_compare(a[0][i], b[0][i], sums, offs, highs, steps)
	offs.sort()
	var runs: float = sums["runs"]
	print("  %-46s %4d of %-5d %.4f %.3f %.2f m       %.3f      %.3f     %-9d %-7d %-7d %d" % [name, sums["same events"], sums["stretches"],
			offs[offs.size() / 2], offs[offs.size() * 3 / 4], offs[int(offs.size() * 0.9)],
			sums["speed b"] / runs, sums["air b"] / runs / TICKS, sums["far down b"], b[1]["snags"], b[1]["in"], b[1]["through"]])
