class_name BotNav
extends RefCounted
## Path following on a NavigationAgent3D plus teammate separation and stuck recovery.
## Produces a wish direction; the brain writes it into the intent.

const SIDESTEP_SEC: float = 0.45
## Walking bots look this far ahead of themselves for the edge of the map: seconds at their speed, plus metres in the wished direction.
const EDGE_SEC: float = 0.22
const EDGE_METRES: float = 0.35
## Farther than this from the next corner of its path, a bot heads for it for so long before it asks for the corner again.
const CORNER_NEAR: float = 1.2
const CORNER_SEC: float = 0.1
## In the middle of the map, slower than this, it need not look for edges again for so long: even in a sprint what it looks at stays within
## `BotGround.AROUND`, 0.1 s x 9.5 m/s + EDGE_SEC x 9.5 m/s + EDGE_METRES.
const CALM_SPEED: float = 9.6
const CALM_SEC: float = 0.1
## Farther than this from the navmesh, with a deadly drop in the way, a bot has to jump to get back: it was thrown onto a boat, say.
const MAROONED_METRES: float = 1.0
const LEAP_SPEED: float = 4.5
## An enemy from another machine is not solid (`Character.follow`). Bots keep this far from its middle all the same, a little more than two
## hulls side by side: from inside each other neither can hit with a gun.
const BODY_GAP: float = 0.9
## Those nearer than this are watched, looking for them ten times a second.
const BODY_WATCH: float = 4.0

## Set by `Perf`, see there.
static var perf_deep: bool = false
static var perf_counting: bool = false
static var perf_asks: bool = false
static var perf_core: RefCounted

var agent: NavigationAgent3D
var vault: BotVault
var goal: Vector3
var has_goal: bool = false
## The goal turned out to be unreachable or the bot could not get there.
var failed: bool = false
## Times the recovery kicked in during this bot's lifetime (tests, debugging).
var stuck_count: int = 0

var _brain: BotBrain
var _me: Character
var _tolerance: float = 0.8
## The brain knows that the goal has been reached.
var _told: bool = false
## The corner it is heading for, and when to ask for it again (`PerfSwitches.bots_think_when_due`).
var _corner: Vector3
var _corner_until: float = 0.0
var _check_at: float = 0.0
var _check_from: Vector3
var _strikes: int = 0
var _sidestep_until: float = 0.0
var _sidestep: Vector3
var _separation: Vector3
var _next_separation: float = 0.0
## The nearest enemy who is not solid, or null.
var _ghost: Character = null
var _next_ghost: float = 0.0
## Tick in which the behaviour last asked for the way.
var _followed_at: float = -1.0
## Thrown by a shockwave at this time and not yet back on the ground, or negative.
var _thrown_at: float = -1.0
## Jumping across a drop to get back to the navmesh.
var _leaping: bool = false
## Height of the ground it last stood on.
var _ground: float = 0.0
## Until then it cannot get near an edge as long as it stands on ground between these heights, if there are any.
var _ashore_until: float = 0.0
var _ashore_low: float = 0.0
var _ashore_high: float = 0.0
var _down: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


func _init(brain: BotBrain) -> void:
	_brain = brain
	_me = brain.character
	_down.collision_mask = Layers.WORLD
	agent = NavigationAgent3D.new()
	agent.name = "BotNavAgent"
	agent.path_desired_distance = 0.55
	agent.target_desired_distance = 0.5
	agent.path_max_distance = 2.5
	agent.path_height_offset = 0.0
	agent.avoidance_enabled = false
	agent.debug_enabled = BotBrain.debug
	brain.character.add_child(agent)
	vault = BotVault.new(brain)


func dispose() -> void:
	if is_instance_valid(agent):
		agent.queue_free()


func reset() -> void:
	stop()
	_strikes = 0
	_sidestep_until = 0.0
	_separation = Vector3.ZERO
	_thrown_at = -1.0
	_leaping = false
	_ashore_until = 0.0
	_ghost = null
	vault.reset()


## The bot is flying and will land somewhere off its path.
func on_thrown() -> void:
	_ashore_until = 0.0
	_thrown_at = _brain.now
	vault.abort()


