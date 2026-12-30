class_name BotPerch
extends BotBehaviour
## A bot in the LONG role: go to a vantage point, watch what lies below, move on. It keeps the point while it shoots from there
## (`BotFight`) and gives it up for another one when it has been found, when there is nothing to shoot, or after a while.

## Nearer than this to its point, a bot is on it.
const ON_POINT: float = 2.2
## Shifts about this far while it watches: a visible target, not a statue.
const SHIFT_SEC: float = 0.35
const SEARCH_AGAIN_SEC: float = 3.0

## Why it left the last point: "flanked", "shot at", "hurt", "idle", "time", "another role" or "no way there".
var last_reason: String = ""
## Points it left in its lifetime (tests, reports).
var moves: int = 0

var _point: int = -1
var _next_search: float = 0.0
## When it reached the point, or -1.
var _since: float = -1.0
var _until: float = 0.0
## Last time there was somebody to shoot at.
var _last_busy: float = 0.0
## Found: leaves at this time.
var _flee_at: float = INF
var _flee_reason: String = ""
var _glance: float = 0.0
var _next_glance: float = 0.0
var _next_shift: float = 0.0
var _shift: Vector3 = Vector3.ZERO


func get_label() -> String:
	return "perch"


func is_calm() -> bool:
	return true


func reset() -> void:
	_drop()
	_next_search = 0.0


## Runs with every decision, also while the bot fights from its point.
func score() -> float:
	if brain.role != BotRole.Kind.LONG:
		if _point >= 0:
			leave("another role")
		return 0.0
	_check()
	if _point < 0 and brain.now >= _next_search:
		_pick()
	return 1.2 if _point >= 0 else 0.0


## On its point, and nobody has come too close.
func is_holding() -> bool:
	return _since >= 0.0 and _flee_at == INF and _is_on_point()


func get_point() -> int:
	return _point


func get_place() -> Vector3:
	return brain.world.vantages.points[_point]


## Shot by somebody it does not see.
func on_hurt_unseen() -> void:
	if _since >= 0.0:
		_flee("shot at", brain.skill.relocate_sec)


## Gives the point up; the team leaves it alone for a while.
func leave(reason: String) -> void:
	if _point < 0:
		return
	brain.world.vantages.release(brain.character.team, brain.id, brain.tuning.vantage_rest_sec)
	last_reason = reason
	moves += 1
	_drop()


func think() -> void:
	brain.gun.tend()
	if _point < 0:
		return
	brain.nav.go_to(get_place(), 0.5)
	if brain.nav.failed:
		if brain.nav.agent.is_navigation_finished() and brain.character.is_on_floor():
			brain.world.vantages.bad_points[_point] = true
		leave("no way there")


func tick(_delta: float) -> void:
	if _point < 0:
		return
	if _since < 0.0 or not _is_on_point():
		brain.move = brain.nav.follow()
		if brain.move != Vector3.ZERO:
			if brain.nav.distance_left() > brain.tuning.role_sprint_distance:
				brain.sprint_to_travel()
			brain.aim.look_along(brain.move)
			return
	_watch()


# --- Internals ----------------------------------------------------------------------------------

## Not a floor below it either.
func _is_on_point() -> bool:
	var off: Vector3 = brain.character.get_global_position() - get_place()
	return absf(off.y) < 1.2 and Vector2(off.x, off.z).length() < ON_POINT


func _drop() -> void:
	_point = -1
	_since = -1.0
	_flee_at = INF


func _flee(reason: String, after: float) -> void:
	if _flee_at == INF:
		_flee_at = brain.now + after * brain.rng.randf_range(0.7, 1.4)
		_flee_reason = reason


