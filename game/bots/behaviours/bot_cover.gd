class_name BotCover
extends BotBehaviour
## Break line of sight to reload or when badly hurt: run to a point the threat cannot see, reload,
## wait a moment facing the threat, then rejoin.

const CANDIDATES: int = 5
const MAX_TRAVEL_SEC: float = 4.5

## Set by `Perf`, see there.
static var perf_deep: bool = false
static var perf_core: RefCounted

var _threat: BotContact = null
var _point: int = -1
var _low: bool = false
var _busy: bool = false
var _give_up_at: float = 0.0
var _leave_at: float = -1.0
var _cooldown_until: float = 0.0


func get_label() -> String:
	return "cover"


func reset() -> void:
	_busy = false
	_cooldown_until = 0.0


func score() -> float:
	if _busy:
		return 4.0
	if brain.now < _cooldown_until or brain.gun.has_blade_out():
		return 0.0
	var threat: BotContact = _find_threat()
	if threat == null:
		return 0.0
	var distance: float = brain.character.get_global_position().distance_to(threat.position)
	var hurt: bool = brain.character.health < brain.skill.retreat_health * (1.4 - brain.personality.aggression)
	if not hurt and not (brain.gun.is_helpless() and distance > 5.0):
		return 0.0
	if not brain.may_search():
		return 0.0
	_threat = threat
	_point = _find_point(threat.position + Vector3.UP * 1.6)
	if _point < 0:
		_cooldown_until = brain.now + 1.5
		return 0.0
	return 4.0


func enter() -> void:
	_busy = true
	_leave_at = -1.0
	_give_up_at = brain.now + MAX_TRAVEL_SEC
	brain.world.claim(_point, brain.id)
	brain.nav.go_to(brain.world.points[_point], 0.4)


func exit() -> void:
	_finish()
	brain.world.release(brain.id)


func think() -> void:
	var enemy_in_view: bool = brain.target != null
	if _leave_at < 0.0:
		if brain.nav.has_arrived():
			_leave_at = brain.now + 0.6 + (1.0 - brain.personality.aggression) * brain.rng.randf_range(0.5, 2.5)
		elif brain.nav.failed or brain.now >= _give_up_at:
			_finish()
		return
	if not enemy_in_view:
		brain.gun.tend()
	var reloading: bool = brain.character.weapons.is_reloading()
	if (enemy_in_view and not brain.gun.is_helpless()) or (brain.now >= _leave_at and not reloading):
		_finish()


func tick(_delta: float) -> void:
	brain.move = brain.nav.follow()
	if brain.target != null and not brain.gun.is_helpless():
		brain.aim.track(brain.target)
		brain.gun.engage(brain.target)
	elif brain.move != Vector3.ZERO:
		brain.sprint = brain.nav.distance_left() > 2.0
		brain.aim.look_along(brain.move)
	else:
		brain.aim.look_at(_threat.position + Vector3.UP * 1.3)
	brain.crouch = _low and brain.move == Vector3.ZERO


## Ends the errand; the next think then picks something else.
func _finish() -> void:
	if _busy:
		_busy = false
		_cooldown_until = brain.now + brain.tuning.cover_cooldown_sec * brain.rng.randf_range(0.7, 1.3)


func _find_threat() -> BotContact:
	if brain.target != null:
		return brain.target
	var lead: BotContact = brain.senses.pick_lead()
	return lead if lead != null and brain.now - maxf(lead.last_seen, lead.last_hurt_me) < 1.5 else null


## The best few points by distance are checked with rays; the first that hides the bot wins.
func _find_point(threat_eye: Vector3) -> int:
	if perf_deep: # Once more, as a zone.
		perf_deep = false
		perf_core.enter(PerfZones.Id.COVER)
		var told: int = _find_point(threat_eye)
		perf_core.leave()
		perf_deep = true
		return told
	var world: BotWorld = brain.world
	var me: Vector3 = brain.character.get_global_position()
	var to_threat: Vector3 = brain.flat_direction_to(threat_eye)
	var radius: float = brain.tuning.cover_search_radius
	var found: PackedInt32Array = []
	var costs: PackedFloat32Array = []
	var points: PackedVector3Array = world.points
	for i: int in points.size():
		var to: Vector3 = points[i] - me
		var distance: float = to.length()
		if distance > radius or not world.is_free(i, brain.id):
			continue
		var cost: float = distance + maxf(0.0, to.dot(to_threat)) * 0.8
		if points[i].distance_to(threat_eye) < 5.0:
			cost += 15.0
		var at: int = costs.bsearch(cost)
		if at < CANDIDATES:
			costs.insert(at, cost)
			found.insert(at, i)
			if found.size() > CANDIDATES:
				costs.resize(CANDIDATES)
				found.resize(CANDIDATES)
	for i: int in found:
		var p: Vector3 = world.points[i]
		if brain.senses.is_blocked(threat_eye, p + Vector3.UP * 1.1):
			_low = not brain.senses.is_blocked(threat_eye, p + Vector3.UP * 1.65)
			return i
	return -1
