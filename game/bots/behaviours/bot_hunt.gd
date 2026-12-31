class_name BotHunt
extends BotBehaviour
## An enemy was seen or heard but is out of sight: cover the spot for a moment, then go and look.

var _lead: BotContact = null
var _hold_until: float = 0.0
var _search_until: float = 0.0
var _next_turn: float = 0.0
var _heading: Vector3 = Vector3.FORWARD
var _side: float = 1.0


func get_label() -> String:
	return "hunt"


func score() -> float:
	var lead: BotContact = brain.senses.pick_lead()
	if lead == null:
		return 0.0
	# From a vantage point, or on the way to one, only whoever is close is worth it.
	if brain.perch.get_point() >= 0 and lead.position.distance_to(brain.character.get_global_position()) > brain.tuning.vantage_flank_range:
		return 0.0
	# Those who hold the line let go of whoever has gone back over it, unless it has just hit them.
	if brain.now - lead.last_hurt_me > 3.0 and brain.get_depth(lead.position) > brain.tuning.hold_line \
			and brain.world.squads[brain.character.team].members.size() > 2 and brain.personality.aggression < 0.7:
		return 0.0
	return 2.0


func enter() -> void:
	_lead = null


func think() -> void:
	var lead: BotContact = brain.senses.pick_lead()
	if lead == null:
		return
	if lead != _lead:
		_lead = lead
		_search_until = 0.0
		var was_fighting: bool = brain.now - lead.last_seen < 1.0
		var caution: float = 1.0 - brain.personality.aggression
		_hold_until = brain.now + (caution * brain.rng.randf_range(0.3, 2.0) if was_fighting else 0.0)
		_side = 1.0 if brain.rng.randf() < 0.5 else -1.0
	if brain.now - lead.last_seen > 1.2:
		brain.gun.tend()
	if _search_until > 0.0:
		if brain.now >= _search_until:
			brain.senses.forget(lead.who.get_instance_id())
		elif lead.last_known > _search_until - 1.0:
			_search_until = 0.0 # Fresh news: move again.
		return
	if brain.now < _hold_until:
		return
	brain.nav.go_to(lead.position, 1.5)
	if brain.nav.has_arrived() or brain.nav.failed:
		_search_until = brain.now + brain.rng.randf_range(0.8, 1.6)


func tick(_delta: float) -> void:
	if _lead == null:
		return
	var eyes: Vector3 = _lead.position + Vector3.UP * 1.3
	if brain.now < _hold_until:
		brain.aim.look_at(eyes)
		brain.move = brain.get_strafe(_lead.position, _side)
		if brain.move == Vector3.ZERO:
			_side = -_side
		return
	if _search_until > 0.0:
		if brain.now >= _next_turn:
			_next_turn = brain.now + 0.5
			_heading = Vector3.FORWARD.rotated(Vector3.UP, brain.rng.randf() * TAU)
		brain.aim.look_along(_heading)
		if brain.nav.is_walkable(_heading, 1.0):
			brain.move = _heading * 0.6
		return
	brain.move = brain.nav.follow()
	var distance: float = brain.nav.distance_left()
	if distance > 18.0:
		brain.sprint_to_travel()
	# Look where the enemy should be when near, where the bot is going when far.
	if distance < 14.0 or brain.move == Vector3.ZERO or brain.now - _lead.last_hurt_me < 0.8:
		brain.aim.look_at(eyes)
	else:
		brain.aim.look_along(brain.move)
