class_name BotVault
extends RefCounted
## Jumping over low cover instead of walking round it. The navmesh knows nothing about jumps, so this looks for
## shortcuts on top of the path: where the straight line to a later stretch of it crosses something low enough,
## the bot runs along the line, jumps, and plans a new path once it is across. Works from the collision geometry only.
## `BotNav` owns it: `look()` finds a jump, `steer()` carries it out.

## Distance between the places at which the line is measured. Less than the width of the hull, so nothing slips through.
const STEP: float = 0.35
## Lines tried in full per look, best first.
const MAX_SURVEYS: int = 2
const LOOK_SEC: float = 0.2
## After a decision against a jump, or one that failed, before the next look.
const REST_SEC: float = 3.0
## Longest time for a whole jump, run-up included.
const LIMIT_SEC: float = 3.5
## The jump is timed to reach the height of the obstacle this long before the hull does.
const LEAD_SEC: float = 0.04
## Slower than this along the line, or farther off its direction, the bot does not take off.
const MIN_SPEED: float = 2.5
const MIN_ALIGNMENT: float = 0.95
## Nor nearer to the obstacle than this share of the distance it takes to rise.
const TOO_LATE: float = 0.85
## The obstacle may be met this much sooner than on the exact line, metres. Anything before that is another one.
const SLACK: float = 0.6
## Never lands farther below its take-off than this.
const MAX_DROP: float = 1.0
## While a line is measured over several ticks the bot walks on: no jump if that took it farther than this off the line.
const MAX_STRAY: float = 0.9

enum Verdict { NO, YES, NOT_YET }

## Set by `Perf`, see there.
static var perf_deep: bool = false
static var perf_counting: bool = false
static var perf_asks: bool = false
static var perf_core: RefCounted

## On the way to a jump or in the middle of one.
var active: bool = false
var jumped: bool = false
## Jumps that got across, and those that did not (tests, statistics).
var done_count: int = 0
var miss_count: int = 0

## Physics tick in which a bot last measured a line: one per tick is enough (`PerfSwitches.one_dear_thought`).
static var _measured_in: int = -1

var _brain: BotBrain
## Lines of this look that were measured in earlier ticks and led to nothing.
var _tried: int = 0
var _next_look: float = 0.0
## When the look after this one is due, however many ticks this one takes.
var _look_after: float = 0.0
var _started: float = 0.0
var _jumped_at: float = 0.0
var _hull: CylinderShape3D = CylinderShape3D.new()
var _sweep: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
var _ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()

# --- The line: distances are measured along it from `_from` ---
var _from: Vector3
var _direction: Vector3
## Where the hull touches the obstacle, and where it has left it behind.
var _near: float = 0.0
var _end: float = 0.0
## Ground at the take-off, and the highest point of the obstacle.
var _base: float = 0.0
var _peak: float = 0.0

# --- Measuring it, over several ticks if the tries of one do not do ---
var _measuring: bool = false
var _landing: Vector3
var _length: float = 0.0
## Measured up to here, the ground there, and that of every step so far.
var _at: float = 0.0
var _floor: float = 0.0
var _floors: PackedFloat32Array = []
var _limit: float = 0.0
var _arrives_at: float = -INF


func _init(brain: BotBrain) -> void:
	_brain = brain
	var tuning: MovementTuning = brain.character.tuning
	_hull.radius = tuning.hull_radius
	_hull.height = tuning.stand_height
	_hull.margin = 0.0
	_sweep.shape = _hull
	_sweep.collision_mask = Layers.WORLD
	_ray.collision_mask = Layers.WORLD


func reset() -> void:
	active = false
	jumped = false
	_stop_measuring()
	_next_look = 0.0


## Gives up a jump. In the air there is nothing to give up.
func cancel() -> void:
	_stop_measuring()
	if not jumped:
		active = false


## The same, and for a while no other: otherwise it would pick the same one again on the next look.
func give_up() -> void:
	if active and not jumped:
		_rest()


func abort() -> void:
	_stop_measuring()
	active = false
	jumped = false


## A line measured in part counts for nothing: on the next path all lines are new.
func _stop_measuring() -> void:
	if _measuring:
		_measuring = false
		_tried = 0


