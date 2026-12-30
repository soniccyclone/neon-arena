class_name BotGround
extends RefCounted
## Where the floor goes on in every direction: a chart of the navmesh in small squares, made once per map on a worker thread. It answers the question
## that bots ask in every tick, whether there is ground ahead, for the middle of the map, where a ray down would only say yes. It never says
## "there is none", only "I do not know" (at edges, walls and stairs, between floors, while it is being made): then the ray is asked as before.

const CELL: float = 0.5
## The floor is at most this far above or below the navmesh, which cuts across kerbs.
const TOLERANCE: float = 0.65
const NOTHING: Vector2 = Vector2(-INF, INF)
## Parts of the mesh within this height of each other belong to one floor.
const SAME_FLOOR: float = 0.3

## Per square the lowest and highest place of the mesh in it, NOTHING where it does not cover all of the square, or more than one floor does.
var _levels: PackedVector2Array = []
var _from_x: int = 0
var _from_z: int = 0
var _width: int = 0
var _depth: int = 0
var _task: int = -1
var _made: Array = []


## Begins to chart the navmesh of `region`.
func survey(region: NavigationRegion3D) -> void:
	var mesh: NavigationMesh = region.navigation_mesh
	var polygons: Array[PackedInt32Array] = []
	for i: int in mesh.get_polygon_count():
		polygons.append(mesh.get_polygon(i))
	_task = WorkerThreadPool.add_task(_chart.bind(region.global_transform * mesh.get_vertices(), polygons, _made), false, "Chart of the ground for bots")


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


## Whether the chart is there. Waits for it if `now`.
func is_ready(now: bool = false) -> bool:
	if _task >= 0 and (now or WorkerThreadPool.is_task_completed(_task)):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_levels = _made[0]
		_from_x = _made[1].position.x
		_from_z = _made[1].position.y
		_width = _made[1].size.x
		_depth = _made[1].size.y
		_made = []
	return _width > 0


## Lowest and highest place of the navmesh in the square around `place`, if it has just one floor there and covers all of the square. Else NOTHING.
func get_level(place: Vector3) -> Vector2:
	var x: int = floori(place.x / CELL) - _from_x
	var z: int = floori(place.z / CELL) - _from_z
	if x < 0 or z < 0 or x >= _width or z >= _depth:
		if _task >= 0:
			is_ready()
		return NOTHING
	return _levels[z * _width + x]


## True: a ray down from a metre above `place` meets something, and not lower than `lowest`. False: unknown.
func is_floor_below(place: Vector3, lowest: float) -> bool:
	var level: Vector2 = get_level(place)
	return level.x - TOLERANCE > lowest and level.y + TOLERANCE < place.y + 1.0


## True: the nearest place of the navmesh is less than `reach` from `place`. False: unknown.
func is_on_mesh(place: Vector3, reach: float) -> bool:
	var level: Vector2 = get_level(place)
	return absf(level.x - place.y) < reach and absf(level.y - place.y) < reach


## Share of the squares that belong to the mesh at all for which the chart has an answer (tests).
func get_known_count() -> int:
	var count: int = 0
	for level: Vector2 in _levels:
		count += int(level.x > -INF)
	return count


static func _chart(corners: PackedVector3Array, polygons: Array[PackedInt32Array], into: Array) -> void:
	var low: Vector2 = Vector2(INF, INF)
	var high: Vector2 = Vector2(-INF, -INF)
	for corner: Vector3 in corners:
		low = low.min(Vector2(corner.x, corner.z))
		high = high.max(Vector2(corner.x, corner.z))
	var frame: Rect2i = Rect2i()
	if not corners.is_empty():
		frame.position = Vector2i((low / CELL).floor())
		frame.size = Vector2i((high / CELL).floor()) - frame.position + Vector2i.ONE
	# Per square its floors: covered area, lowest, highest.
	var floors: Dictionary[int, PackedVector3Array] = {}
	for polygon: PackedInt32Array in polygons:
		_add(corners, polygon, frame, floors)
	var levels: PackedVector2Array = []
	levels.resize(frame.size.x * frame.size.y)
	levels.fill(NOTHING)
	for cell: int in floors:
		var found: PackedVector3Array = floors[cell]
		if found.size() == 1 and found[0].x > CELL * CELL * 0.999:
			levels[cell] = Vector2(found[0].y, found[0].z)
	into.append(levels)
	into.append(frame)


