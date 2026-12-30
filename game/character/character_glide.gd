class_name CharacterGlide
extends RefCounted
## A cheap step for bots on open, all but level floor. The engine's full movement tries the hull against everything several times a tick, which is most
## of what a bot costs. Where the floor is flat, nothing is near and the bot already stands on it, the result is known beforehand: it ends
## up where its speed takes it. One ray and one overlap test make sure of that; in every other case, and every `FULL_EVERY` ticks
## anyway, the full movement runs. Never for the player at this machine.
##
## This is the one shortcut of ticket #64 that is not exact: along the ground a step ends within a tenth of a millimetre of
## where the full movement would, and on uneven ground a few millimetres higher or lower until the next full one.
## `ENABLED = false` takes it out again.

const ENABLED: bool = true
const FULL_EVERY: int = 16
## Farther than this in one tick, metres: the full movement. A roll and nothing else is that fast.
const MAX_STEP: float = 0.16
## Free space asked for around the hull. More than half of MAX_STEP, since it is tested half-way.
const CLEARANCE: float = 0.09
## Off the floor for the overlap test, or it would find that.
const LIFT: float = 0.012
## How high the engine lets a body rest above level floor (its safety margin is 1 mm).
const LOWEST_GAP: float = -0.0001
const HIGHEST_GAP: float = 0.0011
## Floor that slopes by less than this, as the height of its normal, is level: a little over one degree, for the uneven ground of the arena.
const LEVEL: float = 0.9998

static var _made: int = 0

var _body: Character
var _hull_radius: float
var _height: float = 0.0
var _hull: CylinderShape3D = CylinderShape3D.new()
var _around: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
var _down: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _until_full: int = 0


func _init(body: Character) -> void:
	_body = body
	_hull_radius = body.tuning.hull_radius
	_hull.radius = _hull_radius + CLEARANCE
	_made += 1
	_until_full = _made % FULL_EVERY # Not all of them on the same tick.
	_hull.margin = 0.0
	_around.shape = _hull
	_around.exclude = [body.get_rid()]
	_down.collision_mask = Layers.WORLD # Not on somebody's head: they walk away.


## Moves the body if that is safe; otherwise nothing has happened and the full movement has to.
func step(delta: float) -> bool:
	_until_full -= 1
	if _until_full <= 0:
		_until_full = FULL_EVERY
		return false
	if _body == Game.local_player or _body.is_on_wall() or _body.get_floor_normal().y < LEVEL:
		return false
	var motion: Vector3 = _body.velocity * delta
	if motion.y != 0.0 or motion.length_squared() > MAX_STEP * MAX_STEP:
		return false
	var from: Vector3 = _body.global_position
	var to: Vector3 = from + motion
	var space: PhysicsDirectSpaceState3D = _body.get_world_3d().direct_space_state
	_down.from = to + Vector3.UP * 0.5
	_down.to = to + Vector3.DOWN * 0.1
	var floor_hit: Dictionary = space.intersect_ray(_down)
	if floor_hit.is_empty() or floor_hit.normal.y < LEVEL:
		return false
	# Along the floor, up or down with it.
	var normal: Vector3 = floor_hit.normal
	to.y -= (normal.x * motion.x + normal.z * motion.z) / normal.y
	var gap: float = to.y - floor_hit.position.y
	# On a slope the rim of the hull touches first.
	if gap < LOWEST_GAP or gap > HIGHEST_GAP + _hull_radius * sqrt(1.0 - normal.y * normal.y):
		return false
	var height: float = _body.get_hull_height()
	if height != _height: # Setting it makes the engine build the shape anew.
		_height = height
		_hull.height = height
	_around.collision_mask = _body.collision_mask
	_around.transform = Transform3D(Basis.IDENTITY, (from + to) * 0.5 + Vector3.UP * (height * 0.5 + LIFT))
	if not space.intersect_shape(_around, 1).is_empty():
		return false
	_body.global_position = to
	return true
