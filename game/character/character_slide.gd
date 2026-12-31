class_name CharacterSlide
extends RefCounted
## The crouch slide of one Character, run by its motor. A fresh crouch press at sprint speed starts
## it; from then on the body keeps its direction and loses speed to slide friction until it is slow,
## stands up, jumps, dodges or leaves the ground. On level ground a slide never adds speed.

var active: bool = false

var _body: Character
var _tuning: MovementTuning
var _time: float = 0.0
var _cooldown: float = 0.0
## A crouch press that has not met the ground yet: pressed in the air, it starts a slide on landing.
var _requested: bool = false
var _crouch_was_held: bool = false


func _init(body: Character) -> void:
	_body = body
	_tuning = body.tuning


## Ready to use and not sliding, for a new life or a death.
func reset() -> void:
	_set_active(false)
	_cooldown = 0.0
	_requested = false
	_crouch_was_held = false


## Ends the slide at once: the body was thrown.
func cancel() -> void:
	_set_active(false)
	_requested = false


## Starts or ends the slide. Once per tick, before the motor moves the body.
func update(intent: CharacterIntent, grounded: bool, jumping: bool, delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if not intent.crouch:
		_requested = false
	elif not _crouch_was_held:
		_requested = true
	_crouch_was_held = intent.crouch
	if active:
		_time += delta
		if _body.dodging:
			_set_active(false)
		elif jumping or not grounded:
			_set_active(false)
			# Still at sprint pace: a slide can start again on landing.
			_body.sprinting = true
		elif _body.get_horizontal_speed() < _tuning.slide_end_speed:
			_set_active(false)
		elif not intent.crouch and _time >= _tuning.slide_min_time and _body.can_stand():
			_set_active(false)
	elif grounded and not jumping:
		if _requested and _can_start(intent):
			_time = 0.0
			_set_active(true)
		# A press that did not start a slide is a plain crouch.
		_requested = false


## Replaces walking friction and acceleration: friction, slope and a little steering.
func apply(intent: CharacterIntent, delta: float) -> void:
	var flat: Vector2 = Vector2(_body.get_velocity().x, _body.get_velocity().z)
	var speed: float = flat.length()
	if speed < 0.01:
		return
	var travel: Vector2 = flat / speed
	# Only the strafe keys steer, and only sideways to the travel, so looking around never does.
	var strafe: Vector2 = Vector2(cos(intent.yaw), -sin(intent.yaw)) * clampf(intent.move.x, -1.0, 1.0)
	var steer: float = strafe.dot(Vector2(-travel.y, travel.x))
	travel = travel.rotated(steer * deg_to_rad(_tuning.slide_steer_deg) * delta)
	var normal: Vector3 = _body.get_floor_normal()
	var downhill: float = Vector2(normal.x, normal.z).dot(travel)
	var wanted: float = speed + (_tuning.slide_slope_accel * downhill - _tuning.slide_friction) * delta
	# A slope may only add speed up to the cap; speed brought in from a jump is left alone.
	wanted = clampf(wanted, 0.0, maxf(speed, _tuning.slide_max_speed))
	_body.velocity = Vector3(travel.x * wanted, 0.0, travel.y * wanted)


## Being `sprinting` implies the speed, forward input and breath of a sprint. Asking for movement
## as well means that someone who stops to crouch (as bots do to shoot) stops.
func _can_start(intent: CharacterIntent) -> bool:
	return _cooldown <= 0.0 and _body.sprinting and intent.move.length() > 0.1 \
			and _body.get_horizontal_speed() >= _tuning.slide_start_speed


func _set_active(value: bool) -> void:
	if active == value:
		return
	active = value
	if not value:
		_cooldown = _tuning.slide_cooldown
	_body.sliding = value
	_body.slide_changed.emit(value)
