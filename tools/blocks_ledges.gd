extends "res://tools/ledge_compare.gd"
## Research for ticket #79: the steps, edges, ledges, seams and gaps of tools/ledge_compare.gd with the places built of convex blocks, and with other shapes of the body.
##   godot --headless --path . -s tools/blocks_ledges.gd
## Held against today: triangle meshes, the cylinder with sharp rims, and the same mover.

## [name, how the places are built, body, whether the game's own mover]
const TRIES: Array[Array] = [
	["blocks, a body per place", "blocks", "cylinder", true], ["a body per block", "one by one", "cylinder", true], ["a body per block, rounded edges", "rounded", "cylinder", true],
	["triangles, a body per piece", "pieces", "cylinder", true],
	["blocks, the engine's mover", "blocks", "cylinder", false], ["a body per block, the engine's mover", "one by one", "cylinder", false],
	["cylinder with a rounded rim", "mesh", "cylinder, margin", false], ["capsule", "mesh", "capsule", false], ["box", "mesh", "box", false],
]

var _way: String = "mesh"


func _run() -> void:
	await process_frame
	_character = load("res://game/character/character.tscn")
	_switches = load("res://game/perf/perf_switches.gd")
	var kept: Dictionary[bool, Dictionary] = {}
	for own: bool in [true, false]:
		kept[own] = await _all("mesh", "cylinder", own)
		print("\ntoday, %s mover:" % ("the own" if own else "the engine's"))
		_count(kept[own])
	for one: Array in TRIES:
		print("\n%s:" % one[0])
		_compare(kept[one[3]], await _all(one[1], one[2], one[3]))
	quit()


func _all(way: String, body: String, own: bool) -> Dictionary:
	_switches.turn("native_mover", own)
	_way = way
	_level = Node3D.new()
	root.add_child(_level)
	_level.child_entered_tree.connect(func(c: Node) -> void:
		if c is CharacterBody3D:
			c.ready.connect(_dress.bind(c, body), CONNECT_ONE_SHOT))
	_results = {}
	await _try_all()
	_level.free()
	await process_frame
	return _results


func _dress(c: Node, what: String) -> void:
	if what != "cylinder":
		c._collision.shape = load("res://tools/blocks_bench.gd").make_shape(what, c._hull.height) # Nobody crouches here.


func _build(at: Vector3, parts: Array, no_floor: bool) -> void:
	if _way == "mesh" or no_floor: # A floor of triangles stays one.
		super(at, parts, no_floor)
		return
	if _way == "pieces":
		for part: Array in parts + [_box(Vector3(0, -0.5, 0), Vector3(50, 1, 50))]:
			super(at, [part], true)
		return
	var body: StaticBody3D = null
	for part: Array in parts + [_box(Vector3(0, -0.5, 0), Vector3(50, 1, 50))]:
		if body == null or _way != "blocks":
			body = StaticBody3D.new()
			body.collision_layer = 1
			body.position = at
			_level.add_child(body)
		var node: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = part[1]
		box.margin = 0.04 if _way == "rounded" else 0.0
		node.shape = box
		node.position = part[0]
		if part.size() > 2:
			node.transform = Transform3D(Basis(Vector3.RIGHT, part[2]), Vector3(0, 0, -1)) * Transform3D(Basis.IDENTITY, Vector3(0, -part[1].y * 0.5, -part[1].z * 0.5))
		body.add_child(node)
