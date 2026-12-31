class_name SprintPose
extends RefCounted
## How much of a sprint is shown, for AvatarVisual (the `sprint` clips) and Viewmodel: `legs` over the run cycle, `arms` over the way the weapon is held.
## Whoever shoots, cuts, reloads or aims while sprinting has the weapon up as always, over sprinting legs. It only looks at the
## character, never tells it anything, and needs no more of it than a remote player has too.

## Of the whole, at most: the run cycle and the hold below go on at the rest, so that they are in step when they are needed again. (A
## clip that a blend leaves out altogether stands still, and so does a one-shot.)
const FULL: float = 0.98
## Below this it is over.
const NONE: float = 0.01
## The body turns to where it runs by at most this, radians. The clip is for straight ahead, and sprinting sideways is not possible.
const MAX_TURN: float = 0.9
## Only after this long on the ground: a bunny hop looks as it does without a sprint. As long as the grace period of the jump pose.
const GROUND_SEC: float = 0.1
## The weapon stays up for this long after a shot.
const SHOT_SEC: float = 0.45

## Per second, towards the goal: into and out of the sprint, and the weapon back up when it is needed.
var rate: float = 12.0
var arms_up_rate: float = 30.0

var legs: float = 0.0
var arms: float = 0.0
## Of the model about Y, radians, positive to the left.
var turn: float = 0.0

var _busy_sec: float = 0.0
var _ground_sec: float = 0.0


func reset() -> void:
	legs = 0.0
	arms = 0.0
	turn = 0.0
	_busy_sec = 0.0
	_ground_sec = 0.0


## The hands are needed for this long from now on.
func keep_weapon_up(sec: float) -> void:
	_busy_sec = maxf(_busy_sec, sec)


func free_hands() -> void:
	_busy_sec = 0.0


## `planar`: velocity to the right and ahead.
func update(character: Character, planar: Vector2, delta: float) -> void:
	_busy_sec = maxf(0.0, _busy_sec - delta)
	_ground_sec = _ground_sec + delta if character.on_ground else 0.0
	var running: bool = character.sprinting and not character.crouching and not character.sliding and not character.dodging
	legs = _approach(legs, running, rate * delta)
	var free: bool = running and _ground_sec > GROUND_SEC and _busy_sec <= 0.0 and not character.weapons.aim.active
	arms = _approach(arms, free, (arms_up_rate if running and not free else rate) * delta)
	if arms > 0.0:
		turn = clampf(atan2(-planar.x, planar.y), -MAX_TURN, MAX_TURN) * arms
	else:
		turn = 0.0


func _approach(value: float, wanted: bool, step: float) -> float:
	value = lerpf(value, FULL if wanted else 0.0, 1.0 - exp(-step))
	return value if wanted or value > NONE else 0.0
