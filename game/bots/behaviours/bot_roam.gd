class_name BotRoam
extends BotBehaviour
## Nobody in sight: travel between points in the bot's lane, either holding its own half or pushing
## into contested ground, and keep watch at each. Drawn to places where teammates reported enemies
## and, for the less bold, to company. In the CLOSE role it goes round instead: up an outer lane, step by step past the enemy's line, then
## in from the side, lying in wait at some of the points.

const SIDESTEP_SEC: float = 0.6
## Steps of a flanker, as a share of the way between the spawns; where it starts, and where it turns in.
const FLANK_STEP: float = 0.17
const FLANK_FROM: float = 0.3
const FLANK_TO: float = 0.72
## How far sidesteps may take a bot on watch from its point before it walks back.
const WATCH_RADIUS: float = 2.5

## Set by `Perf`, see there.
static var perf_deep: bool = false
static var perf_core: RefCounted

var _point: int = -1
var _linger_until: float = 0.0
var _arrived: bool = false
var _recent: PackedInt32Array = []
var _glance: float = 0.0
var _next_glance: float = 0.0
var _next_sidestep: float = 0.0
var _side: float = 1.0
var _sidestep: Vector3 = Vector3.ZERO
## A flanker that has got round: comes in from behind.
var _turned_in: bool = false
var _ambush: bool = false
var _flanking: bool = false


func get_label() -> String:
	return "roam"


func is_calm() -> bool:
	return true


func score() -> float:
	return 1.0


func enter() -> void:
	_point = -1
	_arrived = false
	_next_sidestep = 0.0
	_sidestep = Vector3.ZERO


func exit() -> void:
	brain.world.release(brain.id)


## On its way round, not just waiting for its turn.
func is_flanking() -> bool:
	return _flanking


## Where it was going no longer matters: the next decision picks another place.
func forget_trip() -> void:
	_point = -1
	_turned_in = false
	_flanking = false


func think() -> void:
	brain.gun.tend()
	if brain.nav.failed:
		if _point >= 0 and brain.nav.agent.is_navigation_finished() and brain.character.is_on_floor():
			brain.world.bad_points[_point] = true
		_point = -1
	if _point < 0:
		if brain.may_search():
			if perf_deep: perf_core.enter(PerfZones.Id.PLACE)
			_pick_point()
			if perf_deep: perf_core.leave()
		return
	if brain.nav.has_arrived() and not _arrived:
		_arrived = true
		_next_sidestep = 0.0
		_linger_until = brain.now + brain.personality.patience * brain.rng.randf() * brain.tuning.roam_linger_sec
		_ambush = false
		if _flanking:
			_ambush = brain.rng.randf() < brain.tuning.ambush_chance
			_linger_until = brain.now + (brain.rng.randf_range(0.5, 1.0) * brain.tuning.ambush_sec if _ambush else 0.0)
	if _arrived and (brain.now >= _linger_until or (_flanking and brain.was_hurt_recently(0.5))) and brain.may_search():
		if perf_deep: perf_core.enter(PerfZones.Id.PLACE)
		_pick_point()
		if perf_deep: perf_core.leave()


func tick(_delta: float) -> void:
	if brain.now >= _next_glance:
		_next_glance = brain.now + brain.rng.randf_range(0.7, 2.0)
		_glance = brain.rng.randf_range(-1.0, 1.0) * (2.2 if _arrived else 0.6)
	var watching: bool = _arrived and brain.nav.distance_left() < WATCH_RADIUS
	brain.move = Vector3.ZERO if watching else brain.nav.follow()
	if brain.move == Vector3.ZERO:
		_keep_watch()
		return
	if brain.nav.distance_left() > (brain.tuning.role_sprint_distance if _flanking else brain.tuning.sprint_min_distance):
		brain.sprint_to_travel()
	if _flanking and brain.was_hurt_recently(1.5):
		brain.sprint = true
	brain.aim.look_along(brain.move.rotated(Vector3.UP, _glance * (0.5 if brain.sprint else 1.0)))


## Face the enemy side, looking about, and shift now and then so as not to be a statue.
func _keep_watch() -> void:
	var front: Vector3 = brain.world.get_front(brain.character.team)
	if _flanking:
		var me: Vector3 = brain.character.get_global_position()
		var seen: BotWorld.Sighting = brain.world.get_sighting_ahead(brain.character.team, me, front, brain.tuning.sighting_sec)
		brain.aim.look_along(brain.flat_direction_to(seen.position) if seen != null else front.rotated(Vector3.UP, _glance * 0.45))
		brain.crouch = _ambush
		return
	brain.aim.look_along(front.rotated(Vector3.UP, _glance * 0.45))
	if brain.now >= _next_sidestep:
		_next_sidestep = brain.now + brain.rng.randf_range(1.8, 3.6)
		_sidestep = Vector3.ZERO
		# The first open direction, starting with the side not taken last time.
		_side = -_side
		for turn: float in [0.5, -0.5, 0.0, 1.0]:
			var step: Vector3 = front.rotated(Vector3.UP, turn * _side * PI)
			if brain.nav.is_walkable(step, 1.3):
				_sidestep = step
				break
		if _sidestep == Vector3.ZERO:
			_linger_until = minf(_linger_until, brain.now + 2.0) # Boxed in: do not stay long.
	elif brain.now > _next_sidestep - SIDESTEP_SEC:
		brain.move = _sidestep


