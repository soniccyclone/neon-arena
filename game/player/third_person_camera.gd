class_name ThirdPersonCamera
extends RefCounted
## Where the camera of the third-person view sits: over the right shoulder, so that neither the avatar nor the gun is in front of
## what is aimed at. It hangs rigidly on the eye, with no lag of its own; only the way back out after a wall is eased.
## With a wall at the shoulder it goes over the head instead, with one behind it comes closer. Numbers: `ViewTuning`, Third person.

## Of the ball that must fit where the camera is. The corners of the near plane (0.05 m) are within it, at any field of view.
const RADIUS: float = 0.15
## Nearer than this to the eye the avatar would fill the picture and is not drawn; drawn again a little further out.
const TOO_NEAR: float = 0.42
const NEAR_AGAIN: float = 0.52
## Feelers to both sides of the way back see a corner before the camera gets there, and bring it part of the way in early.
const FEELER_ANGLE: float = 0.22
const FEELER_SHARE: float = 0.35
## A window: open where the camera would go, but wall this far to the left, to the right and below. From behind it one would see little else.
const WINDOW_SIDE: float = 1.1
const WINDOW_BELOW: float = 1.0

## Set by `Perf`, see there.
static var perf_counting: bool = false
static var perf_asks: bool = false
static var perf_core: RefCounted

## The camera is so close to the head that the body should not be drawn.
var too_near: bool = false

var _tuning: ViewTuning
var _character: Character
var _ball: SphereShape3D = SphereShape3D.new()
## Right, up and back from the eye along the axes of the aim, metres. Negative: not placed yet.
var _side: float = -1.0
var _rise: float = -1.0
var _back: float = -1.0


func _init(character: Character, tuning: ViewTuning) -> void:
	_character = character
	_tuning = tuning
	_ball.radius = RADIUS


## The next `place` goes straight to where the camera belongs (respawn, change of view).
func reset() -> void:
	_side = -1.0


## `aim` is the direction of the shots. The camera is turned in a little, so that the shots cross the middle of the picture
## `third_person_cross` metres out; that turn hardly ever changes, so the view turns with the mouse exactly as in first person.
func place(eye: Vector3, aim: Basis, delta: float) -> Transform3D:
	var wanted: Vector3 = _tuning.third_person_offset
	var fresh: bool = _side < 0.0
	var out: float = 1.0 if fresh else 1.0 - exp(-_tuning.third_person_out_rate * delta)
	var into: float = 1.0 if fresh else 1.0 - exp(-_tuning.third_person_in_rate * delta)
	_side = minf(lerpf(_side, wanted.x, out), _sweep(eye, aim.x * wanted.x))
	var shoulder: Vector3 = eye + aim.x * _side
	var rise: float = wanted.y + (wanted.x - _side)
	_rise = minf(lerpf(_rise, rise, out), _sweep(shoulder, aim.y * rise))
	shoulder += aim.y * _rise
	var hard: float = _sweep(shoulder, aim.z * wanted.z)
	var soft: float = minf(minf(hard, _feel(shoulder, aim, wanted.z)), _get_window(eye, aim, wanted.z))
	# Past the corner of a house the camera has room, but the house would hide the avatar.
	var hidden: Dictionary = Hitscan.cast_world(_character, eye, shoulder + aim.z * hard)
	if not hidden.is_empty():
		soft = minf(soft, maxf(0.0, (hidden.position - eye).dot(aim.z) - RADIUS))
	_back = minf(lerpf(_back, soft, out if soft > _back else into), hard)
	var at: Vector3 = Vector3(_side, _rise, _back)
	too_near = at.length() < (NEAR_AGAIN if too_near else TOO_NEAR)
	var to_cross: Vector3 = Vector3(-at.x, -at.y, -_tuning.third_person_cross - at.z)
	return Transform3D(aim * Basis.looking_at(to_cross, Vector3.UP), eye + aim * at)


## How far the ball gets along `motion`.
func _sweep(from: Vector3, motion: Vector3) -> float:
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = _ball
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = motion
	query.collision_mask = Layers.WORLD
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_CAMERA)
	var share: float = _character.get_world_3d().direct_space_state.cast_motion(query)[0]
	if perf_asks: perf_core.leave()
	return share * motion.length()


func _feel(from: Vector3, aim: Basis, distance: float) -> float:
	var nearest: float = distance
	for angle: float in [-FEELER_ANGLE, FEELER_ANGLE]:
		var hit: Dictionary = Hitscan.cast_world(_character, from, from + aim.z.rotated(aim.y, angle) * distance)
		if not hit.is_empty():
			nearest = minf(nearest, lerpf(distance, from.distance_to(hit.position), FEELER_SHARE))
	return nearest


## How far back the wall is if there is only a window behind, else `distance`. A doorway is open below, and the camera follows through it.
func _get_window(eye: Vector3, aim: Basis, distance: float) -> float:
	var wall: float = 0.0
	for beside: Vector3 in [aim.x * WINDOW_SIDE, -aim.x * WINDOW_SIDE, -aim.y * WINDOW_BELOW]:
		var hit: Dictionary = Hitscan.cast_world(_character, eye + beside, eye + beside + aim.z * distance)
		if hit.is_empty():
			return distance
		wall = maxf(wall, (eye + beside).distance_to(hit.position))
	return maxf(0.0, wall - RADIUS)
