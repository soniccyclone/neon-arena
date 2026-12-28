extends TestBase

const ARENA: String = "res://game/maps/arena/arena.tscn"

var arena: Node3D


func setup() -> void:
	Game.config = MatchConfig.new()
	Game.reset_match()
	arena = (load(ARENA) as PackedScene).instantiate() as Node3D
	add_child(arena)
	# The navigation map syncs asynchronously over a few physics frames.
	var probe: Vector3 = (_group("spawn_team0")[0] as Node3D).global_position
	for i: int in 200:
		await get_tree().physics_frame
		if i > 3 and NavigationServer3D.map_get_closest_point(_map(), probe).distance_to(probe) < 1.0:
			break


func _group(group: String) -> Array[Node]:
	return get_tree().get_nodes_in_group(group)


func _map() -> RID:
	return get_world_3d().navigation_map


func _path(from: Vector3, to: Vector3, map: RID = _map()) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(map, from, to, true)


func _reaches(path: PackedVector3Array, to: Vector3) -> bool:
	return not path.is_empty() and _flat(path[path.size() - 1], to) < 0.7


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_markers_grouped() -> void:
	check(_group("spawn_team0").size() >= 10, "team 0 spawns")
	check(_group("spawn_team1").size() >= 10, "team 1 spawns")
	check(_group("cover_point").size() >= 40, "cover points")
	for team: int in 2:
		var side: float = -1.0 if team == 0 else 1.0
		for node: Node in _group("spawn_team%d" % team):
			var marker: Marker3D = node as Marker3D
			check(marker != null and marker.global_position.x * side > 0.0, "%s is a marker on its side" % node.name)
			check(-marker.global_basis.z.x * side < -0.5, "%s faces the enemy end" % node.name)


func test_markers_on_navmesh_and_reachable() -> void:
	var from: Array[Vector3] = [(_group("spawn_team0")[0] as Node3D).global_position,
			(_group("spawn_team1")[0] as Node3D).global_position]
	var all: Array[Node] = _group("spawn_team0") + _group("spawn_team1") + _group("cover_point")
	for node: Node in all:
		var at: Vector3 = (node as Node3D).global_position
		var near: Vector3 = NavigationServer3D.map_get_closest_point(_map(), at)
		check(_flat(near, at) < 0.45 and absf(near.y - at.y) < 0.6, "%s off navmesh: %s vs %s" % [node.name, at, near])
		for start: Vector3 in from:
			check(_reaches(_path(start, at), at), "%s unreachable from %s" % [node.name, start])


func test_spawns_land_and_can_move() -> void:
	for team: int in 2:
		for node: Node in _group("spawn_team%d" % team):
			var marker: Node3D = node as Node3D
			var c: Character = spawn(marker.global_position, team, rad_to_deg(marker.global_basis.get_euler().y))
			step([c], seconds(0.5))
			check(c.is_on_floor() and absf(c.global_position.y - marker.global_position.y) < 0.4,
					"%s: lands on the floor (%s)" % [node.name, c.global_position])
			check(absf(c.global_position.x) < 54.0 and c.global_position.z > -39.0 and c.global_position.z < 39.0,
					"%s inside boundary" % node.name)
			var start: Vector3 = c.global_position
			var moved: bool = false
			for turn: int in 8:
				c.respawn(Transform3D(Basis.IDENTITY, start))
				c.intent.yaw = TAU * turn / 8.0
				c.intent.move = Vector2(0, 1)
				step([c], seconds(0.5))
				if _flat(c.global_position, start) >= 1.0:
					moved = true
					break
			check(moved, "%s: stuck" % node.name)
			c.free()