func _pick_point() -> void:
	var world: BotWorld = brain.world
	var tuning: BotTuning = brain.tuning
	var me: Vector3 = brain.character.get_global_position()
	var team: int = brain.character.team
	var friends: Vector3 = brain.get_friends_centre()
	# Contested ground: from midfield into the enemy half, but not into the enemy spawn.
	var wanted_depth: float = 0.42 + 0.25 * brain.personality.aggression
	if brain.rng.randf() > brain.skill.push_chance * (0.6 + 0.8 * brain.personality.aggression):
		wanted_depth = brain.rng.randf_range(tuning.hold_depth_min, tuning.hold_depth_max)
	# A flanker whose turn it is not holds its outer lane like the others.
	var flanking: bool = brain.role == BotRole.Kind.CLOSE and world.squads[team].may_raid(brain)
	var edge: float = 0.08 if brain.lane == 0 else 0.92
	_flanking = flanking
	if flanking:
		wanted_depth = _get_flank_depth()
	else:
		_turned_in = false
	var best: int = -1
	var best_score: float = -INF
	var fresh: Array[BotWorld.Sighting] = []
	for s: BotWorld.Sighting in world.get_sightings(team):
		if Game.time_elapsed - s.time < tuning.sighting_sec and (_turned_in or world.get_lane_at(s.position) == brain.lane):
			fresh.append(s)
	# Read once: there are some hundred points on a map.
	var id: int = brain.id
	var lane: int = brain.lane
	var rng: RandomNumberGenerator = brain.rng
	var points: PackedVector3Array = world.points
	var depths: PackedFloat32Array = world.depth_of
	var nearest: float = tuning.roam_min_distance
	var farthest: float = tuning.roam_max_distance
	var lane_discipline: float = tuning.lane_discipline
	var flank_discipline: float = tuning.flank_discipline
	var pull: float = tuning.sighting_pull
	var company: float = 1.0 - brain.personality.aggression
	var depth_weight: float = 8.0 if flanking else 4.0
	var seen_at: PackedVector3Array = []
	var freshness: Array[float] = []
	for s: BotWorld.Sighting in fresh:
		seen_at.append(s.position)
		freshness.append(1.0 - (Game.time_elapsed - s.time) / tuning.sighting_sec)
	var claims: Dictionary[int, int] = world.claims
	var bad_points: Dictionary[int, bool] = world.bad_points
	for i: int in points.size():
		var p: Vector3 = points[i]
		var distance: float = me.distance_to(p)
		if distance < nearest * 0.4 or claims.get(i, id) != id or bad_points.has(i) or _recent.has(i):
			continue
		var depth: float = depths[i] if team == 0 else 1.0 - depths[i]
		var value: float = rng.randf() * 1.2
		if not flanking:
			value -= absf(world.lane_of[i] - lane) * lane_discipline
		elif not _turned_in:
			value -= absf(world.across_of[i] - edge) * flank_discipline
		value -= absf(depth - wanted_depth) * depth_weight
		if depth > 0.85:
			value -= 3.0
		value -= maxf(0.0, distance - farthest) * 0.05
		value -= maxf(0.0, nearest - distance) * 0.15
		for k: int in freshness.size():
			value += pull * maxf(0.0, 1.0 - seen_at[k].distance_to(p) / 18.0) * freshness[k]
		if not flanking:
			value += company * maxf(0.0, 1.0 - friends.distance_to(p) / 20.0)
		if value > best_score:
			best_score = value
			best = i
	_arrived = false
	_point = best
	if best < 0:
		_recent.clear()
		return
	_recent.append(best)
	if _recent.size() > mini(5, world.points.size() / 4):
		_recent.remove_at(0)
	world.claim(best, brain.id)
	brain.nav.go_to(world.points[best])


## The next step of the way round; once past the enemy's line, back towards the middle through the ground where they hold, then the
## other side.
func _get_flank_depth() -> float:
	var depth: float = brain.get_depth(brain.character.get_global_position())
	if _turned_in:
		if depth < FLANK_TO - FLANK_STEP:
			_turned_in = false
			brain.lane = brain.world.squads[brain.character.team].pick_flank(brain)
	elif depth > FLANK_TO - 0.04:
		_turned_in = true
	if _turned_in:
		return depth - FLANK_STEP
	return clampf(depth + FLANK_STEP, FLANK_FROM, FLANK_TO)
