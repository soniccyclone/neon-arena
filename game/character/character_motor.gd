class_name CharacterMotor
extends RefCounted
## Source-style movement for a Character: friction with stop speed, wish-speed acceleration,
## capped air acceleration (air-strafing), buffered jump, crouch hull, step up/down. Slides and dodge
## rolls take over the horizontal part while they last.
##
## The same rules exist twice: here with CharacterDodge, CharacterSlide and CharacterStamina, and in C++ (`NeonMotor`, native/src/neon_motor*.cpp), which
## runs where the library is there (`PerfSwitches.native_motor`). Change one, change the other: tests/test_native_motor.gd holds them against each other.

const WALKABLE_SNAP_MARGIN: float = 0.05
## A step-up moves at least this far forward. The hull's bottom rim is slightly rounded, so a
## shallower overlap would rest on the rim and look like a steep slope.
const MIN_STEP_ADVANCE: float = 0.06
const STEP_DOWN_NUDGE: float = 0.02
## Sprinting counts (and costs stamina) once this much faster than a run.
const SPRINT_MARGIN: float = 0.1
## How a dead body floats: slowed down by this much, and lifted back to the surface.
const FLOAT_DRAG: float = 10.0
const FLOAT_LIFT: float = 45.0
const FLOAT_HEIGHT: float = 0.12
## Feet of a body below the surface, at most. Less than `MovementTuning.dead_eye_height`.
const MAX_DIVE: float = 0.2
## A body that stands still is not tried against the map again (`_is_at_rest`) before anything can have changed: after so many moves in a row
## that left everything exactly as it was, with no enemy this near, and for so many ticks (in a sandbox the floor itself may go).
const REST_AFTER: int = 2
const REST_ALONE: float = 1.6
const REST_TICKS: int = 32
## Speed that something in the way has taken, m/s: more than rounding makes.
const LOST: float = 0.001

## Set by `Perf`, see there.
static var perf_deep: bool = false
static var perf_counting: bool = false
static var perf_asks: bool = false
static var perf_core: RefCounted

var dodge: CharacterDodge

var _body: Character
var _tuning: MovementTuning
var _jump_was_held: bool = false
var _jump_buffer: float = 0.0
var _step_distance: float = 0.0
var _slide: CharacterSlide
## Thrown since the last tick: it starts in the air, whatever the floor check of the last move says.
var _launched: bool = false
## Horizontal speed limit of the flight after a throw, or 0. It only ever falls, so nothing can be gained above the normal limit.
var _thrown_limit: float = 0.0
## Flat direction of the last throw, what is left of its speed, and how long that is still kept from the body's own
## movement (`_keep_throw`).
var _throw_dir: Vector3 = Vector3.ZERO
var _throw_speed: float = 0.0
var _throw_left: float = 0.0
## The lunge of a swing: speed on top of the body's own, and for how many more moves (`lunge`).
var _surge: Vector3 = Vector3.ZERO
var _surge_left: int = 0
## Moves in a row that changed nothing, where, and the ticks since that were spared.
var _still_moves: int = 0
var _still_at: Transform3D = Transform3D.IDENTITY
var _still_normal: Vector3 = Vector3.ZERO
var _rested: int = 0
## `NeonMotor`, or null: then the scripts do it. While there is one it holds the state, and the variables above are out of date until `show`.
var _fast: RefCounted = null


func _init(body: Character) -> void:
	_body = body
	_tuning = body.tuning
	_slide = CharacterSlide.new(body)
	dodge = CharacterDodge.new(body)
	body.floor_max_angle = deg_to_rad(_tuning.max_slope_deg)
	body.floor_snap_length = _tuning.step_height
	choose()