func test_boundary_holds() -> void:
	# Run outwards from reachable points nearest to a ring of points beyond the map edge.
	var targets: Array[Vector3] = []
	for x: int in range(-48, 49, 16):
		targets.append(Vector3(x, 1, -60))
		targets.append(Vector3(x, 1, 60))
	for z: int in range(-24, 25, 12):
		targets.append(Vector3(-70, 1, z))
		targets.append(Vector3(70, 1, z))
	targets.append(Vector3(0, 1, 70))
	for target: Vector3 in targets:
		var start: Vector3 = NavigationServer3D.map_get_closest_point(_map(), target)
		var c: Character = spawn(start + Vector3.UP * 0.1)
		c.intent.look_at_point(c.get_eye_position(), Vector3(target.x, c.get_eye_position().y, target.z))
		c.intent.move = Vector2(0, 1)
		c.intent.sprint = true
		for hop: int in 8:
			c.stamina.reset() # Every hop at full sprint: the worst case.
			c.intent.jump = true
			step([c], 8)
			c.intent.jump = false
			step([c], 40)
		var p: Vector3 = c.global_position
		check(absf(p.x) < 54.5 and p.z > -39.5 and p.z < 47.0 and p.y > 0.4, "escaped towards %s: %s" % [target, p])
		c.free()


func test_two_routes_between_spawn_areas() -> void:
	var a: Vector3 = (_group("spawn_team0")[0] as Node3D).global_position
	var b: Vector3 = (_group("spawn_team1")[0] as Node3D).global_position
	var first: PackedVector3Array = _path(a, b)
	check(_reaches(first, b), "primary route")
	# Cut every polygon near the middle of that route (at x = 0) and path again on a private map.
	var cut: Vector3 = first[0]
	for i: int in first.size() - 1:
		if first[i].x < 0.0 and first[i + 1].x >= 0.0:
			cut = first[i].lerp(first[i + 1], inverse_lerp(first[i].x, first[i + 1].x, 0.0))
	var source: NavigationMesh = (arena.get_node("Navigation") as NavigationRegion3D).navigation_mesh
	var blocked: NavigationMesh = source.duplicate() as NavigationMesh
	blocked.clear_polygons()
	var vertices: PackedVector3Array = source.get_vertices()
	for p: int in source.get_polygon_count():
		var poly: PackedInt32Array = source.get_polygon(p)
		var low: Vector3 = vertices[poly[0]]
		var high: Vector3 = low
		for index: int in poly:
			low = low.min(vertices[index])
			high = high.max(vertices[index])
		# Anything crossing a 6 m wide north-south gate around the cut point is removed.
		if not (low.x < 1.0 and high.x > -1.0 and high.z > cut.z - 5.0 and low.z < cut.z + 5.0):
			blocked.add_polygon(poly)
	var map: RID = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, source.cell_size)
	NavigationServer3D.map_set_cell_height(map, source.cell_height)
	NavigationServer3D.map_set_use_async_iterations(map, false)
	NavigationServer3D.map_set_active(map, true)
	var region: RID = NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(region, false)
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, blocked)
	for i: int in 200:
		await get_tree().physics_frame
		if i > 3 and not _path(a, b, map).is_empty():
			break
	var second: PackedVector3Array = _path(a, b, map)
	check(_reaches(second, b), "second route with the gate at %s closed" % cut)
	for point: Vector3 in second:
		check(not (absf(point.x) < 0.5 and absf(point.z - cut.z) < 4.0), "second route avoids the gate")
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(map)


## Match flow adds a Character (at the origin) and then places it: no kill zone may catch it there.
func test_live_spawn_survives() -> void:
	var c: Character = CHARACTER.instantiate() as Character
	add_child(c)
	var at: Node3D = _group("spawn_team0")[0] as Node3D
	c.respawn(at.global_transform)
	for i: int in 30:
		await get_tree().physics_frame
	check(c.alive and c.is_on_floor(), "alive on the floor after real physics frames: %s" % c.global_position)