func go_to(point: Vector3, tolerance: float = 0.8) -> void:
	_tolerance = tolerance
	if has_goal and goal.distance_squared_to(point) < 0.25:
		return
	if has_goal and goal.distance_squared_to(point) > 9.0:
		vault.cancel() # An enemy on the move is still behind the same cover; this is somewhere else.
	goal = point
	has_goal = true
	_told = false
	failed = false
	_strikes = 0
	_plan()


## Has the agent look for a way from here to the goal.
func _plan() -> void:
	agent.target_position = goal
	_corner_until = 0.0


func stop() -> void:
	has_goal = false
	failed = false
	vault.cancel()


func has_arrived() -> bool:
	return has_goal and _me.get_global_position().distance_to(goal) < _tolerance + 0.3


## The last check found the bot pushing without getting anywhere.
func is_stuck() -> bool:
	return _strikes > 0


func distance_left() -> float:
	return _me.get_global_position().distance_to(goal) if has_goal else 0.0


## Flat direction towards the next path corner, or zero. Takes the jump over low cover where that is shorter.
func follow() -> Vector3:
	if perf_deep and _brain.fast == null:
		perf_core.enter(PerfZones.Id.FOLLOW)
		var way: Vector3 = _follow()
		perf_core.leave()
		return way
	return _brain.fast.follow() if _brain.fast != null else _follow()


func _follow() -> Vector3:
	if not has_goal or failed:
		return Vector3.ZERO
	var me: Vector3 = _me.get_global_position()
	if me.distance_to(goal) < _tolerance + 0.3: # Has arrived.
		if not _told:
			_told = true
			_brain.think_soon()
		return Vector3.ZERO
	_followed_at = _brain.now
	if vault.active:
		return vault.steer_ahead()
	var now: float = _brain.now
	var looks: bool = vault.is_due()
	if now < _corner_until and not looks:
		var on: Vector3 = _corner - me
		on.y = 0.0
		if on.length_squared() > CORNER_NEAR * CORNER_NEAR:
			return on.normalized()
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_PATH)
	var next: Vector3 = agent.get_next_path_position()
	if perf_asks: perf_core.leave()
	if agent.is_navigation_finished():
		# The path ended somewhere else: the goal is off the mesh or cut off.
		if not has_arrived():
			failed = true
			_brain.think_soon()
		return Vector3.ZERO
	if PerfSwitches.bots_think_when_due:
		_corner = next
		_corner_until = now + CORNER_SEC
	if looks and _thrown_at < 0.0 and now >= _sidestep_until and (vault.go_on() if vault.is_measuring() \
			else vault.look(agent.get_current_navigation_path().slice(agent.get_current_navigation_path_index()))):
		return vault.steer_ahead()
	var to: Vector3 = next - me
	to.y = 0.0
	return to.normalized()


## Adds separation and unsticking to the direction the behaviour asked for.
func adjust(wish: Vector3) -> Vector3:
	var now: float = _brain.now
	if _thrown_at >= 0.0:
		_check_at = now + _brain.tuning.stuck_sec
		_check_from = _me.get_global_position()
		if _me.is_on_floor() and now - _thrown_at > 0.1: # The floor check is a tick behind the throw.
			_thrown_at = -1.0
			_strikes = 0
			_sidestep_until = 0.0
			failed = false
			if has_goal:
				_plan() # A fresh path from here.
	if vault.active and not vault.jumped and _followed_at != now:
		vault.cancel() # The behaviour wants something else.
	if vault.active:
		_check_at = now + _brain.tuning.stuck_sec
		_check_from = _me.get_global_position()
		var ahead: Vector3 = vault.steer()
		if not vault.active and has_goal:
			_plan() # A fresh path from here.
		return ahead
	if wish == Vector3.ZERO:
		_check_at = now + _brain.tuning.stuck_sec
		_check_from = _me.get_global_position()
		if now >= _next_separation:
			if perf_deep: perf_core.enter(PerfZones.Id.SEPARATE)
			_separate()
			if perf_deep: perf_core.leave()
		return _separation
	if now >= _check_at:
		_check_stuck(wish)
	if now < _sidestep_until:
		return _sidestep
	if now >= _next_separation:
		if perf_deep: perf_core.enter(PerfZones.Id.SEPARATE)
		_separate()
		if perf_deep: perf_core.leave()
	if _separation == Vector3.ZERO:
		return wish.normalized()
	var push: Vector3 = _separation
	push -= wish * minf(0.0, push.dot(wish)) # Spread sideways; never brake for a teammate.
	return (wish + push).normalized()


