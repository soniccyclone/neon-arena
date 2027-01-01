class_name CharacterPuppet
extends RefCounted
## Moves a Character that belongs to another machine. `Character.puppet` holds it, and with one the character has no motor, no weapon
## ticks and no intent: every physics tick it is put where its owner had it a moment ago (`SnapshotBuffer`), with the stance
## and the signals (steps, jumps, landings, rolls, shots, reloads) that pictures and sounds follow.

## Upward speed gained between two states in the air: it touched the ground in between, for a tick that no packet told of, and jumped.
const BOUNCE_SPEED: float = 3.0
## Moved farther than this in one tick: put there, without the engine drawing the way.
const JUMP_CUT: float = 2.0
## On a client the states may say that somebody is dead before the host's word on how has come: it was lost on the way and is sent again.
## So long the body stands still for it, then it just lies there.
const DEATH_WAIT_SEC: float = 0.6
## Actions waiting for their moment. More than anybody can do in the longest delay.
const MOST_ACTIONS: int = 128

var buffer: SnapshotBuffer
var on_ground: bool = true
## On the host: when it dies, returns and is protected is decided here, whatever the states say.
var on_host: bool = false
## The state shown now.
var shown: NetState = NetState.new()

var _character: Character
var _clock: float = 0.0
## Actions whose moment has not come yet, the oldest first.
var _actions: Array[NetMessages.Action] = []
## Vertical speed of the last state reached, not blended.
var _vertical: float = 0.0
var _stamp: int = -1
var _dead_for: float = 0.0
var _step_distance: float = 0.0
## What it has taken from the ground and not held yet: magazine and reserve by weapon.
var _found: Dictionary[StringName, Vector2i] = {}


## `first`: the state that `c` has been placed at. Null if its owner has not sent any yet: it stands there until then.
func _init(c: Character, first: NetState, delay: float) -> void:
	_character = c
	buffer = SnapshotBuffer.new(delay)
	buffer.crouch_shift = c.tuning.stand_height - c.tuning.crouch_height
	if first != null:
		c.life = first.life
		_dead_for = 0.0 if first.has(NetState.ALIVE) else DEATH_WAIT_SEC # Dead before we came.
		buffer.push(first, 0.0)


## Takes in the news of its owner, unless they are about an earlier life. On the host about a later one neither: it alone begins those.
func push(state: NetState) -> void:
	if state.life == _character.life or (not on_host and NetState.is_newer_life(state.life, _character.life)):
		buffer.push(state, _clock)


## To be shown when the puppet is where its owner was when it did this.
func push_action(action: NetMessages.Action) -> void:
	if _actions.size() < MOST_ACTIONS:
		_actions.append(action)


## A new life begins, by order of the host: nothing of the old one is shown any more.
func restart() -> void:
	buffer.clear()
	_actions.clear()
	_found.clear()
	_forget_way()


## It dies now: whatever it did just before is shown at once.
func finish_actions() -> void:
	while not _actions.is_empty():
		_play(_actions.pop_front())


func tick(delta: float) -> void:
	_clock += delta
	if not buffer.sample(_clock, shown):
		return
	var c: Character = _character
	var before: Vector3 = c.global_position
	if shown.life != c.life: # The host's own word for it is late.
		c.life = shown.life
		c.respawn(Transform3D(Basis(Vector3.UP, shown.yaw), shown.position))
		before = shown.position
		_forget_way()
	c.global_position = shown.position
	if before.distance_to(shown.position) > JUMP_CUT:
		c.reset_physics_interpolation()
		before = shown.position
	c.velocity = shown.velocity
	if shown.has(NetState.ALIVE):
		_dead_for = 0.0
	elif c.alive and not on_host:
		_dead_for += delta
		if _dead_for < DEATH_WAIT_SEC:
			c.velocity = Vector3.ZERO
			return
		c.sliding = false
		c.dodging = false
		c.lie_dead()
	if not c.alive:
		on_ground = shown.has(NetState.ON_GROUND)
		return
	c.yaw = shown.yaw
	c.pitch = shown.pitch
	c.rotation.y = shown.yaw
	c.sprinting = shown.has(NetState.SPRINTING)
	if not on_host:
		c.set_spawn_protection(1.0 if shown.has(NetState.PROTECTED) else 0.0)
	_update_ground(c, before)
	_update_stance(c)
	_hold(c, shown.weapon)
	c.weapons.tick_remote(shown.has(NetState.AIMING), delta)
	while not _actions.is_empty() and _actions[0].stamp <= buffer.get_shown_tick():
		_play(_actions.pop_front())


func _forget_way() -> void:
	_vertical = 0.0
	_step_distance = 0.0
	on_ground = true


