class_name PadInput
extends RefCounted
## The gamepad's side of a PlayerController: what the sticks mean, sprint on a click of the left one, aim assist, weapons picked
## directly. Buttons that do the same as a key are not here; they are in `PadLayout` and reach the controller as the same action.

## After landing, this long on the ground before the aim button can end a sprint: a bunny hop must not.
const LANDED_SEC: float = 0.1

var tuning: PadTuning = InputDevice.tuning

## Sprint switched on with a click of the stick ("toggle sprint").
var _sprinting: bool = false
var _sprint_latch: bool = false
## Aim was pressed after the sprint began, so aiming wins.
var _aim_wins: bool = false
var _no_forward_sec: float = 0.0
var _ground_sec: float = 0.0

var _character: Character


func _init(character: Character) -> void:
	_character = character


func reset() -> void:
	_sprinting = false
	_sprint_latch = false
	_aim_wins = false
	_no_forward_sec = 0.0


# --- Sticks -------------------------------------------------------------------------------------

## Cuts out the round dead zone in the middle and spreads the rest over 0..1, keeping the direction.
static func shape(stick: Vector2, dead_zone: float, full: float) -> Vector2:
	return stick.normalized() * clampf(inverse_lerp(dead_zone, full, stick.length()), 0.0, 1.0)


static func _get_stick(right: bool) -> Vector2:
	return InputDevice.get_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y) if right else InputDevice.get_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)


## For `CharacterIntent.move`: its length is the share of the walking speed.
func get_move() -> Vector2:
	var stick: Vector2 = shape(_get_stick(UserSettings.pad_southpaw), UserSettings.pad_dead_zone, tuning.full_tilt)
	return Vector2(stick.x, -stick.y)


## Radians to turn in `delta` seconds: x to the right, y up.
func get_turn(view: Vector2, delta: float) -> Vector2:
	var stick: Vector2 = shape(_get_stick(not UserSettings.pad_southpaw), UserSettings.pad_dead_zone, tuning.full_tilt)
	if stick == Vector2.ZERO:
		return Vector2.ZERO
	stick = stick.normalized() * pow(stick.length(), UserSettings.pad_curve)
	var zoom: float = _character.get_interpolated_zoom()
	var rate: float = delta / zoom * (1.0 - UserSettings.pad_aim_assist * get_closeness(view, zoom))
	return Vector2(stick.x * deg_to_rad(UserSettings.pad_look_x),
			(stick.y if UserSettings.pad_invert_y else -stick.y) * deg_to_rad(UserSettings.pad_look_y)) * rate


# --- Aim assist ---------------------------------------------------------------------------------

## 1 with the crosshair on a visible enemy, falling to 0 at `assist_margin_deg` beside one. `view`: yaw and pitch.
func get_closeness(view: Vector2, zoom: float = 1.0) -> float:
	if UserSettings.pad_aim_assist <= 0.0:
		return 0.0
	var best: float = 0.0
	var eye: Vector3 = _character.get_eye_position()
	for enemy: Character in Game.get_living_enemies(_character.team):
		var close: float = 1.0 - get_angle_beside(enemy, eye, view) / (deg_to_rad(tuning.assist_margin_deg) / zoom)
		if close > best and (_character.has_line_of_sight(enemy.get_aim_point()) or _character.has_line_of_sight(enemy.get_head_position())):
			best = close
	return best


## Angle between the crosshair and the edge of a body, 0 on it, INF out of range.
func get_angle_beside(enemy: Character, eye: Vector3, view: Vector2) -> float:
	var to: Vector3 = enemy.global_position - eye
	var flat: float = maxf(0.1, Vector2(to.x, to.z).length())
	if flat > tuning.assist_range:
		return INF
	var side: float = absf(angle_difference(view.x, atan2(-to.x, -to.z)))
	if side > PI * 0.5:
		return INF
	side = maxf(0.0, side * cos(view.y) - atan(tuning.assist_radius / flat))
	var above: float = view.y - clampf(view.y, atan2(to.y, flat), atan2(to.y + enemy.get_hull_height(), flat))
	return Vector2(side, above).length()


# --- Sprint -------------------------------------------------------------------------------------

## The left stick was clicked.
func press_sprint(crouched: bool) -> void:
	_sprint_latch = true
	if crouched:
		_sprinting = false # Never "off": out of a crouch a click means go.


func press_aim() -> void:
	_aim_wins = true


## Once per tick. `move` is the stick's.
func wants_sprint(move: Vector2, aiming: bool, delta: float) -> bool:
	var forward: bool = move.y > 0.0 and absf(move.angle_to(Vector2(0, 1))) <= deg_to_rad(tuning.sprint_cone_deg)
	var clicked: bool = _sprint_latch
	_sprint_latch = false
	if not UserSettings.pad_sprint_toggle:
		_sprinting = false
		return forward and Input.is_action_pressed(&"pad_sprint")
	var on_ground: bool = _character.is_on_floor() and not _character.sliding and not _character.dodging
	_ground_sec = _ground_sec + delta if on_ground else 0.0
	if move.y > 0.0:
		_no_forward_sec = 0.0
	elif on_ground:
		_no_forward_sec += delta
	if clicked:
		_sprinting = not _sprinting and move.y > 0.0
		_aim_wins = false
		_no_forward_sec = 0.0
	elif _no_forward_sec > tuning.sprint_release_sec or (aiming and _aim_wins and _ground_sec > LANDED_SEC):
		_sprinting = false
	return _sprinting and forward


# --- Weapons ------------------------------------------------------------------------------------

## The weapon after the one in hand, or after `pending`, which was picked but is not up yet.
func get_next_weapon(pending: StringName) -> StringName:
	var all: Array[WeaponInstance] = _character.weapons.weapons
	if all.is_empty():
		return &""
	return all[(all.find(_get_from(pending)) + 1) % all.size()].def.id


## The weapon of a slot; with several in it, the next one each time.
func get_slot_weapon(slot: int, pending: StringName) -> StringName:
	var in_slot: Array[WeaponInstance] = _character.weapons.get_slot(slot)
	return in_slot[(in_slot.find(_get_from(pending)) + 1) % in_slot.size()].def.id if not in_slot.is_empty() else &""


func _get_from(pending: StringName) -> WeaponInstance:
	return _character.weapons.get_weapon(pending) if not pending.is_empty() else _character.weapons.current