## In a net match: does what the bodies of others would do if they were solid. No step into an enemy who is, and out of one who has run into the bot.
func keep_apart(direction: Vector3) -> Vector3:
	var me: Character = _me
	if _brain.now >= _next_ghost:
		_next_ghost = _brain.now + 0.1
		_ghost = null
		var nearest: float = BODY_WATCH
		for c: Character in Game.characters:
			if c.puppet != null and c.alive and c.team != me.team and c.get_global_position().distance_to(me.get_global_position()) < nearest:
				nearest = c.get_global_position().distance_to(me.get_global_position())
				_ghost = c
	if not is_instance_valid(_ghost) or not _ghost.is_inside_tree() or not _ghost.alive: # It may have left the match this moment.
		return direction
	var to: Vector3 = _ghost.get_global_position() - me.get_global_position()
	if absf(to.y) > me.get_hull_height():
		return direction
	to.y = 0.0
	var distance: float = to.length()
	if distance >= BODY_GAP:
		return direction
	to = to / distance if distance > 0.05 else me.get_global_basis().z
	if distance < BODY_GAP * 0.8:
		return -to
	return direction - to * maxf(0.0, direction.dot(to))


## Last word on the direction: a bot that would walk, slide or jump into the sea or off a roof brakes and turns back, at every
## edge of the map (`KillZone.drop_level`). Somebody else's throw is not its doing and stays as it is.
func keep_ashore(direction: Vector3) -> Vector3:
	if perf_deep: # Once more, as a zone.
		perf_deep = false
		perf_core.enter(PerfZones.Id.ASHORE)
		var told: Vector3 = keep_ashore(direction)
		perf_core.leave()
		perf_deep = true
		return told
	var me: Character = _me
	var grounded: bool = me.is_on_floor()
	var here: Vector3 = me.get_global_position()
	if grounded:
		_ground = here.y
		_leaping = false
		if _brain.now < _ashore_until and _ground > _ashore_low and _ground < _ashore_high:
			return direction
	if KillZone.drop_level == -INF or _thrown_at >= 0.0 or _leaping or me.dodging:
		return direction
	var velocity: Vector3 = me.get_velocity()
	var way: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var ahead: Vector3 = way * EDGE_SEC + direction * EDGE_METRES
	if not grounded: # Where it comes down, if that is as high as where it took off.
		var up: float = velocity.y
		var above: float = maxf(0.0, here.y - _ground)
		ahead = way * (up + sqrt(maxf(0.0, up * up + 2.0 * me.tuning.gravity * above))) / me.tuning.gravity
	elif _brain.now >= _ashore_until and way.length_squared() < CALM_SPEED * CALM_SPEED:
		_ashore_until = _brain.now + CALM_SEC # Till then it is not in the middle, or it is.
		_ashore_low = INF
		var calm: Vector2 = _brain.world.ground.get_level_around(here)
		if calm.x > maxf(_ground - 1.0, KillZone.drop_level) and calm.y < _ground + 1.0:
			_ashore_low = calm.y - 1.0
			_ashore_high = calm.x + 1.0
	if not _is_drop(here + ahead, ahead):
		return direction
	return _turn_back(direction, way, ahead, grounded)