func _update_ground(c: Character, before: Vector3) -> void:
	var was_on_ground: bool = on_ground
	on_ground = shown.has(NetState.ON_GROUND)
	if shown.stamp != _stamp:
		var last: float = _vertical
		_stamp = shown.stamp
		# Of the state itself: `shown.velocity` is on its way to the next one.
		_vertical = buffer.get_reached_velocity().y
		if on_ground and not was_on_ground:
			c.landed.emit(maxf(0.0, -last))
		elif not on_ground and not was_on_ground and _vertical - last > BOUNCE_SPEED:
			c.landed.emit(maxf(0.0, -last))
			c.jumped.emit()
		elif was_on_ground and not on_ground and _vertical > BOUNCE_SPEED:
			c.jumped.emit()
	if not on_ground or c.crouching:
		return
	_step_distance += Vector2(c.global_position.x - before.x, c.global_position.z - before.z).length()
	if _step_distance >= c.tuning.footstep_distance:
		_step_distance = 0.0
		c.footstep.emit()


func _update_stance(c: Character) -> void:
	if c.crouching != shown.has(NetState.CROUCHING):
		c.set_crouching(not c.crouching)
	if c.sliding != shown.has(NetState.SLIDING):
		c.sliding = not c.sliding
		c.slide_changed.emit(c.sliding)
	c.show_dodge(shown.has(NetState.DODGING), shown.dodge_direction, shown.dodge_progress)


func _hold(c: Character, id: StringName) -> void:
	if id.is_empty() or c.weapons.current == null or c.weapons.current.def.id == id:
		return
	if c.weapons.get_weapon(id) == null:
		var def: WeaponDef = WeaponDef.find(id)
		var rounds: Vector2i = _found.get(id, Vector2i(def.magazine_size, def.reserve_ammo))
		c.weapons.take(def, rounds.x, rounds.y)
	_found.erase(id)
	c.weapons.equip(id)


## Tells everybody who listens to the character, as its own weapon handler does on the machine of its owner.
func _play(action: NetMessages.Action) -> void:
	var c: Character = _character
	if not c.alive:
		return
	if action.what == NetMessages.Action.What.TOOK_WEAPON or action.what == NetMessages.Action.What.TOOK_ROUNDS:
		_take(c, action)
		return
	_hold(c, action.weapon)
	var weapon: WeaponInstance = c.weapons.current
	if weapon == null or action.slot * weapon.def.rounds_per_cell >= maxi(1, weapon.def.magazine_size):
		return # Nothing that this weapon can do.
	weapon.magazine = action.magazine
	weapon.reserve = action.reserve
	c.weapons.show_reload(action.reloading)
	match action.what:
		NetMessages.Action.What.FIRED: c.fired.emit(weapon, _get_shot(action))
		NetMessages.Action.What.SWUNG: c.melee_swung.emit(weapon)
		NetMessages.Action.What.LANDED: c.melee_landed.emit(weapon, _get_shot(action))
		NetMessages.Action.What.DRY_FIRED: c.dry_fired.emit(weapon)
		NetMessages.Action.What.RELOAD_STARTED: c.reload_started.emit(weapon)
		NetMessages.Action.What.RELOAD_FINISHED: c.reload_finished.emit(weapon)
		NetMessages.Action.What.ROUND_EJECTED: c.round_ejected.emit(weapon, action.slot)
		NetMessages.Action.What.ROUND_LOADED: c.round_loaded.emit(weapon, action.slot)
		NetMessages.Action.What.SHOCKWAVE:
			var unknown: Array[Character] = []
			c.shockwave_released.emit(weapon, action.end, unknown)


## Something from the ground. What is in its hands comes with the states, which may be a tick ahead of this or behind.
func _take(c: Character, action: NetMessages.Action) -> void:
	var weapon: WeaponInstance = c.weapons.get_weapon(action.weapon)
	if weapon != null:
		var before: int = weapon.get_rounds()
		weapon.magazine = action.magazine
		weapon.reserve = action.reserve
		if action.what == NetMessages.Action.What.TOOK_ROUNDS:
			c.ammo_picked_up.emit(weapon, maxi(1, weapon.get_rounds() - before))
	elif action.what == NetMessages.Action.What.TOOK_WEAPON:
		var def: WeaponDef = WeaponDef.find(action.weapon)
		if def != null:
			_found[action.weapon] = Vector2i(action.magazine, action.reserve)
			c.weapons.carry(def, action.magazine, action.reserve)


func _get_shot(action: NetMessages.Action) -> ShotResult:
	var shot: ShotResult = ShotResult.new()
	shot.from = _character.get_eye_position()
	shot.end = action.end
	shot.normal = action.normal
	shot.headshot = action.headshot
	shot.hit_world = action.hit_world
	shot.victim = _find_seat(action.victim)
	var def: WeaponDef = WeaponDef.find(action.weapon) if not action.pellets.is_empty() else null
	if def == null or def.pellets != action.pellets.size(): # Not what that weapon fires.
		return shot
	for sent: NetMessages.Pellet in action.pellets:
		var pellet: ShotResult = ShotResult.new()
		pellet.from = shot.from
		pellet.end = sent.end
		pellet.normal = (shot.from - sent.end).normalized() if sent.end != shot.from else Vector3.UP
		pellet.victim = _find_seat(sent.victim)
		pellet.headshot = sent.headshot
		pellet.hit_world = sent.hit_world
		shot.pellets.append(pellet)
	return shot


func _find_seat(seat: int) -> Character:
	if seat != NetMessages.NOBODY:
		for c: Character in Game.characters:
			if c.seat == seat:
				return c
	return null
