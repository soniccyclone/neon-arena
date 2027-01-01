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

## How far around a place `get_level_around` looks, in squares: 3.5 m.
const AROUND: int = 7
## Parts of the map this far below the navmesh are not its floor.
const BELOW: float = 0.9

## Per square the lowest and highest place of the mesh in it, NOTHING where it does not cover all of the square, or more than one floor does.
var _levels: PackedVector2Array = []
## Per square: a ray down from anywhere above the second number meets something, and not below the first. NOTHING where that is not certain. Worked out
## from the faces of the map that a ray from above meets, and from the navmesh where these leave gaps.
var _floors: PackedVector2Array = []
## The same for all the squares within AROUND.
var _wide: PackedVector2Array = []
var _from_x: int = 0
var _from_z: int = 0
var _width: int = 0
var _depth: int = 0
var _task: int = -1
var _made: Array = []
## Raised when nobody wants the chart any more: a match that is left right after its start must not wait for it.
var _enough: Semaphore = Semaphore.new()
## Of which region this is the chart.
var _region: int = 0

## The chart that `begin` has begun last, for as long as a match holds it.
static var _begun: WeakRef = null


## While a match is loading: begins to chart `level`, so that the bots have it when they start. Hold on to the answer. Null if the level has no region, or
## more than one.
static func begin(level: Node) -> BotGround:
	var regions: Array[Node] = level.find_children("*", "NavigationRegion3D", true, false).filter(
			func(r: NavigationRegion3D) -> bool: return r.navigation_mesh != null)
	if regions.size() != 1:
		return null
	var ground: BotGround = BotGround.new()
	ground.survey(regions[0])
	_begun = weakref(ground)
	return ground


## The chart that was begun while loading, or an empty one.
static func get_begun() -> BotGround:
	var ground: BotGround = _begun.get_ref() as BotGround if _begun != null else null
	return ground if ground != null else BotGround.new()


## Begins to chart the navmesh of `region` and the floors around it, unless that has been done.
func survey(region: NavigationRegion3D) -> void:
	if _region == region.get_instance_id():
		return
	_forget()
	_region = region.get_instance_id()
	var mesh: NavigationMesh = region.navigation_mesh
	var polygons: Array[PackedInt32Array] = []
	for i: int in mesh.get_polygon_count():
		polygons.append(mesh.get_polygon(i))
	_task = WorkerThreadPool.add_task(_chart.bind(region.global_transform * mesh.get_vertices(), polygons, _collect(region), _made, _enough), false, "Chart of the ground for bots")


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0: # Too late to call anything of its own.
		_enough.post()
		WorkerThreadPool.wait_for_task_completion(_task)


## Of another map: what is there, and what is being made.
func _forget() -> void:
	if _task >= 0:
		_enough.post()
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_enough = Semaphore.new()
		_made = []
	_width = 0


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
		_floors = _made[2]
		_wide = _made[3]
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
	var level: Vector2 = _get_floor(_floors, place)
	return level.x > lowest and level.y < place.y + 1.0


## The lowest and highest floor within 3.5 m, if there is floor everywhere: there a ray down from above the highest meets something, and not below
## the lowest. Else NOTHING.
func get_level_around(place: Vector3) -> Vector2:
	return _get_floor(_wide, place)


func _get_floor(chart: PackedVector2Array, place: Vector3) -> Vector2:
	var x: int = floori(place.x / CELL) - _from_x
	var z: int = floori(place.z / CELL) - _from_z
	if x < 0 or z < 0 or x >= _width or z >= _depth:
		if _task >= 0:
			is_ready()
		return NOTHING
	return chart[z * _width + x]


## True: the nearest place of the navmesh is less than `reach` from `place`. False: unknown.
func is_on_mesh(place: Vector3, reach: float) -> bool:
	var level: Vector2 = get_level(place)
	return absf(level.x - place.y) < reach and absf(level.y - place.y) < reach


## Share of the squares that belong to the mesh at all for which the chart has an answer (tests).
func get_known_count() -> int:
	var count: int = 0
	for level: Vector2 in _floors:
		count += int(level.x > -INF)
	return count


## The triangles of everything of the map that is solid and never moves.
static func _collect(region: NavigationRegion3D) -> PackedVector3Array:
	var faces: PackedVector3Array = []
	var space: RID = region.get_world_3d().space
	for node: Node in region.get_tree().root.find_children("*", "CollisionShape3D", true, false):
		var shape: CollisionShape3D = node as CollisionShape3D
		var body: StaticBody3D = shape.get_parent() as StaticBody3D
		if body != null and body.collision_layer & Layers.WORLD != 0 and shape.shape is ConcavePolygonShape3D and not shape.disabled \
				and body.is_inside_tree() and body.get_world_3d().space == space:
			faces.append_array(shape.global_transform * (shape.shape as ConcavePolygonShape3D).get_faces())
	return faces


static func _chart(corners: PackedVector3Array, polygons: Array[PackedInt32Array], faces: PackedVector3Array, into: Array, enough: Semaphore) -> void:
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
		if _is_enough(enough):
			return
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
	var known: PackedVector2Array = _chart_floors(faces, frame, floors, levels, enough)
	if _is_enough(enough):
		return
	into.append(known)
	into.append(_widen(_widen(known, frame.size, 1), frame.size, frame.size.x))


