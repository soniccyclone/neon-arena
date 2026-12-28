class_name BotWorld
extends RefCounted
## Knowledge shared by all bots of a map: tactical points sorted into three lanes, who has claimed
## which point, gunfire bookkeeping, and per-team sightings. Lives as long as any brain holds it.

const LANES: int = 3
## With fewer cover markers than this, random navmesh points are added.
const MIN_POINTS: int = 16
const RANDOM_POINTS: int = 40
const MAX_SIGHTINGS: int = 6

static var _shared: WeakRef = null


class Ear:
	var shots: int = 0
	var life: int = 0


class Sighting:
	var position: Vector3
	var time: float


var points: PackedVector3Array = []
var lane_of: PackedInt32Array = []
## 0 at team 0's spawn, 1 at team 1's.
var depth_of: PackedFloat32Array = []
## Point index -> instance id of the bot using it.
var claims: Dictionary[int, int] = {}
## Points that turned out to be unreachable.
var bad_points: Dictionary[int, bool] = {}

## Which bot is on its way to a pickup, one per team: see `_pickup_key`.
var _pickup_claims: Dictionary[int, int] = {}
var _noise: Dictionary[int, Ear] = {}
var _lane_votes: Dictionary[int, Vector2i] = {}
var _sightings: Array[Array] = [[], []]
var _across: Vector3 = Vector3.FORWARD
var _axis: Vector3 = Vector3.RIGHT
var _across_from: float = 0.0
var _across_size: float = 1.0
var _nav_iteration: int = -1


static func acquire() -> BotWorld:
	var world: BotWorld = _shared.get_ref() as BotWorld if _shared != null else null
	if world == null:
		world = BotWorld.new()
		_shared = weakref(world)
	return world


func _init() -> void:
	Game.character_registered.connect(_listen)
	Game.character_unregistered.connect(_forget)
	Game.match_state_changed.connect(_on_match_state_changed)
	for c: Character in Game.characters:
		_listen(c)


## Builds the point list once the navigation map is ready. Returns false until then.
func prepare(tree: SceneTree, map: RID) -> bool:
	if not points.is_empty():
		return true
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return false
	var iteration: int = NavigationServer3D.map_get_iteration_id(map)
	if iteration == _nav_iteration:
		return false
	_nav_iteration = iteration
	var home: Array[Vector3] = [_centroid(tree, &"spawn_team0"), _centroid(tree, &"spawn_team1")]
	var found: PackedVector3Array = []
	var markers: Array[Node] = tree.get_nodes_in_group(&"cover_point")
	for node: Node in markers:
		var at: Vector3 = (node as Node3D).global_position
		var on_mesh: Vector3 = NavigationServer3D.map_get_closest_point(map, at)
		if on_mesh.distance_to(at) < 1.5:
			found.append(on_mesh)
	if found.is_empty() and not markers.is_empty():
		return false # The map has synced, but not with this level's region yet.
	if found.size() < MIN_POINTS:
		_add_random_points(map, found, home[0])
	_classify(found, home)
	return not points.is_empty()


func noise_of(c: Character) -> Ear:
	var id: int = c.get_instance_id()
	if not _noise.has(id):
		_listen(c)
	return _noise[id]


# --- Points -------------------------------------------------------------------------------------

func get_lane_at(position: Vector3) -> int:
	return clampi(int((position.dot(_across) - _across_from) / _across_size * LANES), 0, LANES - 1)


## Flat direction from `team`'s spawn towards the enemy's.
func get_front(team: int) -> Vector3:
	return _axis if team == 0 else -_axis


func claim(point: int, bot: int) -> void:
	release(bot)
	if point >= 0:
		claims[point] = bot


func release(bot: int) -> void:
	var key: Variant = claims.find_key(bot)
	if key != null:
		claims.erase(key)


func is_free(point: int, bot: int) -> bool:
	return not bad_points.has(point) and claims.get(point, bot) == bot


func claim_pickup(pickup: WeaponPickup, team: int, bot: int) -> void:
	release_pickups(bot)
	_pickup_claims[_pickup_key(pickup, team)] = bot