## C++ or script, as the switches say; also in the middle of a match. A roll, a throw or a held key goes on.
func choose() -> void:
	var wanted: bool = PerfSwitches.native_motor and Native.is_available()
	if wanted and _fast == null:
		_fast = Native.make(&"NeonMotor")
		_fast.setup(_body, _body.weapons, dodge, _body.stamina, _tuning, _body._hull, _body.floor_max_angle)
		_fast.set_side(_body.team, _body.alive)
		_fast.set_state(_get_state())
		_fast.setup_run(_body.intent, _body.weapons.aim, KillZone)
	elif not wanted and _fast != null:
		show()
		leave()
		_fast = null
	if _fast != null:
		_fast.set_switches(PerfSwitches.native_mover, PerfSwitches.rest_while_turning)
	_body.stamina.fast = _fast
	_body.fast = _fast if PerfSwitches.native_characters else null


## Another team, or dead, or alive again.
func note_side() -> void:
	wake()
	if _fast != null:
		_fast.set_side(_body.team, _body.alive)


## The body leaves the match.
func leave() -> void:
	if _fast != null:
		_fast.leave()


## Everything that lasts from tick to tick, in the order of `NeonMotor::get_state`.
func _get_state() -> PackedFloat64Array:
	var way: Vector3 = _body.dodge_direction
	var stamina: CharacterStamina = _body.stamina
	return [_jump_was_held, _jump_buffer, _step_distance, _launched, _thrown_limit, _throw_dir.x, _throw_dir.y, _throw_dir.z, _throw_speed, _throw_left,
			_still_moves, _rested, stamina.value, stamina._refill_wait, stamina.exhausted,
			_slide.active, _slide._time, _slide._cooldown, _slide._requested, _slide._crouch_was_held,
			dodge.active, dodge.progress, dodge._since_end, dodge._entry_speed, dodge._exit_speed, dodge._speed, dodge._flew, dodge._ticks, dodge._tick,
			way.x, way.y, way.z, _body.dodge_cut_short, _body.wants_sprint,
			_surge.x, _surge.y, _surge.z, _surge_left]


## Brings the variables of the scripts up to date, for tests and for changing over. Returns itself.
func show() -> CharacterMotor:
	if _fast == null:
		return self
	var state: PackedFloat64Array = _fast.get_state()
	_jump_was_held = state[0] != 0.0
	_jump_buffer = state[1]
	_step_distance = state[2]
	_launched = state[3] != 0.0
	_thrown_limit = state[4]
	_throw_dir = Vector3(state[5], state[6], state[7])
	_throw_speed = state[8]
	_throw_left = state[9]
	_still_moves = 0
	_rested = int(state[11])
	_body.stamina._refill_wait = state[13]
	_slide.active = state[15] != 0.0
	_slide._time = state[16]
	_slide._cooldown = state[17]
	_slide._requested = state[18] != 0.0
	_slide._crouch_was_held = state[19] != 0.0
	dodge._since_end = state[22]
	dodge._entry_speed = state[23]
	dodge._exit_speed = state[24]
	dodge._speed = state[25]
	dodge._flew = state[26] != 0.0
	dodge._ticks = int(state[27])
	dodge._tick = int(state[28])
	_surge = Vector3(state[34], state[35], state[36])
	_surge_left = int(state[37])
	return self


func reset() -> void:
	if _fast != null:
		_fast.reset()
		return
	_jump_buffer = 0.0
	_jump_was_held = false
	_step_distance = 0.0
	_launched = false
	_thrown_limit = 0.0
	_throw_left = 0.0
	_surge_left = 0
	_still_moves = 0
	_slide.reset()
	dodge.reset()


## The next tick tries the body against the world again, however still it stands.
func wake() -> void:
	_still_moves = 0
	if _fast != null:
		_fast.wake()


## For the next `ticks` moves the body goes `surge` (m/s) faster than it would. That is laid over its own speed and never mixed with it: walking, steering,
## friction, the speed limit, a jump, a slide, a roll go on underneath as if there were no lunge, and `velocity` between two ticks is the body's own.
## So a lunge cannot cost speed or cut anything short, and leaves nothing behind that could be saved up. 0 ends it; so do a throw, a death and a new life.
func lunge(surge: Vector3, ticks: int) -> void:
	if _fast != null:
		_fast.lunge(surge, ticks)
		return
	_surge = surge
	_surge_left = ticks


