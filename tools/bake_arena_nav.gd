extends SceneTree
## Bakes res://game/maps/arena/arena_navmesh.tres from the arena's static colliders and drops
## every polygon island that no spawn point stands on.
##   godot --headless --path . -s tools/bake_arena_nav.gd

const OUT: String = "res://game/maps/arena/arena_navmesh.tres"
const GLB: String = "res://assets/maps/arena.glb"
const CELL_SIZE: float = 0.2
const CELL_HEIGHT: float = 0.125


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	await process_frame
	var movement: Resource = load("res://game/tuning/movement.tres")
	var map: Node3D = (load(GLB) as PackedScene).instantiate() as Node3D
	root.add_child(map)
	await physics_frame
	var mesh: NavigationMesh = NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.cell_size = CELL_SIZE
	mesh.cell_height = CELL_HEIGHT
	mesh.agent_radius = ceilf(movement.hull_radius / CELL_SIZE - 0.001) * CELL_SIZE
	mesh.agent_height = ceilf(movement.stand_height / CELL_HEIGHT - 0.001) * CELL_HEIGHT
	mesh.agent_max_climb = floorf(movement.step_height / CELL_HEIGHT + 0.001) * CELL_HEIGHT
	mesh.agent_max_slope = movement.max_slope_deg
	var source: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, map)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	_keep_spawn_islands(mesh, map)
	print("save: ", error_string(ResourceSaver.save(mesh, OUT)))
	quit()


func _keep_spawn_islands(mesh: NavigationMesh, map: Node3D) -> void:
	var vertices: PackedVector3Array = mesh.get_vertices()
	var parent: Array[int] = []
	var edges: Dictionary = {}
	var polygons: Array[PackedInt32Array] = []
	for p: int in mesh.get_polygon_count():
		var poly: PackedInt32Array = mesh.get_polygon(p)
		polygons.append(poly)
		parent.append(p)
		for i: int in poly.size():
			var a: Vector3i = Vector3i((vertices[poly[i]] * 100.0).round())
			var b: Vector3i = Vector3i((vertices[poly[(i + 1) % poly.size()]] * 100.0).round())
			var key: Array = [a, b] if a < b else [b, a]
			if edges.has(key):
				parent[_find(parent, p)] = _find(parent, edges[key])
			else:
				edges[key] = p
	var sizes: Dictionary = {}
	for p: int in polygons.size():
		var island: int = _find(parent, p)
		sizes[island] = sizes.get(island, 0) + 1
	var keep: Dictionary = {}
	for child: Node in map.get_children():
		if not String(child.name).begins_with("spawn_t"):
			continue
		var at: Vector3 = (child as Node3D).position
		var best: int = -1
		var best_distance: float = INF
		for p: int in polygons.size():
			for i: int in range(1, polygons[p].size() - 1):
				var tri: Array[Vector3] = [vertices[polygons[p][0]], vertices[polygons[p][i]], vertices[polygons[p][i + 1]]]
				var hit: Variant = Geometry3D.ray_intersects_triangle(at + Vector3.UP, Vector3.DOWN, tri[0], tri[1], tri[2])
				if hit == null:
					hit = Geometry3D.ray_intersects_triangle(at + Vector3.UP, Vector3.DOWN, tri[0], tri[2], tri[1])
				if hit != null and (hit as Vector3).distance_to(at) < best_distance:
					best_distance = (hit as Vector3).distance_to(at)
					best = p
		if best < 0:
			printerr("spawn off the navmesh: ", child.name)
		else:
			keep[_find(parent, best)] = true
	mesh.clear_polygons()
	var area: float = 0.0
	var remap: Dictionary = {}
	var kept_vertices: PackedVector3Array = []
	var kept: Array[PackedInt32Array] = []
	for p: int in polygons.size():
		if not keep.has(_find(parent, p)):
			continue
		var out: PackedInt32Array = []
		for index: int in polygons[p]:
			if not remap.has(index):
				remap[index] = kept_vertices.size()
				kept_vertices.append(vertices[index])
			out.append(remap[index])
		kept.append(out)
		for i: int in range(1, out.size() - 1):
			area += 0.5 * (kept_vertices[out[i]] - kept_vertices[out[0]]).cross(kept_vertices[out[i + 1]] - kept_vertices[out[0]]).length()
	mesh.vertices = kept_vertices
	for poly: PackedInt32Array in kept:
		mesh.add_polygon(poly)
	print("navmesh: agent r=%.2f h=%.2f climb=%.2f slope=%.0f cell=%.2f/%.2f" % [mesh.agent_radius,
			mesh.agent_height, mesh.agent_max_climb, mesh.agent_max_slope, CELL_SIZE, CELL_HEIGHT])
	print("navmesh: %d islands baked (polygon counts %s), %d kept" % [sizes.size(), str(sizes.values()), keep.size()])
	print("navmesh: %d polygons, %d vertices, %.0f m2" % [kept.size(), kept_vertices.size(), area])


func _find(parent: Array[int], i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i
