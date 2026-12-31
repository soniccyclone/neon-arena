class_name CharacterStamina
extends RefCounted
## The stamina pool of one Character (`character.stamina`). Sprinting drains it through `tick`;
## one-off moves pay with `spend`. Running dry locks both out until `stamina_recover_min` is back.

## Changed on running dry (true) and on having recovered enough to sprint again (false).
signal exhausted_changed(exhausted: bool)

var value: float = 0.0
var exhausted: bool = false
## The motor in C++ (`CharacterMotor.choose`), which does the ticks and keeps the wait for the refill. Null: `tick` below does.
var fast: RefCounted = null

var _tuning: MovementTuning
var _refill_wait: float = 0.0


func _init(tuning: MovementTuning) -> void:
	_tuning = tuning
	value = tuning.stamina_max


## Full again, for a new life.
func reset() -> void:
	_refill_wait = 0.0
	value = _tuning.stamina_max
	if fast != null:
		fast.set_refill_wait(0.0)
	_set_exhausted(false)


func get_fraction() -> float:
	return value / _tuning.stamina_max


## Never true while exhausted, whatever the amount.
func can_spend(amount: float) -> bool:
	return not exhausted and value >= amount


## Pays for a one-off move and restarts the refill delay. Returns false, and takes nothing, if the
## character cannot afford it.
func spend(amount: float) -> bool:
	if not can_spend(amount):
		return false
	_drain(amount)
	return true


## Once per physics tick, from the motor.
func tick(sprinting: bool, delta: float) -> void:
	if sprinting:
		_drain(_tuning.stamina_sprint_drain * delta)
	elif _refill_wait > 0.0:
		_refill_wait -= delta
	elif value < _tuning.stamina_max or exhausted:
		value = minf(_tuning.stamina_max, value + _tuning.stamina_refill * delta)
		if value >= minf(_tuning.stamina_recover_min, _tuning.stamina_max):
			_set_exhausted(false)


func _drain(amount: float) -> void:
	value = maxf(0.0, value - amount)
	_refill_wait = _tuning.stamina_refill_delay
	if fast != null:
		fast.set_refill_wait(_refill_wait)
	if value <= 0.0:
		_set_exhausted(true)


func _set_exhausted(now: bool) -> void:
	if exhausted != now:
		exhausted = now
		exhausted_changed.emit(now)