## Takes the body off the ground. From there on it has its normal air control, dodges included, which for a moment
## can bend and speed up the throw but not brake it.
func knock_back(impulse: Vector3) -> void:
	if _fast != null:
		_fast.knock_back(impulse)
		return
	_surge_left = 0
	_slide.cancel()
	dodge.cancel(_tuning.run_speed)
	var flat: Vector3 = Vector3(_body.get_velocity().x, 0.0, _body.get_velocity().z)
	var push: Vector3 = Vector3(impulse.x, 0.0, impulse.z)
	flat += push - push.normalized() * minf(0.0, flat.dot(push.normalized()))
	flat = flat.limit_length(_tuning.knockback_max_speed)
	_body.velocity = flat + Vector3.UP * maxf(_body.get_velocity().y, impulse.y)
	_thrown_limit = flat.length()
	_launched = impulse.y > 0.0
	_throw_dir = push.normalized()
	_throw_speed = flat.dot(_throw_dir)
	_throw_left = _tuning.knockback_hold_sec + _tuning.knockback_fade_sec if _tuning.knockback_hold_sec > 0.0 else 0.0
	_jump_buffer = 0.0
	_body.sprinting = false


func tick(intent: CharacterIntent, delta: float) -> void:
	if _fast != null:
		var stamina: CharacterStamina = _body.stamina
		stamina.value = _fast.tick(intent.move, intent.yaw, intent.jump, intent.crouch, intent.sprint, intent.dodge, _body.weapons.aim.progress, delta,
				stamina.value, stamina.exhausted, _body.crouching, _body.sprinting)
		return
	var grounded: bool = _body.is_on_floor() and not _launched
	_launched = false
	if grounded:
		_thrown_limit = 0.0
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	var jump_pressed: bool = intent.jump and not _jump_was_held
	if jump_pressed:
		_jump_buffer = _tuning.jump_buffer_sec + delta
	_jump_was_held = intent.jump
	var body: Character = _body
	var tuning: MovementTuning = _tuning
	var was_dodging: bool = dodge.active
	dodge.update(intent, grounded and jump_pressed, delta)
	# A dodge that starts on this tick combines with a jump. A roll under way is left by one, but only by a
	# press on the ground during the roll, not by a buffered one.
	var jumping: bool = grounded and _jump_buffer > 0.0 and (not dodge.active or not was_dodging or jump_pressed)
	_slide.update(intent, grounded, jumping, delta)
	var crouch: bool = intent.crouch or _slide.active or dodge.active
	if crouch != body.crouching:
		_update_crouch(crouch)
	var may_sprint: bool = _may_sprint(intent)
	var max_speed: float = tuning.crouch_speed if body.crouching else tuning.sprint_speed if may_sprint else tuning.run_speed
	if was_dodging and not dodge.active:
		# It neither costs the speed brought in nor adds any beyond the normal limit, except by a jump out of it.
		var speed: float = dodge.take_exit_speed(max_speed)
		var rolled: Vector3 = body.get_velocity()
		body.set_velocity(body.dodge_direction * speed + Vector3.UP * rolled.y)
		if not _tuning.knockback_dodge_escapes:
			body.set_velocity(_keep_throw(rolled, body.get_velocity()))
		# At sprint pace: a slide can start out of it.
		body.sprinting = true
	# Jumping skips this tick's friction, so a well-timed landing or a jump out of a slide keeps its speed.
	if jumping:
		_jump_buffer = 0.0
		grounded = false
		_body.velocity.y = _tuning.get_jump_velocity()
		_body.jumped.emit()

	# False on the ticks of a landing and a jump, so the sights stay up through a bunny hop with sprint held.
	body.wants_sprint = grounded and may_sprint and not dodge.active and not _slide.active
	if dodge.active:
		var before: Vector3 = body.get_velocity()
		dodge.apply(delta)
		if not tuning.knockback_dodge_escapes:
			body.set_velocity(_keep_throw(before, body.get_velocity()))
		body.velocity.y = 0.0 if grounded else body.get_velocity().y - tuning.gravity * delta * 0.5
	elif _slide.active:
		_slide.apply(intent, delta)
	else:
		var velocity: Vector3 = body.get_velocity()
		if grounded:
			velocity.y = 0.0
			velocity = _get_slowed(velocity, delta)
		else:
			velocity.y -= tuning.gravity * delta * 0.5
		if intent.move != Vector2.ZERO:
			velocity = _get_walked(velocity, intent, grounded, max_speed, delta)
		body.set_velocity(velocity)
	if _throw_left > 0.0:
		_throw_left = maxf(0.0, _throw_left - delta)
	_clamp_velocity()
	if _surge_left > 0:
		_move_lunging(grounded, delta)
	else:
		_move(grounded, delta)
	# `sprinting` goes by the speed really reached, so pushing against a wall is not a sprint; in the air it stays as it was at take-off
	# (a slide can start on landing). Stamina pays for the act of sprinting on the ground only: never for speed, and never in the air,
	# where it refills as usual.
	body.sprinting = (may_sprint if grounded else body.sprinting) and body.get_horizontal_speed() > tuning.run_speed + SPRINT_MARGIN
	body.stamina.tick(body.sprinting and grounded, delta)


