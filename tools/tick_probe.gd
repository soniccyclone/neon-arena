extends RefCounted
## What `tools/tick_profile.gd` writes into the scripts it measures: a stack of stamps, so that a function's own time and that of what it
## calls are kept apart, and stand-ins for the engine calls worth counting. Not used by the game.

static var names: PackedStringArray = []
static var totals: PackedInt64Array = []
static var own: PackedInt64Array = []
static var calls: PackedInt32Array = []
## The longest single call.
static var worst: PackedInt64Array = []
## Measured calls made directly by each.
static var inner_calls: PackedInt32Array = []

static var _depth: int = 0
static var _ids: PackedInt32Array = []
static var _began: PackedInt64Array = []
static var _inner: PackedInt64Array = []


static func add(name: String) -> int:
	names.append(name)
	if _ids.is_empty():
		_ids.resize(256)
		_began.resize(256)
		_inner.resize(256)
	clear()
	return names.size() - 1


static func clear() -> void:
	totals.resize(names.size())
	totals.fill(0)
	own.resize(names.size())
	own.fill(0)
	worst.resize(names.size())
	worst.fill(0)
	calls.resize(names.size())
	calls.fill(0)
	inner_calls.resize(names.size())
	inner_calls.fill(0)


static func enter(id: int) -> void:
	inner_calls[_ids[_depth]] += 1
	_depth += 1
	_ids[_depth] = id
	_inner[_depth] = 0
	_began[_depth] = Time.get_ticks_usec()


static func leave() -> void:
	var spent: int = Time.get_ticks_usec() - _began[_depth]
	var id: int = _ids[_depth]
	totals[id] += spent
	own[id] += spent - _inner[_depth]
	calls[id] += 1
	if spent > worst[id]:
		worst[id] = spent
	_depth -= 1
	_inner[_depth] += spent


# --- Engine calls, in the order of `ENGINE_CALLS` -------------------------------------------------

const ENGINE_CALLS: Array[String] = ["move_and_slide", "test_move", "intersect_ray", "intersect_shape", "cast_motion", "get_next_path_position",
		"map_get_closest_point"]


static func move_and_slide(body: CharacterBody3D) -> bool:
	enter(1)
	var result: bool = body.move_and_slide()
	leave()
	return result


static func test_move(body: PhysicsBody3D, from: Transform3D, motion: Vector3, hit: KinematicCollision3D = null) -> bool:
	enter(2)
	var result: bool = body.test_move(from, motion, hit)
	leave()
	return result


static func intersect_ray(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D) -> Dictionary:
	enter(3)
	var result: Dictionary = space.intersect_ray(query)
	leave()
	return result


static func intersect_shape(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, most: int = 32) -> Array[Dictionary]:
	enter(4)
	var result: Array[Dictionary] = space.intersect_shape(query, most)
	leave()
	return result


static func cast_motion(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D) -> PackedFloat32Array:
	enter(5)
	var result: PackedFloat32Array = space.cast_motion(query)
	leave()
	return result


static func get_next_path_position(agent: NavigationAgent3D) -> Vector3:
	enter(6)
	var result: Vector3 = agent.get_next_path_position()
	leave()
	return result


static func map_get_closest_point(server: Object, map: RID, to: Vector3) -> Vector3:
	enter(7)
	var result: Vector3 = server.map_get_closest_point(map, to)
	leave()
	return result