## There is a drop `ahead`, and the bot moves `way`.
func _turn_back(direction: Vector3, way: Vector3, ahead: Vector3, grounded: bool) -> Vector3:
	var me: Character = _me
	vault.give_up() # The line it measured is safe, but the bot has strayed from it.
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_SHORE)
	var land: Vector3 = NavigationServer3D.map_get_closest_point(agent.get_navigation_map(), me.get_global_position())
	if perf_asks: perf_core.leave()
	var back: Vector3 = land - me.get_global_position()
	back.y = 0.0
	if grounded and back.length() > MAROONED_METRES:
		back = back.normalized()
		# With a run-up as long as there is room for one.
		if _is_drop(me.get_global_position() + back * (0.7 if way.dot(back) > LEAP_SPEED else 0.2), back):
			_leaping = true
			_brain.jump()
		return back
	if back.length() < 0.1: # On the navmesh: straight away from the edge.
		back = -ahead
	back = back.normalized()
	# Along the edge it may go on.
	return (direction - back * minf(0.0, direction.dot(back)) + back).normalized()


## Nothing but the sea or the street below this place, seen from a bot that goes `way`. The face of a cliff counts as what lies at its foot.
func _is_drop(place: Vector3, way: Vector3) -> bool:
	if _brain.world.ground.is_floor_below(place, maxf(_ground - 1.0, KillZone.drop_level)):
		return false
	var space: PhysicsDirectSpaceState3D = _me.get_world_3d().get_direct_space_state()
	for i: int in 2:
		var from: Vector3 = place if i == 0 else place + way.normalized() * 0.6
		_down.from = from + Vector3.UP
		_down.to = from + Vector3.DOWN * 40.0
		if perf_counting: perf_core.ask(PerfZones.Id.ASK_EDGE)
		var hit: Dictionary = space.intersect_ray(_down)
		if perf_asks: perf_core.leave()
		if hit.is_empty() or hit.position.y < KillZone.drop_level:
			return true
		if hit.position.y > _ground - 1.0 or hit.normal.y > 0.7:
			return false
	return false


## True when a short move from here stays on the navmesh.
func is_walkable(direction: Vector3, distance: float) -> bool:
	var to: Vector3 = _me.get_global_position() + direction * distance
	if _brain.world.ground.is_on_mesh(to, 0.29):
		return true
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_ON_MESH)
	var on_mesh: Vector3 = NavigationServer3D.map_get_closest_point(agent.get_navigation_map(), to)
	if perf_asks: perf_core.leave()
	return absf(on_mesh.y - to.y) < 0.9 and Vector2(on_mesh.x - to.x, on_mesh.z - to.z).length_squared() < 0.09


func _check_stuck(wish: Vector3) -> void:
	var now: float = _brain.now
	var me: Vector3 = _me.get_global_position()
	var moved: float = Vector2(me.x - _check_from.x, me.z - _check_from.z).length()
	_check_at = now + _brain.tuning.stuck_sec
	_check_from = me
	if moved > _brain.tuning.stuck_distance:
		_strikes = 0
		return
	_strikes += 1
	stuck_count += 1
	_brain.jump()
	if _strikes >= 2:
		var side: Vector3 = Vector3(-wish.z, 0.0, wish.x) * (1.0 if _brain.rng.randf() < 0.5 else -1.0)
		_sidestep = (side - wish * 0.4).normalized()
		_sidestep_until = now + SIDESTEP_SEC
		if has_goal:
			_plan() # Forces a fresh path.
	if _strikes >= 4:
		failed = true
		_strikes = 0
		_brain.think_soon()


## Ten times a second: how teammates nearby push it.
func _separate() -> void:
	_next_separation = _brain.now + 0.1
	_separation = Vector3.ZERO
	var me: Character = _me
	var radius: float = _brain.tuning.separation_radius
	for c: Character in Game.characters:
		if c == me or c.team != me.team or not c.alive:
			continue
		var away: Vector3 = me.get_global_position() - c.get_global_position()
		if absf(away.y) > 1.5:
			continue
		away.y = 0.0
		var distance: float = away.length()
		if distance >= radius:
			continue
		if distance < 0.05:
			away = Vector3.RIGHT.rotated(Vector3.UP, _brain.rng.randf() * TAU)
			distance = 1.0
		_separation += away / distance * (1.0 - minf(distance, radius) / radius + 0.3)