func _check() -> void:
	if _point < 0:
		return
	var tuning: BotTuning = brain.tuning
	var me: Vector3 = brain.character.get_global_position()
	if _since < 0.0:
		if me.distance_to(get_place()) < 1.0:
			_since = brain.now
			_last_busy = brain.now
			_until = brain.now + lerpf(tuning.vantage_hold_min_sec, tuning.vantage_hold_max_sec, brain.personality.patience) * brain.rng.randf_range(0.8, 1.2)
		return
	if brain.target != null:
		_last_busy = brain.now
	for contact: BotContact in brain.senses.contacts.values():
		if brain.now - contact.last_known < 1.0 and contact.position.distance_to(me) < tuning.vantage_flank_range:
			_flee("flanked", brain.skill.relocate_sec * 0.5)
	if brain.now >= _flee_at:
		leave(_flee_reason)
	elif brain.character.health < brain.skill.retreat_health and brain.target == null:
		leave("hurt")
	elif brain.now - _last_busy > tuning.vantage_idle_sec:
		leave("idle")
	elif brain.now > _until and brain.target == null:
		leave("time")


## The best free point: near, not used lately, high, with enemies seen at a distance in front of it and none beside it.
func _pick() -> void:
	_next_search = brain.now + SEARCH_AGAIN_SEC
	var world: BotWorld = brain.world
	var spots: BotVantages = world.vantages
	var tuning: BotTuning = brain.tuning
	var team: int = brain.character.team
	var me: Vector3 = brain.character.get_global_position()
	var front: Vector3 = world.get_front(team)
	# With nothing better than the machine gun it stays farther back.
	var line: float = tuning.vantage_depth if BotRole.is_armed_for(brain.role, brain.character.weapons) else tuning.vantage_depth - 0.12
	var best_value: float = -INF
	for i: int in spots.points.size():
		if not spots.is_free(i, team, brain.id) or not spots.suits(i, front):
			continue
		var at: Vector3 = spots.points[i]
		var value: float = brain.rng.randf() * 0.8 + spots.height_of[i] * tuning.vantage_height_pull
		value -= me.distance_to(at) * 0.02
		value += minf(1.0, spots.get_unused_sec(i, team) / 60.0)
		value -= maxf(0.0, brain.get_depth(at) - line) * 8.0 * (1.3 - brain.personality.aggression)
		for s: BotWorld.Sighting in world.get_sightings(team):
			if Game.time_elapsed - s.time > tuning.sighting_sec:
				continue
			var to: Vector3 = s.position - at
			var distance: float = to.length()
			if distance < tuning.vantage_flank_range:
				value -= 1.5
			elif distance > 12.0 and distance < 45.0 and to.dot(spots.facings[i]) > 0.3 * distance:
				value += 0.4
		if value > best_value:
			best_value = value
			_point = i
	if _point >= 0:
		_since = -1.0
		_flee_at = INF
		spots.claim(_point, team, brain.id)


## Looks where a teammate saw somebody last, else over the view from side to side, and shifts a little now and then.
func _watch() -> void:
	var facing: Vector3 = brain.world.vantages.facings[_point]
	if brain.now >= _next_glance:
		_next_glance = brain.now + brain.rng.randf_range(0.9, 2.2)
		_glance = brain.rng.randf_range(-0.8, 0.8)
		var seen: BotWorld.Sighting = brain.world.get_sighting_ahead(brain.character.team, brain.character.get_global_position(), facing, 5.0)
		if seen != null:
			_glance = facing.signed_angle_to(brain.flat_direction_to(seen.position), Vector3.UP) + brain.rng.randf_range(-0.1, 0.1)
	brain.aim.look_along(facing.rotated(Vector3.UP, _glance))
	if brain.now >= _next_shift:
		_next_shift = brain.now + brain.rng.randf_range(1.4, 3.0)
		var back: Vector3 = get_place() - brain.character.get_global_position()
		back.y = 0.0
		_shift = back.normalized() if back.length() > 0.8 else facing.rotated(Vector3.UP, PI * (0.5 if brain.rng.randf() < 0.5 else -0.5))
		if not brain.nav.is_walkable(_shift, 1.0):
			_shift = Vector3.ZERO
	elif brain.now > _next_shift - SHIFT_SEC:
		brain.move = _shift
