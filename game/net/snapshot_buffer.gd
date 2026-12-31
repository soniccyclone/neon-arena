class_name SnapshotBuffer
extends RefCounted
## The last few states of one character that another machine moves, and where it was `delay` seconds ago: between two states that have both
## arrived, so that it moves evenly although packets come unevenly, twice, in the wrong order or not at all.
##
## States carry the clock of their sender. How far that is from ours is the average over the packets, so nobody has to agree on a time.
## Nothing is allocated after `_init`.
##
## The delay grows by itself on a bad connection, as far as it has to so that 97 of 100 states are there when they are needed, and goes back
## when the connection gets better. On a good one it stays at what it was made with.

const CAPACITY: int = 32
## Share of a packet's deviation that the estimate of the sender's clock follows.
const CLOCK_RATE: float = 0.05
## Off by more than this the sender's clock has stopped for a while (a hitch, a slow machine): start over with the new time.
const CLOCK_JUMP: float = 0.25
## Nothing new in time: the character moves on for this long, then waits.
const EXTRAPOLATE_SEC: float = 0.06
## And after this long it stands still, instead of running on the spot.
const STALL_SEC: float = 0.25
## TUNABLE. How much a bad connection may add to the delay, seconds. 0: nothing, others stutter instead.
const MOST_EXTRA: float = 0.1
## One state that was needed earlier than it came raises the delay by nearly this, one that came in time lowers it by 3 % of it. So the few that
## are lost on an ordinary line raise nothing: `EXTRAPOLATE_SEC` covers those.
const EXTRA_STEP: float = 0.004
const IN_TIME: float = 0.97
## Kept in hand beyond what is needed.
const EXTRA_MARGIN: float = 0.004
## The delay shown changes by so many seconds a second: others move 5 % slower or faster meanwhile, which nobody sees.
const DELAY_DRIFT: float = 0.05
## Farther apart than this speed allows (m/s, and a little): moved there, not run.
const TELEPORT_SPEED: float = 45.0
const TELEPORT_MARGIN: float = 1.5

## How far in the past the character is shown, seconds.
var delay: float = 0.08
## The least, as on a good connection.
var base_delay: float = 0.08
## How far crouching in the air lifts the feet at once, metres.
var crouch_shift: float = 0.0
var tick_sec: float = 1.0 / Engine.physics_ticks_per_second

## For tuning `delay`: states used, states that came when their moment was over, and ticks without a state to move towards.
var received: int = 0
var late: int = 0
var missed: int = 0
var sampled: int = 0

## Sorted by stamp, the oldest first; only the first `_count` are in use.
var _states: Array[NetState] = []
var _count: int = 0
## Our clock minus that of the sender.
var _offset: float = 0.0
var _synced: bool = false
## The delay that would have been enough for nearly all states so far.
var _needed: float = 0.0
## Moment of the sender's clock shown last. It never runs backwards.
var _shown: float = -INF


func _init(delay_sec: float = 0.08) -> void:
	delay = delay_sec
	base_delay = delay_sec
	_needed = delay_sec - EXTRA_MARGIN
	for i: int in CAPACITY:
		_states.append(NetState.new())


func is_empty() -> bool:
	return _count == 0


## Takes in a copy of `state`, which arrived at `now` by our clock.
func push(state: NetState, now: float) -> void:
	var sent: float = state.stamp * tick_sec
	var at: int = _count
	while at > 0 and _states[at - 1].stamp > state.stamp:
		at -= 1
	if at > 0 and _states[at - 1].stamp == state.stamp:
		return # Twice. The host repeats a state when it has no newer one.
	if not _synced:
		_offset = now - sent
		_synced = true
	elif absf(now - sent - _offset) > CLOCK_JUMP:
		_offset = now - sent
		_count = mini(_count, 1) # Keep what is on the screen, to move on from there.
		at = mini(at, _count)
		_shown = -INF
	else:
		_offset += (now - sent - _offset) * CLOCK_RATE
		if _count > 0 and _states[_count - 1].stamp < state.stamp: # Until now there was nothing newer than that one.
			_learn(now - _offset - _states[_count - 1].stamp * tick_sec)
	received += 1
	if at == 0 and _count > 0 and _shown > -INF:
		late += 1
		return # Older than everything still needed.
	if sent < _shown:
		late += 1
	if _count == CAPACITY:
		_drop_first()
		at -= 1
	var slot: NetState = _states[_count]
	for i: int in range(_count, at, -1):
		_states[i] = _states[i - 1]
	_states[at] = slot
	slot.copy_from(state)
	_count += 1


