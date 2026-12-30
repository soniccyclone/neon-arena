class_name CharacterDodge
extends RefCounted
## The dodge roll of one Character, run by its motor. A dodge press throws the body a fixed
## distance in a fixed time, in the direction of the held movement (backwards without one). The path is
## set at the start; walls stop or deflect it. It works on the ground, in the air, out of a slide and in the
## middle of another roll, which it replaces. Stamina is the only limit, and a press acts at once or not at all.
## Afterwards the body has the speed it brought in, now along the roll. Only a jump out of the roll (a
## "bullet jump") takes the speed of the roll itself along.

## A roll that starts this soon after the last one is chained to it.
const CHAIN_SEC: float = 0.2

var active: bool = false
## 0 at the start of a roll, 1 at its end and until the next one.
var progress: float = 1.0

var _body: Character
var _tuning: MovementTuning
var _since_end: float = INF
## Horizontal speed when the roll began, and after the last one (0 once a wall has stopped the body).
var _entry_speed: float = 0.0
var _exit_speed: float = 0.0
## Speed of the roll in the last tick.
var _speed: float = 0.0
## Whether the body has been in the air since the last roll.
var _flew: bool = false
## Length of the roll in whole ticks, so that the distance is exact.
var _ticks: int = 1
var _tick: int = 0


func _init(body: Character) -> void:
	_body = body
	_tuning = body.tuning


## Ready to use and not rolling, for a new life or a death.
func reset() -> void:
	if active:
		# A body that dies in a roll does not keep its speed.
		var flat: Vector2 = Vector2(_body.get_velocity().x, _body.get_velocity().z).limit_length(_tuning.run_speed)
		_body.velocity = Vector3(flat.x, _body.get_velocity().y, flat.y)
	_body.dodge_cut_short = false
	_set_active(false)
	progress = 1.0
	_since_end = INF
	_exit_speed = 0.0


## Ends the roll at once: the body was thrown. It keeps the speed brought in, or `limit` if that is more, not that of the roll.
func cancel(limit: float) -> void:
	if active:
		_body.velocity = _body.dodge_direction * maxf(_entry_speed, limit) + Vector3.UP * _body.get_velocity().y
		_body.dodge_cut_short = true
		progress = 1.0
		_set_active(false)
	_since_end = INF
	_exit_speed = 0.0


## Starts or ends the roll. Once per tick, before the motor moves the body. `jump`: a jump off the ground is
## pressed on this very tick. It ends a roll, unless another one starts, which then goes through the air.
func update(intent: CharacterIntent, jump: bool, delta: float) -> void:
	_since_end += delta
	_flew = _flew or not _body.is_on_floor()
	if _body.is_on_wall():
		_exit_speed = 0.0
	if intent.dodge and _body.stamina.spend(_tuning.dodge_stamina_cost):
		_start(intent, delta)
	elif active and (jump or _tick >= _ticks):
		_body.dodge_cut_short = _tick < _ticks
		progress = 1.0
		_set_active(false)


## Speed for the end of a roll: what was brought in, or `limit` if that is more. After a bullet jump the
## speed of the roll counts too, up to the general speed limit.
func take_exit_speed(limit: float) -> float:
	_exit_speed = maxf(_entry_speed, limit)
	if _body.dodge_cut_short:
		_exit_speed = maxf(_exit_speed, minf(_speed, _tuning.max_horizontal_speed))
	_since_end = 0.0
	_flew = false
	return _exit_speed


func _start(intent: CharacterIntent, delta: float) -> void:
	var wish: Vector2 = intent.move if intent.move.length() > 0.1 else Vector2(0, -1)
	_body.dodge_direction = (Basis(Vector3.UP, intent.yaw) * Vector3(wish.x, 0.0, -wish.y)).normalized()
	if active:
		pass # Cancels a roll: what counts is still the speed that one brought in, not the speed of the roll.
	elif _since_end <= CHAIN_SEC and _exit_speed > 0.0:
		# Between two chained rolls the ground takes nothing. It gives nothing either: the little that a
		# sharp turn gains would add up from roll to roll. Speed won in the air counts.
		_entry_speed = maxf(_body.get_horizontal_speed(), _exit_speed) if _flew else _exit_speed
	else:
		_entry_speed = _body.get_horizontal_speed()
	_ticks = maxi(1, roundi(_tuning.dodge_time / delta))
	_tick = 0
	progress = 0.0
	_body.sprinting = false
	_set_active(true)


## Replaces walking friction and acceleration. Sets only the horizontal velocity, so that in
## the air the body goes on rising or falling as it was.
func apply(delta: float) -> void:
	if delta <= 0.0:
		return # The clock is stopped (`Engine.time_scale` 0, as for screenshots).
	var before: float = _get_share(progress)
	_tick += 1
	progress = float(_tick) / _ticks
	_speed = (_get_share(progress) - before) * _tuning.dodge_distance / delta
	_body.velocity.x = _body.dodge_direction.x * _speed
	_body.velocity.z = _body.dodge_direction.z * _speed


## Share of the distance covered at `at` (0..1) of the time: speed falls evenly from start to end.
func _get_share(at: float) -> float:
	return at * (1.0 + _tuning.dodge_ease * (1.0 - at))


## Announces a start even in the middle of a roll.
func _set_active(value: bool) -> void:
	if not active and not value:
		return
	active = value
	_body.dodging = value
	_body.dodge_changed.emit(value)
