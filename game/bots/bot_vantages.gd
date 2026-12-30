class_name BotVantages
extends RefCounted
## The `vantage_point` markers of the map: places for bots with a long-range weapon, each with a view (-Z). One bot of a team at a
## time, and after somebody left or died there the team leaves it alone for a while. Maps without markers simply have none.

## A point that looks back towards the team's own side (more than this against its way forward) is the other team's.
const BACKWARDS: float = -0.3
## Farther than this from the navmesh, a marker is of no use.
const OFF_MESH: float = 1.0

var points: PackedVector3Array = []
## Flat directions of view.
var facings: PackedVector3Array = []
var names: Array[StringName] = []
## 0 for the lowest point of the map's, 1 for the highest.
var height_of: PackedFloat32Array = []
var bad_points: Dictionary[int, bool] = {}

## Per team: point -> instance id of the bot that has it.
var _claims: Array[Dictionary] = [{}, {}]
## Per team: point -> `Game.time_elapsed` until which nobody goes there, and when somebody last had it.
var _rests: Array[Dictionary] = [{}, {}]
var _last_used: Array[Dictionary] = [{}, {}]


func add(at: Vector3, facing: Vector3, label: StringName) -> void:
	points.append(at)
	facing.y = 0.0
	facings.append(facing.normalized())
	names.append(label)
	var low: float = INF
	var high: float = -INF
	for p: Vector3 in points:
		low = minf(low, p.y)
		high = maxf(high, p.y)
	height_of.resize(points.size())
	for i: int in points.size():
		height_of[i] = (points[i].y - low) / maxf(1.0, high - low)


func claim(point: int, team: int, bot: int) -> void:
	release(team, bot)
	_claims[team][point] = bot


## Gives the point back; the team stays away from it for `rest_sec`.
func release(team: int, bot: int, rest_sec: float = 0.0) -> void:
	var key: Variant = _claims[team].find_key(bot)
	if key == null:
		return
	_claims[team].erase(key)
	_last_used[team][key] = Game.time_elapsed
	if rest_sec > 0.0:
		_rests[team][key] = Game.time_elapsed + rest_sec


## The point that a bot has, or -1.
func get_claimed(team: int, bot: int) -> int:
	var key: Variant = _claims[team].find_key(bot)
	return key if key != null else -1


func is_free(point: int, team: int, bot: int) -> bool:
	return not bad_points.has(point) and _claims[team].get(point, bot) == bot and _rests[team].get(point, -INF) <= Game.time_elapsed


## Seconds since a teammate was there; INF if none has been yet.
func get_unused_sec(point: int, team: int) -> float:
	return Game.time_elapsed - _last_used[team].get(point, -INF)


## Whether the view of a point is any good to a team that comes from the direction opposite to `front`.
func suits(point: int, front: Vector3) -> bool:
	return facings[point].dot(front) > BACKWARDS


## A new match: the clock starts again.
func reset() -> void:
	_rests = [{}, {}]
	_last_used = [{}, {}]