func release_pickups(bot: int) -> void:
	var key: Variant = _pickup_claims.find_key(bot)
	if key != null:
		_pickup_claims.erase(key)


func is_pickup_free(pickup: WeaponPickup, team: int, bot: int) -> bool:
	return _pickup_claims.get(_pickup_key(pickup, team), bot) == bot


func _pickup_key(pickup: WeaponPickup, team: int) -> int:
	return pickup.get_instance_id() * Game.TEAM_COUNT + team


## The lane with the fewest teammates; ties are broken at random.
func join_lane(bot: int, team: int, rng: RandomNumberGenerator) -> int:
	_lane_votes.erase(bot)
	var counts: Array[float] = [0.0, 0.0, 0.0]
	for vote: Vector2i in _lane_votes.values():
		if vote.x == team:
			counts[vote.y] += 1.0
	var best: int = 0
	for lane: int in LANES:
		counts[lane] += rng.randf()
		if counts[lane] < counts[best]:
			best = lane
	_lane_votes[bot] = Vector2i(team, best)
	return best


func leave(bot: int) -> void:
	release(bot)
	release_pickups(bot)
	_lane_votes.erase(bot)


# --- Team radio ---------------------------------------------------------------------------------

## Tells the team roughly where an enemy is.
func report(team: int, position: Vector3) -> void:
	var list: Array = _sightings[team]
	for s: Sighting in list:
		if s.position.distance_squared_to(position) < 64.0:
			s.position = position
			s.time = Game.time_elapsed
			return
	var sighting: Sighting = Sighting.new() if list.size() < MAX_SIGHTINGS else list.pop_front()
	sighting.position = position
	sighting.time = Game.time_elapsed
	list.append(sighting)


func get_sightings(team: int) -> Array:
	return _sightings[team]


# --- Internals ----------------------------------------------------------------------------------

func _listen(c: Character) -> void:
	var id: int = c.get_instance_id()
	if _noise.has(id):
		return
	_noise[id] = Ear.new()
	c.fired.connect(_on_fired.bind(id))
	c.shockwave_released.connect(func(_w: WeaponInstance, _at: Vector3, _v: Array[Character]) -> void: _noise[id].shots += 1)
	c.respawned.connect(_on_respawned.bind(id))


func _on_fired(_weapon: WeaponInstance, _shot: ShotResult, id: int) -> void:
	_noise[id].shots += 1


func _on_respawned(id: int) -> void:
	_noise[id].life += 1


func _forget(c: Character) -> void:
	# The entry stays valid for a character that is only being reparented; it is a few bytes.
	leave(c.get_instance_id())


func _on_match_state_changed(_state: Game.MatchState) -> void:
	_sightings = [[], []]


func _centroid(tree: SceneTree, group: StringName) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	var nodes: Array[Node] = tree.get_nodes_in_group(group)
	for node: Node in nodes:
		sum += (node as Node3D).global_position
	return sum / maxf(1.0, nodes.size())


func _add_random_points(map: RID, found: PackedVector3Array, from: Vector3) -> void:
	for i: int in RANDOM_POINTS:
		var p: Vector3 = NavigationServer3D.map_get_random_point(map, 1, true)
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, from, p, true)
		if not path.is_empty() and path[-1].distance_to(p) < 0.5:
			found.append(p)


func _classify(found: PackedVector3Array, home: Array[Vector3]) -> void:
	var axis: Vector3 = home[1] - home[0]
	axis.y = 0.0
	var length: float = axis.length()
	axis = axis / length if length > 1.0 else Vector3.RIGHT
	_axis = axis
	_across = Vector3(-axis.z, 0.0, axis.x)
	var low: float = INF
	var high: float = -INF
	for p: Vector3 in found:
		low = minf(low, p.dot(_across))
		high = maxf(high, p.dot(_across))
	_across_from = low
	_across_size = maxf(0.01, high - low)
	for p: Vector3 in found:
		points.append(p)
		lane_of.append(get_lane_at(p))
		depth_of.append(clampf((p - home[0]).dot(axis) / maxf(1.0, length), 0.0, 1.0))