## The highest obstacle a bot jumps at, above its feet.
func get_height() -> float:
	return _brain.character.tuning.jump_height - _brain.tuning.vault_margin


## Whether `look()` would look at all now. Handing it the path costs more than most of its looks.
func is_due() -> bool:
	return _brain.now >= _next_look and _brain.skill.vault_use > 0.0


## Looks for a jump along the path to come. `corners` starts with the next corner. True if there is one to take now.
func look(corners: PackedVector3Array) -> bool:
	if perf_deep: # Once more, as a zone.
		perf_deep = false
		perf_core.enter(PerfZones.Id.VAULT)
		var told: bool = look(corners)
		perf_core.leave()
		perf_deep = true
		return told
	var me: Character = _brain.character
	if not is_due():
		return false
	if _tried == 0:
		_look_after = _brain.now + LOOK_SEC
	_next_look = maxf(_look_after, _brain.now) if PerfSwitches.bots_take_turns else _brain.now + LOOK_SEC
	if corners.size() < 2 or not me.is_on_floor() or me.dodging or me.sliding or me.crouching:
		if PerfSwitches.bots_take_turns:
			_tried = 0
			_next_look = _brain.now + LOOK_SEC
		return false
	var landings: PackedVector2Array = [] # (metres saved, index)
	var points: PackedVector3Array = []
	var walked: float = 0.0
	var at: Vector3 = me.get_global_position()
	for corner: Vector3 in corners:
		var length: float = at.distance_to(corner)
		var pieces: int = maxi(1, ceili(length / 1.5))
		for i: int in range(1, pieces + 1):
			var point: Vector3 = at.lerp(corner, float(i) / pieces)
			var straight: float = _flat(me.get_global_position(), point)
			var saved: float = walked + length * i / pieces - straight
			if straight < _brain.tuning.vault_range and saved >= _brain.tuning.vault_min_saving:
				landings.append(Vector2(saved, points.size()))
				points.append(point)
		walked += length
		at = corner
		if walked > _brain.tuning.vault_range * 2.0:
			break
	landings.sort()
	var tried: int = _tried
	_tried = 0
	var surveys: int = 0
	for i: int in range(landings.size() - 1, -1, -1):
		var landing: Vector3 = points[int(landings[i].y)]
		if not _is_low(landing):
			continue
		if surveys == MAX_SURVEYS:
			break
		surveys += 1
		if PerfSwitches.bots_take_turns:
			if surveys <= tried:
				continue
			_tried = surveys # Where to go on if it comes to nothing.
			_begin(landing)
			_measuring = true
			return go_on()
		if PerfSwitches.one_dear_thought:
			if surveys <= tried:
				continue
			if _measured_in == Engine.get_physics_frames(): # The rest of the look in the next tick.
				_tried = surveys - 1
				_next_look = _brain.now
				return false
			_measured_in = Engine.get_physics_frames()
		_begin(landing)
		if _survey(1 << 30) == Verdict.YES:
			return _decide()
	return false


## A line has been measured in part: `go_on` is what is due, not `look`.
func is_measuring() -> bool:
	return _measuring


## The next tries on a line, when it is this bot's turn. True if there is a jump to take now.
func go_on() -> bool:
	_next_look = _brain.now # Until there is an answer.
	if not _brain.world.turns.may_search(_brain.id):
		return false
	var found: Verdict = _survey(BotTurns.TRIES)
	if found == Verdict.NOT_YET:
		return false
	_measuring = false
	if found == Verdict.NO:
		if _tried >= MAX_SURVEYS:
			_tried = 0
			_next_look = _look_after
		return false
	_tried = 0
	_next_look = _look_after
	var me: Character = _brain.character
	if not me.is_on_floor() or me.dodging or me.sliding or me.crouching:
		return false
	var walked: Vector3 = me.get_global_position() - _from
	var along: float = walked.dot(_direction)
	walked.y = 0.0
	if (walked - _direction * along).length() > MAX_STRAY or _near - _get_rise_sec() * me.tuning.run_speed < along:
		return false
	return _decide()


## There is a jump. Whether the bot is one to take it.
func _decide() -> bool:
	if _brain.rng.randf() >= _brain.skill.vault_use:
		_next_look = _brain.now + REST_SEC
		return false
	active = true
	jumped = false
	_started = _brain.now
	return true