## Everything drawn is solid: whoever gets onto a roof stands on it. Dropped onto the cottage roof, the
## shed roof and the lighthouse gallery from above.
func test_roofs_hold_a_player() -> void:
	for spot: Array in [["cottage roof", Vector3(22, 9, 11), 4.2], ["shed roof", Vector3(21, 9, 28.5), 4.2], ["cottage roof, other side", Vector3(-22, 9, 8), 4.2]]:
		var c: Character = CHARACTER.instantiate() as Character
		add_child(c)
		c.respawn(Transform3D(Basis.IDENTITY, spot[1]))
		for i: int in 90:
			await get_tree().physics_frame
		check(c.alive and c.is_on_floor() and c.global_position.y > spot[2], "%s: stands at %s" % [spot[0], c.global_position])
		c.free()


## An inside-out rock can be entered from outside and traps whoever lands in it.
func test_rocks_are_not_inside_out() -> void:
	var body: StaticBody3D = arena.get_node("Map/Rocks/StaticBody3D") as StaticBody3D
	var shape: ConcavePolygonShape3D = (body.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D
	var faces: PackedVector3Array = shape.get_faces()
	var part_of: Dictionary[Vector3, int] = {}
	var parts: Array[PackedInt32Array] = []
	for t: int in range(0, faces.size(), 3):
		var joined: PackedInt32Array = [t]
		var old: Dictionary[int, bool] = {}
		for k: int in 3:
			var key: Vector3 = faces[t + k].snappedf(0.001)
			if part_of.has(key):
				old[part_of[key]] = true
		for part: int in old:
			joined.append_array(parts[part])
			parts[part] = []
		parts.append(joined)
		for u: int in joined:
			for k: int in 3:
				part_of[faces[u + k].snappedf(0.001)] = parts.size() - 1
	var rocks: int = 0
	for part: PackedInt32Array in parts:
		if part.is_empty():
			continue
		rocks += 1
		var volume: float = 0.0
		for t: int in part: # Godot winds front faces clockwise.
			volume -= faces[t].dot(faces[t + 1].cross(faces[t + 2])) / 6.0
		check(volume > 0.0, "rock at %s faces outwards" % faces[part[0]].snappedf(0.1))
	check(rocks > 10, "%d rocks checked" % rocks)


## Whatever a cover point hides behind at waist height must also hide a crouched player's head.
func test_cover_hides_a_crouched_player() -> void:
	var tuning: MovementTuning = load("res://game/tuning/movement.tres") as MovementTuning
	check(tuning.crouch_height <= MovementTuning.LOW_COVER_HEIGHT - 0.08, "crouched hull fits under low cover")
	check(tuning.stand_eye_height >= MovementTuning.LOW_COVER_HEIGHT + 0.2, "a standing player sees over low cover")
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var covered: int = 0
	var exposed: PackedStringArray = []
	for node: Node in _group("cover_point"):
		var p: Vector3 = (node as Node3D).global_position
		var solid: Array[bool] = []
		for i: int in 16:
			var waist: Dictionary = _ray(space, p + Vector3.UP * 0.8, _dir(i), 1.5)
			solid.append(not waist.is_empty() and absf((waist["normal"] as Vector3).y) <= 0.5)
		for i: int in 16:
			# Only directions well inside the cover: a ray past the edge of a round rock says nothing.
			if not (solid[i] and solid[(i + 1) % 16] and solid[(i + 15) % 16]):
				continue
			covered += 1
			# The top of a crouched head, tested from where the body would be stopped by the cover.
			if _ray(space, p + Vector3.UP * tuning.crouch_height, _dir(i), 1.5 + 0.6).is_empty():
				exposed.append("%s dir %d" % [node.name, i])
	check(covered > 150, "cover points have cover next to them (%d rays)" % covered)
	check(exposed.is_empty(), "cover lower than a crouched head at: %s" % ", ".join(exposed.slice(0, 12)))


func _dir(i: int) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + dir * length, Layers.WORLD)
	return space.intersect_ray(query)
