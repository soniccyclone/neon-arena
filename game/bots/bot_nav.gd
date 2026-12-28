class_name BotNav
extends RefCounted
## Path following on a NavigationAgent3D plus teammate separation and stuck recovery.
## Produces a wish direction; the brain writes it into the intent.

const SIDESTEP_SEC: float = 0.45

var agent: NavigationAgent3D
var vault: BotVault
var goal: Vector3
var has_goal: bool = false
## The goal turned out to be unreachable or the bot could not get there.
var failed: bool = false
## Times the recovery kicked in during this bot's lifetime (tests, debugging).
var stuck_count: int = 0

var _brain: BotBrain
var _tolerance: float = 0.8
var _check_at: float = 0.0
var _check_from: Vector3
var _strikes: int = 0
var _sidestep_until: float = 0.0
var _sidestep: Vector3
var _separation: Vector3
var _next_separation: float = 0.0
## Tick in which the behaviour last asked for the way.
var _followed_at: float = -1.0
## Thrown by a shockwave at this time and not yet back on the ground, or negative.
var _thrown_at: float = -1.0


func _init(brain: BotBrain) -> void:
	_brain = brain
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
	vault.reset()


## The bot is flying and will land somewhere off its path.
func on_thrown() -> void:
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
	failed = false
	_strikes = 0
	agent.target_position = point


func stop() -> void:
	has_goal = false
	failed = false
	vault.cancel()


func has_arrived() -> bool:
	return has_goal and _brain.character.global_position.distance_to(goal) < _tolerance + 0.3


## The last check found the bot pushing without getting anywhere.
func is_stuck() -> bool:
	return _strikes > 0


func distance_left() -> float:
	return _brain.character.global_position.distance_to(goal) if has_goal else 0.0


## Flat direction towards the next path corner, or zero. Takes the jump over low cover where that is shorter.
func follow() -> Vector3:
	if not has_goal or failed or has_arrived():
		return Vector3.ZERO
	_followed_at = _brain.now
	if vault.active:
		return vault.steer_ahead()
	var me: Vector3 = _brain.character.global_position
	var next: Vector3 = agent.get_next_path_position()
	if agent.is_navigation_finished():
		# The path ended somewhere else: the goal is off the mesh or cut off.
		if not has_arrived():
			failed = true
		return Vector3.ZERO
	if _thrown_at < 0.0 and _brain.now >= _sidestep_until \
			and vault.look(agent.get_current_navigation_path().slice(agent.get_current_navigation_path_index())):
		return vault.steer_ahead()
	var to: Vector3 = next - me
	to.y = 0.0
	return to.normalized()


## Adds separation and unsticking to the direction the behaviour asked for.
func adjust(wish: Vector3) -> Vector3:
	var now: float = _brain.now
	if _thrown_at >= 0.0:
		_check_at = now + _brain.tuning.stuck_sec
		_check_from = _brain.character.global_position
		if _brain.character.is_on_floor() and now - _thrown_at > 0.1: # The floor check is a tick behind the throw.
			_thrown_at = -1.0
			_strikes = 0
			_sidestep_until = 0.0
			failed = false
			if has_goal:
				agent.target_position = goal # A fresh path from here.
	if vault.active and not vault.jumped and _followed_at != now:
		vault.cancel() # The behaviour wants something else.
	if vault.active:
		_check_at = now + _brain.tuning.stuck_sec
		_check_from = _brain.character.global_position
		var ahead: Vector3 = vault.steer()
		if not vault.active and has_goal:
			agent.target_position = goal # A fresh path from here.
		return ahead
	if wish == Vector3.ZERO:
		_check_at = now + _brain.tuning.stuck_sec
		_check_from = _brain.character.global_position
		return _get_separation()
	_check_stuck(wish)
	if now < _sidestep_until:
		return _sidestep
	var push: Vector3 = _get_separation()
	push -= wish * minf(0.0, push.dot(wish)) # Spread sideways; never brake for a teammate.
	return (wish + push).normalized()


## True when a short move from here stays on the navmesh.
func is_walkable(direction: Vector3, distance: float) -> bool:
	var to: Vector3 = _brain.character.global_position + direction * distance
	var on_mesh: Vector3 = NavigationServer3D.map_get_closest_point(agent.get_navigation_map(), to)
	return absf(on_mesh.y - to.y) < 0.9 and Vector2(on_mesh.x - to.x, on_mesh.z - to.z).length_squared() < 0.09


func _check_stuck(wish: Vector3) -> void:
	var now: float = _brain.now
	if now < _check_at:
		return
	var me: Vector3 = _brain.character.global_position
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
			agent.target_position = goal # Forces a fresh path.
	if _strikes >= 4:
		failed = true
		_strikes = 0


func _get_separation() -> Vector3:
	if _brain.now < _next_separation:
		return _separation
	_next_separation = _brain.now + 0.1
	_separation = Vector3.ZERO
	var me: Character = _brain.character
	var radius: float = _brain.tuning.separation_radius
	for c: Character in Game.characters:
		if c == me or c.team != me.team or not c.alive:
			continue
		var away: Vector3 = me.global_position - c.global_position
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
	return _separation