## `velocity` with the acceleration towards where the controller wants to go.
func _get_walked(velocity: Vector3, intent: CharacterIntent, grounded: bool, max_speed: float, delta: float) -> Vector3:
	var input: Vector2 = intent.move.limit_length(1.0)
	var wish: Vector3 = Basis(Vector3.UP, intent.yaw) * Vector3(input.x, 0.0, -input.y)
	var amount: float = wish.length()
	var wish_speed: float = amount * max_speed
	if not grounded:
		return _get_accelerated(velocity, wish.normalized(), minf(wish_speed, _tuning.air_wish_speed_cap), wish_speed, _tuning.air_accelerate, delta)
	if not _body.wants_sprint and _body.weapons.aim.weapon != null:
		# Iron sights limit walking only: never the air, a slide, a roll or speed carried along.
		wish_speed = amount * _body.weapons.get_aimed_speed(max_speed)
	# A stick tilted a little asks for less speed, not for less grip, or friction would win at small tilts.
	var full_speed: float = wish_speed / amount if amount > 0.0 else 0.0
	return _get_accelerated(velocity, wish.normalized(), wish_speed, full_speed, _tuning.ground_accelerate, delta)


## Gravity and friction only, for corpses.
func tick_dead(delta: float) -> void:
	if _fast != null:
		_fast.tick_dead(delta)
		return
	var velocity: Vector3 = _body.get_velocity()
	if _body.is_on_floor():
		velocity.y = 0.0
		velocity = _get_slowed(velocity, delta)
	else:
		velocity.y -= _tuning.gravity * delta
	_body.set_velocity(velocity)
	_clamp_velocity()
	if _is_at_rest():
		return
	var before: Transform3D = _body.get_global_transform()
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_SLIDE)
	_body.move_and_slide()
	if perf_asks: perf_core.leave()
	_note_rest(before, velocity)


## A body in the sea: it dives a little, comes up and drifts to a stop, so the camera of the dead stays above the water.
func tick_afloat(surface: float, delta: float) -> void:
	_body.velocity *= exp(-FLOAT_DRAG * delta)
	var height: float = _body.get_global_position().y
	_body.velocity.y += (surface + FLOAT_HEIGHT - height) * FLOAT_LIFT * delta
	# Never so deep that the camera of the dead gets under the water: there is nothing drawn below it.
	_body.velocity.y = maxf(_body.velocity.y, minf(0.0, (surface - MAX_DIVE - height) / delta))
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_SLIDE)
	_body.move_and_slide()
	if perf_asks: perf_core.leave()