## Writes the character as it is to be shown at `now` into `out`. False as long as nothing has arrived.
func sample(now: float, out: NetState) -> bool:
	if _count == 0:
		return false
	sampled += 1
	delay = move_toward(delay, maxf(base_delay, _needed + EXTRA_MARGIN), DELAY_DRIFT * tick_sec)
	var at: float = maxf(now - _offset - delay, _shown)
	_shown = at
	while _count > 1 and _states[1].stamp * tick_sec <= at:
		_drop_first()
	var a: NetState = _states[0]
	out.copy_from(a)
	var since: float = at - a.stamp * tick_sec
	if since <= 0.0:
		return true
	if _count == 1:
		missed += 1
		_extrapolate(out, since)
		return true
	var b: NetState = _states[1]
	var span: float = (b.stamp - a.stamp) * tick_sec
	if b.life != a.life or a.position.distance_to(b.position) > TELEPORT_MARGIN + TELEPORT_SPEED * span:
		return true
	_blend(a, b, since / span, out)
	return true


## Forgets the states, not the clock of their sender: another life begins somewhere else.
func clear() -> void:
	_count = 0


## The moment shown last as a tick of the sender's clock.
func get_shown_tick() -> float:
	return _shown / tick_sec


## Of the state shown last, without the way to the next one.
func get_reached_velocity() -> Vector3:
	return _states[0].velocity if _count > 0 else Vector3.ZERO


## Follows the delay that is enough for `IN_TIME` of the states: one that needed more pulls up, all others down a little.
func _learn(needed_now: float) -> void:
	_needed += EXTRA_STEP * (IN_TIME if needed_now > _needed else IN_TIME - 1.0)
	_needed = clampf(_needed, base_delay - EXTRA_MARGIN, base_delay - EXTRA_MARGIN + MOST_EXTRA)


func _drop_first() -> void:
	var first: NetState = _states[0]
	for i: int in range(1, _count):
		_states[i - 1] = _states[i]
	_count -= 1
	_states[_count] = first


func _extrapolate(out: NetState, since: float) -> void:
	if not out.has(NetState.ALIVE):
		return
	out.position += out.velocity * minf(since, EXTRAPOLATE_SEC)
	if since > STALL_SEC:
		out.velocity = Vector3.ZERO


## `out` is a copy of `a`; what is on or off stays as in `a` until the moment of `b`.
func _blend(a: NetState, b: NetState, share: float, out: NetState) -> void:
	var to: Vector3 = b.position
	if a.has(NetState.CROUCHING) != b.has(NetState.CROUCHING) and not a.has(NetState.ON_GROUND) and not b.has(NetState.ON_GROUND):
		# The feet jump up or down with the stance, and do so when the stance changes.
		to.y += crouch_shift if a.has(NetState.CROUCHING) else -crouch_shift
	out.position = a.position.lerp(to, share)
	out.velocity = a.velocity.lerp(b.velocity, share)
	out.yaw = lerp_angle(a.yaw, b.yaw, share)
	out.pitch = lerpf(a.pitch, b.pitch, share)
	if a.has(NetState.DODGING):
		var end: float = 1.0
		if b.has(NetState.DODGING):
			end = b.dodge_progress if b.dodge_progress > a.dodge_progress else a.dodge_progress # Else another roll.
		out.dodge_progress = lerpf(a.dodge_progress, end, share)