## Stays raised.
static func _is_enough(enough: Semaphore) -> bool:
	if not enough.try_wait():
		return false
	enough.post()
	return true


## Per square the parts of the map that face up and cover all of it, from the lowest that belongs to the navmesh there upwards. Where they leave a gap,
## what the navmesh itself says.
static func _chart_floors(faces: PackedVector3Array, frame: Rect2i, floors: Dictionary[int, PackedVector3Array], levels: PackedVector2Array,
		enough: Semaphore) -> PackedVector2Array:
	var width: int = frame.size.x
	# The lowest navmesh in and beside each square.
	var lowest: Dictionary[int, float] = {}
	for cell: int in floors:
		for found: Vector3 in floors[cell]:
			for near: int in [cell, cell - 1, cell + 1, cell - width, cell + width, cell - width - 1, cell - width + 1, cell + width - 1, cell + width + 1]:
				lowest[near] = minf(lowest.get(near, INF), found.y)
	# Square -> [highest place, lowest place, outline] of what faces up there.
	var pieces: Dictionary[int, Array] = {}
	for i: int in range(0, faces.size(), 3):
		if _is_enough(enough):
			return []
		var a: Vector3 = faces[i]
		var b: Vector3 = faces[i + 1]
		var c: Vector3 = faces[i + 2]
		var normal: Vector3 = (c - a).cross(b - a)
		if normal.y < 0.02 * normal.length() or normal.y < 0.0001: # Down, or on edge. A face is solid from the side that its normal points to.
			continue
		var outline: PackedVector2Array = [Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)]
		var low: Vector2 = outline[0].min(outline[1]).min(outline[2])
		var high: Vector2 = outline[0].max(outline[1]).max(outline[2])
		var top: float = maxf(a.y, maxf(b.y, c.y))
		for z: int in range(maxi(floori(low.y / CELL) - frame.position.y, 0), mini(floori(high.y / CELL) - frame.position.y, frame.size.y - 1) + 1):
			for x: int in range(maxi(floori(low.x / CELL) - frame.position.x, 0), mini(floori(high.x / CELL) - frame.position.x, width - 1) + 1):
				var cell: int = z * width + x
				if top < lowest.get(cell, INF) - BELOW:
					continue
				for piece: PackedVector2Array in Geometry2D.intersect_polygons(outline, _get_square(x + frame.position.x, z + frame.position.y)):
					var least: float = INF
					var most: float = -INF
					for p: Vector2 in piece:
						var height: float = a.y - (normal.x * (p.x - a.x) + normal.z * (p.y - a.z)) / normal.y
						least = minf(least, height)
						most = maxf(most, height)
					if least > lowest[cell] - BELOW:
						if not pieces.has(cell):
							pieces[cell] = []
						pieces[cell].append([most, least, piece])
	var known: PackedVector2Array = []
	known.resize(levels.size())
	known.fill(NOTHING)
	for cell: int in lowest:
		if cell < 0 or cell >= levels.size():
			continue
		if _is_enough(enough):
			return []
		if levels[cell].x > -INF:
			known[cell] = levels[cell] + Vector2(-TOLERANCE, TOLERANCE)
		var there: Array = pieces.get(cell, [])
		there.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		var open: Array[PackedVector2Array] = [_get_square(cell % width + frame.position.x, cell / width + frame.position.y)]
		var level: Vector2 = Vector2(INF, -INF)
		for piece: Array in there:
			var left: Array[PackedVector2Array] = []
			for part: PackedVector2Array in open:
				for rest: PackedVector2Array in Geometry2D.clip_polygons(part, piece[2]):
					if absf(_get_area(rest)) > CELL * CELL * 0.0005:
						left.append(rest)
			open = left
			level = Vector2(minf(level.x, piece[1]), maxf(level.y, piece[0]))
			if open.is_empty():
				known[cell] = level + Vector2(-0.02, 0.02)
				break
	return known


## Lowest and highest of the squares up to AROUND before and behind each, `step` apart.
static func _widen(chart: PackedVector2Array, size: Vector2i, step: int) -> PackedVector2Array:
	var wide: PackedVector2Array = []
	wide.resize(chart.size())
	wide.fill(NOTHING)
	var along: int = size.x if step == 1 else size.y
	var across: int = size.y if step == 1 else size.x
	for row: int in across:
		var start: int = row * (size.x if step == 1 else 1)
		for i: int in range(AROUND, along - AROUND):
			var level: Vector2 = Vector2(INF, -INF)
			for k: int in range(i - AROUND, i + AROUND + 1):
				var one: Vector2 = chart[start + k * step]
				if one.x == -INF:
					level = NOTHING
					break
				level = Vector2(minf(level.x, one.x), maxf(level.y, one.y))
			wide[start + i * step] = level
	return wide


static func _get_square(x: int, z: int) -> PackedVector2Array:
	return [Vector2(x, z) * CELL, Vector2(x + 1, z) * CELL, Vector2(x + 1, z + 1) * CELL, Vector2(x, z + 1) * CELL]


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
			var square: PackedVector2Array = _get_square(x, z)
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