## Sprint only while moving mostly forward, and not when out of breath.
func _may_sprint(intent: CharacterIntent) -> bool:
	return intent.sprint and intent.move.y > 0.1 and not _body.crouching and not _body.stamina.exhausted


## `velocity` with the friction of the ground.
func _get_slowed(velocity: Vector3, delta: float) -> Vector3:
	var speed: float = Vector2(velocity.x, velocity.z).length()
	if speed < 0.01:
		return Vector3(0.0, velocity.y, 0.0)
	var drop: float = maxf(speed, _tuning.stop_speed) * _tuning.friction * delta
	var scale: float = maxf(0.0, speed - drop) / speed
	return Vector3(velocity.x * scale, velocity.y, velocity.z * scale)


## `before` with speed added along `dir` until its projection on that reaches `target_speed`.
func _get_accelerated(before: Vector3, dir: Vector3, target_speed: float, wish_speed: float, accel: float, delta: float) -> Vector3:
	var missing: float = target_speed - before.dot(dir)
	if missing <= 0.0:
		return before
	var velocity: Vector3 = before + dir * minf(missing, accel * wish_speed * delta)
	return _keep_throw(before, velocity) if _throw_left > 0.0 else velocity


## Gives back what the body's own movement (walking, steering, a dodge, never friction or a wall) has just taken from the speed
## along the throw, all of it during `knockback_hold_sec` and less and less during `knockback_fade_sec`. Movement across or
## along the throw stays, as long as the sum is not faster than the body was or would have been: resisting gains nothing.
## `velocity` is what the movement made of `before`; returns what it is to be.
func _keep_throw(before: Vector3, velocity: Vector3) -> Vector3:
	if _throw_left <= 0.0:
		return velocity
	_throw_speed = minf(_throw_speed, before.dot(_throw_dir))
	var now: float = velocity.dot(_throw_dir)
	if _throw_speed <= 0.0 or now >= _throw_speed:
		return velocity # Stopped already (by the ground, by a wall), or not resisting.
	var kept: float = lerpf(now, _throw_speed, minf(1.0, _throw_left / maxf(_tuning.knockback_fade_sec, 0.001)))
	var flat: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var fastest: float = maxf(flat.length(), Vector2(before.x, before.z).length())
	var across: Vector3 = (flat - _throw_dir * now).limit_length(sqrt(maxf(0.0, fastest * fastest - kept * kept)))
	return _throw_dir * kept + across + Vector3.UP * velocity.y


func _clamp_velocity() -> void:
	var velocity: Vector3 = _body.get_velocity()
	if velocity.y < -_tuning.max_fall_speed:
		velocity.y = -_tuning.max_fall_speed
		_body.velocity = velocity
	if dodge.active:
		_thrown_limit = 0.0
		return
	var flat: Vector2 = Vector2(velocity.x, velocity.z)
	var speed: float = flat.length()
	if _thrown_limit > 0.0:
		_thrown_limit = minf(_thrown_limit, speed)
	var limit: float = maxf(_tuning.max_horizontal_speed, _thrown_limit)
	if speed > limit:
		flat = flat.limit_length(limit)
		_body.velocity = Vector3(flat.x, velocity.y, flat.y)


func _move(grounded: bool, delta: float) -> void:
	var body: Character = _body
	var velocity_before: Vector3 = body.get_velocity()
	if velocity_before == Vector3.ZERO and _is_at_rest():
		return
	var before: Transform3D = body.get_global_transform()
	var start: Vector3 = before.origin
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_SLIDE)
	body.move_and_slide()
	if perf_asks: perf_core.leave()
	_note_rest(before, velocity_before)
	if grounded:
		if body.is_on_wall():
			if perf_deep: perf_core.enter(PerfZones.Id.STEP)
			_try_step_up(start, velocity_before, delta)
			if perf_deep: perf_core.leave()
		if not body.is_on_floor():
			if perf_deep: perf_core.enter(PerfZones.Id.STEP)
			_try_step_down()
			if perf_deep: perf_core.leave()
		if body.is_on_floor():
			var at: Vector3 = body.get_global_position()
			if absf((at - start).y) > 0.04:
				_smooth_step(at - start)
			if not body.crouching:
				_track_footsteps(start, at)
		return
	if body.is_on_floor():
		body.landed.emit(-velocity_before.y)
	else:
		body.velocity.y -= _tuning.gravity * delta * 0.5