## The direction to move in, while `active`. Jumps when it is time and notices when it is over.
func steer() -> Vector3:
	var me: Character = _brain.character
	var along: float = (me.get_global_position() - _from).dot(_direction)
	_brain.crouch = false
	if jumped:
		if _brain.now - _jumped_at > 0.1 and me.is_on_floor(): # The floor check is a tick behind the jump.
			if along >= _end:
				done_count += 1
				abort()
			elif me.get_global_position().y < _base + me.tuning.step_height:
				_fail()
	else:
		var way: Vector3 = Vector3(me.get_velocity().x, 0.0, me.get_velocity().z)
		if along > _near or me.dodging or not me.is_on_floor():
			_rest()
		elif _near - along < way.length() * _get_rise_sec() + SLACK and way.length() > MIN_SPEED \
				and way.normalized().dot(_direction) > MIN_ALIGNMENT:
			# From where the bot really is and the way it really goes, which is never quite the line.
			var gap: float = _cast(me.get_global_position() + Vector3.UP * me.tuning.step_height, way * _get_rise_sec())
			if gap < TOO_LATE:
				_rest()
			elif gap < 1.0:
				_brain.jump()
				jumped = true
				_jumped_at = _brain.now
	if active and _brain.now - _started > LIMIT_SEC:
		_fail()
	return steer_ahead()


## Along the line, and back to it.
func steer_ahead() -> Vector3:
	var me: Vector3 = _brain.character.get_global_position()
	var along: float = (me - _from).dot(_direction)
	return _brain.flat_direction_to(_from + _direction * (maxf(_end, along) + 2.0))


func _fail() -> void:
	miss_count += 1
	_rest()


func _rest() -> void:
	abort()
	_next_look = _brain.now + REST_SEC


## Seconds from the take-off until the feet are above the obstacle.
func _get_rise_sec() -> float:
	var tuning: MovementTuning = _brain.character.tuning
	var up: float = tuning.get_jump_velocity()
	return (up - sqrt(maxf(0.0, up * up - 2.0 * tuning.gravity * (_peak - _base)))) / tuning.gravity + LEAD_SEC


## Cheap first check with two rays: something in the way at knee height, nothing at the height of a jump.
func _is_low(point: Vector3) -> bool:
	var feet: Vector3 = _brain.character.get_global_position()
	var knee: Vector3 = Vector3.UP * (_brain.character.tuning.step_height + 0.15)
	var over: Vector3 = Vector3.UP * (get_height() + 0.2)
	return _is_blocked(feet + knee, point + knee) and not _is_blocked(feet + over, point + over)


func _begin(point: Vector3) -> void:
	var me: Character = _brain.character
	_landing = point
	_from = me.get_global_position()
	_length = _flat(_from, point)
	_direction = _brain.flat_direction_to(point)
	_near = -1.0
	_end = -1.0
	_floor = _from.y
	_floors = [_floor]
	_arrives_at = -INF
	_limit = _length
	_at = 0.0


