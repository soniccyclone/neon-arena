extends RefCounted
## Research for ticket #79: the solid parts of a map once more, as they are today (a few large triangle meshes) or as convex blocks, for the tools/blocks_*.gd.
## The blocks come from the map scripts themselves: tools/blocks_dump.py in the Blender repo writes them to .ticket/blocks/ (`-- --out=...`). Not used by the game.

const MAPS: Dictionary[String, String] = {"arena": "res://game/maps/arena/arena.tscn", "rooftops": "res://game/maps/rooftops/rooftops.tscn"}
const FOLDER: String = "res://.ticket/blocks/"
## Name -> how the map is put together. margin: how far the engine may round the edges of a block (it takes at most 8 % of the thinnest half side);
## cell: 0 is one body per group of the map script, as the meshes are, -1 one body per block, else one per square of so many metres.
## cut: whether the ground and whatever else stays a mesh is also cut into squares of so many metres, by the middle of each triangle.
## triangles: every block as a little mesh after all, to tell what comes from the cutting and what from the blocks.
const KINDS: Dictionary[String, Dictionary] = {
	"mesh": {},
	"blocks": {"margin": 0.0, "cell": 0.0},
	"blocks, rounded": {"margin": 0.04, "cell": 0.0},
	"blocks, 12 m cells": {"margin": 0.0, "cell": 12.0, "cut": 12.0},
	"blocks, one by one": {"margin": 0.0, "cell": -1.0, "cut": 12.0},
	"rounded, one by one": {"margin": 0.04, "cell": -1.0, "cut": 12.0},
	"mesh, 12 m cells": {"triangles": true, "cell": 12.0, "cut": 12.0},
	"mesh, one by one": {"triangles": true, "cell": -1.0, "cut": 12.0},
}


static func read(map: String) -> Dictionary:
	var text: String = FileAccess.get_file_as_string(FOLDER + map + "_blocks.json")
	if text.is_empty():
		push_error("No blocks of %s. In the Blender repo: blender -b --python tools/blocks_dump.py -- --out=<this repo>/.ticket/blocks" % map)
		return {}
	return JSON.parse_string(text)


static func points_of(numbers: Array) -> PackedVector3Array:
	var points: PackedVector3Array = []
	for i: int in range(0, numbers.size(), 3):
		points.append(Vector3(numbers[i], numbers[i + 1], numbers[i + 2]))
	return points


## Puts the map under `parent`, and returns its bodies.
static func build(parent: Node, map: String, kind: String) -> Array[StaticBody3D]:
	var bodies: Array[StaticBody3D] = []
	var how: Dictionary = KINDS[kind]
	if how.is_empty():
		var scene: Node = (load("res://assets/maps/%s.glb" % map) as PackedScene).instantiate()
		for node: Node in scene.find_children("*", "StaticBody3D", true, false):
			var from: CollisionShape3D = node.find_children("*", "CollisionShape3D", true, false)[0]
			var body: StaticBody3D = _add_body(parent, String(node.name), bodies)
			_add_shape(body, from.shape, Transform3D.IDENTITY)
		scene.free()
		return bodies
	var data: Dictionary = read(map)
	var by_name: Dictionary[String, StaticBody3D] = {}
	for i: int in (data.pieces as Array).size():
		var piece: Dictionary = data.pieces[i]
		var points: PackedVector3Array = points_of(piece.points)
		var name: String = piece.group
		if how.cell < 0.0:
			name = "%d" % i
		elif how.cell > 0.0:
			var middle: Vector3 = Vector3.ZERO
			for p: Vector3 in points:
				middle += p / points.size()
			name = "%d_%d" % [floori(middle.x / how.cell), floori(middle.z / how.cell)]
		if not by_name.has(name):
			by_name[name] = _add_body(parent, name, bodies)
		if how.has("triangles"):
			var little: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
			var corners: PackedVector3Array = points_of(piece.lid)
			for index: float in piece.triangles:
				corners.append(points[int(index)])
			little.set_faces(corners)
			_add_shape(by_name[name], little, Transform3D.IDENTITY)
		elif piece.kind == "box":
			var place: Array = _box_of(points)
			var box: BoxShape3D = BoxShape3D.new()
			box.size = place[1]
			box.margin = how.margin
			_add_shape(by_name[name], box, place[0])
		else:
			var hull: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
			hull.points = points
			hull.margin = how.margin
			_add_shape(by_name[name], hull, Transform3D.IDENTITY)
	# What is not convex (the uneven ground, cliffs, the hulls of the boats) stays a mesh.
	for group: String in data.rest:
		var corners: PackedVector3Array = points_of(data.rest[group])
		var parts: Dictionary[Vector2i, PackedVector3Array] = {}
		for i: int in range(0, corners.size(), 3):
			var middle: Vector3 = (corners[i] + corners[i + 1] + corners[i + 2]) / 3.0
			var cell: Vector2i = Vector2i(floori(middle.x / how.cut), floori(middle.z / how.cut)) if how.has("cut") else Vector2i.ZERO
			if not parts.has(cell):
				parts[cell] = PackedVector3Array()
			parts[cell].append_array(corners.slice(i, i + 3))
		for cell: Vector2i in parts:
			var mesh: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
			mesh.set_faces(parts[cell])
			_add_shape(_add_body(parent, "%sRest%s" % [group, cell], bodies), mesh, Transform3D.IDENTITY)
	return bodies


static func _add_body(parent: Node, name: String, bodies: Array[StaticBody3D]) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = name
	body.collision_layer = 1 # Layers.WORLD
	body.collision_mask = 0
	parent.add_child(body)
	bodies.append(body)
	return body


static func _add_shape(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
	var node: CollisionShape3D = CollisionShape3D.new()
	node.shape = shape
	node.transform = at
	body.add_child(node)


## Eight corners of an upright box: [where, size].
static func _box_of(points: PackedVector3Array) -> Array:
	var low: float = INF
	var high: float = -INF
	for p: Vector3 in points:
		low = minf(low, p.y)
		high = maxf(high, p.y)
	var ring: Array[Vector3] = []
	for p: Vector3 in points:
		if p.y < (low + high) * 0.5:
			ring.append(p)
	var first: Vector3 = ring[0]
	ring.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(first) < b.distance_squared_to(first))
	var x: Vector3 = ring[1] - first
	var z: Vector3 = ring[2] - first
	if x.cross(z).y > 0.0: # Right-handed: X cross Z is down.
		var kept: Vector3 = x
		x = z
		z = kept
	var basis: Basis = Basis(x.normalized(), Vector3.UP, z.normalized())
	return [Transform3D(basis.orthonormalized(), (first + ring[3]) * 0.5 + Vector3.UP * (high - low) * 0.5), Vector3(x.length(), high - low, z.length())]
