class_name BotAim
extends RefCounted
## Turns the bot's view like a hand on a mouse: rate-limited, eased, with a wandering error that
## tightens the longer it stays on one target.

var _brain: BotBrain
var _contact: BotContact = null
var _look_point: Vector3
var _on_target_time: float = 0.0
var _error: Vector2 = Vector2.ZERO
var _error_goal: Vector2 = Vector2.ZERO
var _next_error: float = 0.0
var _last_want: Vector2 = Vector2.ZERO
var _target_rate: Vector2 = Vector2.ZERO
var _aims_at_head: bool = false
var _remaining: Vector2 = Vector2(PI, PI)
var _distance: float = 0.0


func _init(brain: BotBrain) -> void:
	_brain = brain


func reset() -> void:
	_contact = null
	_look_point = _brain.character.get_eye_position() + _brain.character.get_aim_direction() * 10.0


## Aim at an enemy. Call every tick; changing the enemy restarts the settling.
func track(contact: BotContact) -> void:
	if contact == _contact:
		return
	_contact = contact
	_on_target_time = 0.0
	_next_error = 0.0
	_target_rate = Vector2.ZERO
	_last_want = Vector2.INF
	_aims_at_head = _brain.rng.randf() < _brain.skill.head_aim_chance


## `who` has left the match: looks on at where they were.
func forget(who: Character) -> void:
	if _contact != null and _contact.who == who:
		look_at(_contact.position + Vector3.UP * 1.2)


## Look at a place without aiming.
func look_at(point: Vector3) -> void:
	_contact = null
	_look_point = point


## Look along a flat world direction.
func look_along(direction: Vector3) -> void:
	if direction.length_squared() > 0.0001:
		_contact = null
		_look_point = _brain.character.get_eye_position() + direction.normalized() * 12.0


## True when the crosshair is about where the bot believes the target is. `precise`: for single aimed shots.
func is_on_target(precise: bool = false) -> bool:
	if _contact == null:
		return false
	var allowed: float = atan2(0.25, _distance) if precise else maxf(atan2(0.4, _distance), 0.026)
	return absf(_remaining.x) < allowed and absf(_remaining.y) < allowed * 1.6


## Seconds the current target has been in view while being aimed at.
func get_time_on_target() -> float:
	return _on_target_time if _contact != null else 0.0


func tick(delta: float) -> void:
	var me: Character = _brain.character
	var intent: CharacterIntent = me.intent
	var tracking: bool = _contact != null and is_instance_valid(_contact.who)
	var d: Vector3 = (_get_target_point() if tracking else _look_point) - me.get_eye_position()
	_distance = d.length()
	if _distance < 0.05:
		return
	var want: Vector2 = Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	var rate: float
	var turn: Vector2
	if tracking:
		var skill: BotSkill = _brain.skill
		rate = deg_to_rad(skill.turn_rate_deg)
		_update_target_rate(want, delta)
		_update_error(delta)
		want += _error
		want.y -= me.weapons.recoil.y * skill.recoil_control
		_remaining = Vector2(wrapf(want.x - intent.yaw, -PI, PI), want.y - intent.pitch)
		turn = _remaining * skill.turn_gain + _target_rate * skill.tracking
	else:
		rate = deg_to_rad(_brain.tuning.look_turn_rate_deg)
		_remaining = Vector2(wrapf(want.x - intent.yaw, -PI, PI), want.y - intent.pitch)
		turn = _remaining * 5.0
	intent.yaw = wrapf(intent.yaw + clampf(turn.x, -rate, rate) * delta, -PI, PI)
	intent.pitch = clampf(intent.pitch + clampf(turn.y, -rate, rate) * delta, -1.4, 1.4)


func _get_target_point() -> Vector3:
	var who: Character = _contact.who
	if not _contact.visible:
		return _contact.position + Vector3.UP * 1.2
	return who.get_head_position() if _contact.head_only or _aims_at_head else who.get_aim_point()


func _update_target_rate(want: Vector2, delta: float) -> void:
	if _last_want.is_finite():
		var raw: Vector2 = Vector2(wrapf(want.x - _last_want.x, -PI, PI), want.y - _last_want.y) / delta
		_target_rate = _target_rate.lerp(raw.limit_length(6.0), minf(1.0, 7.0 * delta))
	_last_want = want


func _update_error(delta: float) -> void:
	if _contact.visible:
		_on_target_time += delta
	if _brain.now >= _next_error:
		_next_error = _brain.now + _brain.rng.randf_range(0.15, 0.35)
		_error_goal = Vector2(_brain.rng.randfn(), _brain.rng.randfn() * 0.7) * _get_error_size()
	_error = _error.lerp(_error_goal, minf(1.0, 9.0 * delta))


func _get_error_size() -> float:
	var skill: BotSkill = _brain.skill
	var settle: float = lerpf(1.0, skill.first_error_scale, exp(-_on_target_time / skill.settle_sec))
	var degrees: float = skill.aim_error_deg * _brain.personality.error_scale * settle
	degrees *= 1.0 + _distance * skill.error_per_metre
	degrees += minf(rad_to_deg(_target_rate.length()) * skill.error_per_angular_speed, 4.0)
	if _brain.gun.is_sniping():
		degrees *= skill.scope_error_scale
	elif _brain.gun.is_on_rifle():
		degrees *= skill.rifle_error_scale
	return deg_to_rad(degrees)