## Measures the ground under the whole line with the hull: walkable up to one obstacle that a jump clears, with
## headroom, and ground that belongs to the navmesh behind it, also as far as the jump may carry. Goes on where it stopped, for about `tries` tries.
func _survey(tries: int) -> Verdict:
	var me: Character = _brain.character
	var step: float = me.tuning.step_height
	while _at < _limit:
		if tries <= 0:
			return Verdict.NOT_YET
		tries -= 2
		var at: float = _length if _at < _length and _at + STEP > _length else _at + STEP # The landing itself is always measured.
		_at = at
		var place: Vector3 = _from + _direction * at
		var y: float = _measure(place, (_base if _near >= 0.0 else _floor) + get_height())
		if is_nan(y):
			if _end >= 0.0 and at > _length:
				break # Something high behind the landing only stops the flight.
			return Verdict.NO
		if _near < 0.0:
			if y == -INF or _floor - y > step:
				return Verdict.NO
			if y - _floor > step:
				_near = _find_face(at, _floor)
				_peak = y
				# Up a slope the take-off is lower than the foot of the obstacle.
				_base = _floor
				for i: int in mini(_floors.size(), ceili(me.tuning.run_speed * _get_rise_sec() / STEP) + 1):
					_base = minf(_base, _floors[-1 - i])
				if _peak - _base > get_height():
					return Verdict.NO
				var reach: float = _near - _get_rise_sec() * me.tuning.run_speed
				if reach < 0.3:
					return Verdict.NO # No room for a run-up.
				_limit = maxf(_length, _near + _get_flight(me.tuning.sprint_speed))
		elif y < _base - MAX_DROP:
			return Verdict.NO
		elif _end < 0.0:
			_peak = maxf(_peak, y)
			if _peak - _base > get_height():
				return Verdict.NO
			if y - _base <= step:
				_end = at
				if not _is_on_mesh(Vector3(place.x, y, place.z)):
					return Verdict.NO
		elif at <= _length and y - _floor > step:
			return Verdict.NO # A second obstacle.
		_floor = y
		_floors.append(y)
		if at <= _length:
			_arrives_at = y
	if _near < 0.0:
		return Verdict.NO
	if _end < 0.0: # It ends on top.
		if not _is_on_mesh(Vector3(_landing.x, _arrives_at, _landing.z)):
			return Verdict.NO
		_end = _near + me.tuning.hull_radius
	if absf(_arrives_at - _landing.y) > 0.6:
		return Verdict.NO
	# Large blocks are hollow to the measurements above, but not to a hull that flies into them.
	var free: float = _cast(Vector3(_from.x, _base + get_height(), _from.z) + _direction * maxf(0.0, _near - 0.3), _direction * (_end - _near + 0.3))
	return Verdict.YES if free >= 1.0 else Verdict.NO


## Height of the ground under the hull at `place`, coming down from `top`. NAN: no room there. -INF: no ground.
func _measure(place: Vector3, top: float) -> float:
	_sweep.transform = Transform3D(Basis.IDENTITY, Vector3(place.x, top + _hull.height * 0.5, place.z))
	_sweep.motion = Vector3.ZERO
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_VAULT_ROOM)
	var inside: Array[Dictionary] = _brain.character.get_world_3d().get_direct_space_state().intersect_shape(_sweep, 1)
	if perf_asks: perf_core.leave()
	if not inside.is_empty():
		return NAN # A cast ignores what it starts in.
	var down: float = get_height() + MAX_DROP + 0.5
	var free: float = _cast(Vector3(place.x, top, place.z), Vector3.DOWN * down)
	return -INF if free >= 1.0 else top - free * down


## Where exactly the hull runs into the obstacle that was measured at `at`.
func _find_face(at: float, ground: float) -> float:
	var start: float = maxf(0.0, at - 2.0 * STEP)
	var from: Vector3 = _from + _direction * start
	from.y = ground + _brain.character.tuning.step_height
	return start + _cast(from, _direction * STEP * 2.0) * STEP * 2.0


## Share of `motion` the hull can travel with its feet starting at `feet`.
func _cast(feet: Vector3, motion: Vector3) -> float:
	_sweep.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * _hull.height * 0.5)
	_sweep.motion = motion
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_VAULT_CAST)
	var share: float = _brain.character.get_world_3d().get_direct_space_state().cast_motion(_sweep)[0]
	if perf_asks: perf_core.leave()
	return share


## How far past the front of the obstacle a jump at `speed` comes down.
func _get_flight(speed: float) -> float:
	var tuning: MovementTuning = _brain.character.tuning
	return speed * (2.0 * tuning.get_jump_velocity() / tuning.gravity - _get_rise_sec())


func _is_on_mesh(place: Vector3) -> bool:
	if _brain.world.ground.is_on_mesh(place, 0.45):
		return true
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_ON_MESH)
	var on_mesh: Vector3 = NavigationServer3D.map_get_closest_point(_brain.nav.agent.get_navigation_map(), place)
	if perf_asks: perf_core.leave()
	return absf(on_mesh.y - place.y) < 0.5 and _flat(on_mesh, place) < 0.5


func _is_blocked(from: Vector3, to: Vector3) -> bool:
	_ray.from = from
	_ray.to = to
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_VAULT_LINE)
	var hit: Dictionary = _brain.character.get_world_3d().get_direct_space_state().intersect_ray(_ray)
	if perf_asks: perf_core.leave()
	return not hit.is_empty()


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()