## `_move` with the lunge on top: walls, steps, ledges and other bodies are met as by anybody that fast. On the ground only the flat part counts.
## Afterwards the body has its own speed again, less what stood in the way of that.
func _move_lunging(grounded: bool, delta: float) -> void:
	_surge_left -= 1
	var own: Vector3 = _body.get_velocity()
	var extra: Vector3 = _surge
	if grounded:
		extra.y = 0.0
	_body.set_velocity(own + extra)
	_move(grounded, delta)
	var now: Vector3 = _body.get_velocity()
	var free: Vector3 = own + extra
	if not grounded and not _body.is_on_floor():
		var fall: float = _tuning.gravity * delta * 0.5
		own.y -= fall
		free.y -= fall
	var lost: Vector2 = Vector2(now.x - free.x, now.z - free.z)
	if lost.length() > LOST:
		var wall: Vector2 = lost.normalized()
		var into: float = Vector2(own.x, own.z).dot(wall)
		if into < 0.0:
			own.x -= wall.x * into
			own.z -= wall.y * into
	if _body.is_on_floor():
		own.y = now.y
	else:
		var lift: float = now.y - free.y
		if absf(lift) > LOST and lift * own.y < 0.0:
			own.y = move_toward(own.y, 0.0, absf(lift))
	_body.set_velocity(own)


## The last moves left the body exactly where it was, without speed and on the same floor, and nothing has changed since: another one would do so again.
func _is_at_rest() -> bool:
	if _still_moves < REST_AFTER or _rested >= REST_TICKS or _body.get_velocity() != Vector3.ZERO:
		_rested = 0
		return false
	var at: Transform3D = _body.get_global_transform()
	if at.origin != _still_at.origin or (at.basis != _still_at.basis and not PerfSwitches.rest_while_turning) or not _is_alone():
		_rested = 0
		return false
	_rested += 1
	return true


## After a move that began at `before` with `velocity`.
func _note_rest(before: Transform3D, velocity: Vector3) -> void:
	if velocity != Vector3.ZERO or not _body.is_on_floor():
		_still_moves = 0
		return
	var at: Transform3D = _body.get_global_transform()
	var normal: Vector3 = _body.get_floor_normal()
	var same: bool = normal.is_equal_approx(_still_normal) if PerfSwitches.rest_while_turning else normal == _still_normal and at.basis == _still_at.basis
	if at != before or not same or _body.get_velocity() != Vector3.ZERO or not _is_alone():
		_still_moves = 0
	_still_moves += 1
	_still_at = at
	_still_normal = normal


## No enemy near enough to touch. The dead lie on the ground alone; teammates and the dead go through each other anyway.
func _is_alone() -> bool:
	if not _body.alive:
		return true
	var here: Vector3 = _body.get_global_position()
	for c: Character in Game.characters:
		if c.team != _body.team:
			var at: Vector3 = c.get_global_position()
			if absf(at.x - here.x) < REST_ALONE and absf(at.z - here.z) < REST_ALONE:
				return false
	return true


