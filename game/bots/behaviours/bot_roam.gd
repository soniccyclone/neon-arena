class_name BotRoam
extends BotBehaviour
## Nobody in sight: travel along the bot's lane towards contested ground, drawn to places where
## teammates reported enemies and, for the less bold, to company.

var _point: int = -1
var _linger_until: float = 0.0
var _arrived: bool = false
var _recent: PackedInt32Array = []
var _glance: float = 0.0
var _next_glance: float = 0.0


func get_label() -> String:
	return "roam"


func score() -> float:
	return 1.0


func enter() -> void:
	_point = -1
	_arrived = false


func exit() -> void:
	brain.world.release(brain.id)


func think() -> void:
	brain.gun.tend()
	if brain.nav.failed:
		if _point >= 0 and brain.nav.agent.is_navigation_finished() and brain.character.is_on_floor():
			brain.world.bad_points[_point] = true
		_point = -1
	if _point < 0:
		_pick_point()
		return
	if brain.nav.has_arrived() and not _arrived:
		_arrived = true
		_linger_until = brain.now + brain.personality.patience * brain.rng.randf_range(0.0, 1.8)
	if _arrived and brain.now >= _linger_until:
		_pick_point()


func tick(_delta: float) -> void:
	if brain.now >= _next_glance:
		_next_glance = brain.now + brain.rng.randf_range(0.7, 2.0)
		_glance = brain.rng.randf_range(-1.0, 1.0) * (2.2 if _arrived else 0.6)
	brain.move = brain.nav.follow()
	if brain.move == Vector3.ZERO:
		brain.aim.look_along((-brain.character.global_basis.z).rotated(Vector3.UP, _glance * 0.4))
		return
	brain.sprint = brain.nav.distance_left() > brain.tuning.sprint_min_distance
	brain.aim.look_along(brain.move.rotated(Vector3.UP, _glance * (0.5 if brain.sprint else 1.0)))


func _pick_point() -> void:
	var world: BotWorld = brain.world
	var tuning: BotTuning = brain.tuning
	var me: Vector3 = brain.character.global_position
	var team: int = brain.character.team
	var friends: Vector3 = brain.get_friends_centre()
	var best: int = -1
	var best_score: float = -INF
	for i: int in world.points.size():
		if not world.is_free(i, brain.id) or _recent.has(i):
			continue
		var p: Vector3 = world.points[i]
		var distance: float = me.distance_to(p)
		if distance < tuning.roam_min_distance * 0.4:
			continue
		var depth: float = world.depth_of[i] if team == 0 else 1.0 - world.depth_of[i]
		var value: float = brain.rng.randf() * 1.2
		value -= absf(world.lane_of[i] - brain.lane) * tuning.lane_discipline
		# Contested ground: from midfield into the enemy half, but not into the enemy spawn.
		value -= absf(depth - (0.42 + 0.25 * brain.personality.aggression)) * 4.0
		if depth > 0.85:
			value -= 3.0
		value -= maxf(0.0, distance - tuning.roam_max_distance) * 0.05
		value -= maxf(0.0, tuning.roam_min_distance - distance) * 0.15
		for s: BotWorld.Sighting in world.get_sightings(team):
			var age: float = Game.time_elapsed - s.time
			if age < tuning.sighting_sec:
				value += 1.6 * maxf(0.0, 1.0 - s.position.distance_to(p) / 18.0) * (1.0 - age / tuning.sighting_sec)
		value += (1.0 - brain.personality.aggression) * maxf(0.0, 1.0 - friends.distance_to(p) / 20.0)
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