static func _add(corners: PackedVector3Array, polygon: PackedInt32Array, frame: Rect2i, floors: Dictionary[int, PackedVector3Array]) -> void:
	var outline: PackedVector2Array = []
	var low: Vector2 = Vector2(INF, INF)
	var high: Vector2 = Vector2(-INF, -INF)
	for i: int in polygon:
		var corner: Vector2 = Vector2(corners[i].x, corners[i].z)
		outline.append(corner)
		low = low.min(corner)
		high = high.max(corner)
	var lowest: float = INF
	var highest: float = -INF
	for i: int in polygon:
		lowest = minf(lowest, corners[i].y)
		highest = maxf(highest, corners[i].y)
	var from: Vector2i = Vector2i((low / CELL).floor())
	var to: Vector2i = Vector2i((high / CELL).floor())
	for z: int in range(from.y, to.y + 1):
		for x: int in range(from.x, to.x + 1):
			var square: PackedVector2Array = [Vector2(x, z) * CELL, Vector2(x + 1, z) * CELL, Vector2(x + 1, z + 1) * CELL, Vector2(x, z + 1) * CELL]
			var area: float = 0.0
			var bottom: float = INF
			var top: float = -INF
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(outline, square):
				area += absf(_get_area(piece))
				for point: Vector2 in piece:
					var height: float = clampf(_get_height(corners, polygon, point), lowest, highest)
					bottom = minf(bottom, height)
					top = maxf(top, height)
			if area > 0.0:
				_add_floor(floors, (z - frame.position.y) * frame.size.x + x - frame.position.x, area, bottom, top)


static func _add_floor(floors: Dictionary[int, PackedVector3Array], cell: int, area: float, bottom: float, top: float) -> void:
	var found: PackedVector3Array = floors.get(cell, PackedVector3Array())
	for i: int in range(found.size() - 1, -1, -1): # What this piece joins together becomes one.
		if bottom < found[i].z + SAME_FLOOR and top > found[i].y - SAME_FLOOR:
			area += found[i].x
			bottom = minf(bottom, found[i].y)
			top = maxf(top, found[i].z)
			found.remove_at(i)
	found.append(Vector3(area, bottom, top))
	floors[cell] = found


static func _get_area(outline: PackedVector2Array) -> float:
	var twice: float = 0.0
	for i: int in outline.size():
		twice += outline[i - 1].cross(outline[i])
	return twice * 0.5


## Of the polygon at `point`, by the triangle of its fan that holds it.
static func _get_height(corners: PackedVector3Array, polygon: PackedInt32Array, point: Vector2) -> float:
	var a: Vector3 = corners[polygon[0]]
	var best: float = a.y
	var best_off: float = INF
	for i: int in range(2, polygon.size()):
		var ab: Vector3 = corners[polygon[i - 1]] - a
		var ac: Vector3 = corners[polygon[i]] - a
		var size: float = ab.x * ac.z - ab.z * ac.x
		if absf(size) < 0.000001:
			continue
		var to: Vector2 = point - Vector2(a.x, a.z)
		var u: float = (to.x * ac.z - to.y * ac.x) / size
		var v: float = (ab.x * to.y - ab.z * to.x) / size
		var off: float = maxf(maxf(-u, -v), u + v - 1.0) # How far outside of this triangle.
		if off < best_off:
			best_off = off
			best = a.y + ab.y * u + ac.y * v
	return best