## Repeats a blocked ground move raised by the step height; keeps it only if it gets farther and
## ends on walkable ground.
func _try_step_up(start: Vector3, velocity_before: Vector3, delta: float) -> void:
	var motion: Vector3 = Vector3(velocity_before.x, 0.0, velocity_before.z) * delta
	if motion.length() < 0.0005:
		return
	motion = motion.normalized() * maxf(motion.length(), MIN_STEP_ADVANCE)
	var hit: KinematicCollision3D = KinematicCollision3D.new()
	var xf: Transform3D = Transform3D(_body.get_global_basis(), start)
	var up: Vector3 = Vector3.UP * _tuning.step_height
	if _test_step(xf, up, hit):
		up = hit.get_travel()
	xf.origin += up
	var velocity: Vector3 = Vector3(velocity_before.x, 0.0, velocity_before.z)
	if _test_step(xf, motion, hit):
		var wall: Vector3 = Vector3(hit.get_normal().x, 0.0, hit.get_normal().z).normalized()
		velocity = velocity.slide(wall)
		var rest: Vector3 = hit.get_remainder().slide(wall)
		xf.origin += hit.get_travel()
		motion = hit.get_travel() + (hit.get_travel() if _test_step(xf, rest, hit) else rest)
		xf.origin = start + up + motion
	else:
		xf.origin += motion
	if not _test_step(xf, Vector3.DOWN * (up.y + WALKABLE_SNAP_MARGIN), hit):
		return
	if hit.get_normal().angle_to(Vector3.UP) > _body.floor_max_angle:
		return
	xf.origin += hit.get_travel()
	var gained: float = _flat_distance(start, xf.origin) - _flat_distance(start, _body.get_global_position())
	if gained < 0.0001 or xf.origin.y - start.y < 0.01:
		return
	_body.global_position = xf.origin
	_body.velocity = velocity


func _test_step(from: Transform3D, motion: Vector3, hit: KinematicCollision3D) -> bool:
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_STEP)
	var blocked: bool = _body.test_move(from, motion, hit)
	if perf_asks: perf_core.leave()
	return blocked


## Backup for Godot's floor snap, which fails on the tick the hull grazes the face of the step it
## just left. Probes from slightly farther along instead.
func _try_step_down() -> void:
	var ahead: Vector3 = Vector3(_body.get_velocity().x, 0.0, _body.get_velocity().z).normalized() * STEP_DOWN_NUDGE
	var xf: Transform3D = _body.get_global_transform().translated(ahead)
	var hit: KinematicCollision3D = KinematicCollision3D.new()
	if not _test_step(xf, Vector3.DOWN * _tuning.step_height, hit):
		return
	if hit.get_normal().angle_to(Vector3.UP) > _body.floor_max_angle:
		return
	_body.global_position = xf.origin + hit.get_travel()
	_body.velocity.y = 0.0
	_body.apply_floor_snap()


## Hides instant height changes (steps, not slopes) from the camera.
func _smooth_step(moved: Vector3) -> void:
	var slope: float = tan(_body.get_floor_angle())
	var expected: float = Vector2(moved.x, moved.z).length() * slope + 0.04
	if absf(moved.y) > expected:
		_body.view_step_offset -= moved.y


func _track_footsteps(start: Vector3, at: Vector3) -> void:
	_step_distance += Vector2(at.x - start.x, at.z - start.z).length()
	if _step_distance >= _tuning.footstep_distance:
		_step_distance = 0.0
		_body.footstep.emit()


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


## Crouching in the air pulls the feet up (so crouch-jumps clear higher ledges) and keeps the
## head still; on the ground the head comes down.
func _update_crouch(wanted: bool) -> void:
	if wanted == _body.crouching:
		return
	_still_moves = 0
	var shift: float = _tuning.stand_height - _tuning.crouch_height
	var airborne: bool = not _body.is_on_floor()
	if wanted:
		_body.set_crouching(true)
		if airborne:
			_shift_feet(shift)
		return
	if airborne and not _test_step(_body.get_global_transform(), Vector3.DOWN * shift, null):
		_shift_feet(-shift)
		_body.set_crouching(false)
	elif _body.can_stand():
		_body.set_crouching(false)


func _shift_feet(amount: float) -> void:
	_body.global_position.y += amount
	_body.eye_height -= amount
