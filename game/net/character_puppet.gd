class_name CharacterPuppet
extends RefCounted
## Moves a Character that belongs to another machine. `Character.puppet` holds it, and with one the character has no motor, no weapon
## ticks and no intent: every physics tick it is put where its owner had it a moment ago (`SnapshotBuffer`), with the stance
## and the signals (steps, jumps, landings, rolls) that pictures and sounds follow.

## Upward speed gained between two states in the air: it touched the ground in between, for a tick that no packet told of, and jumped.
const BOUNCE_SPEED: float = 3.0
## Moved farther than this in one tick: put there, without the engine drawing the way.
const JUMP_CUT: float = 2.0

var buffer: SnapshotBuffer
var on_ground: bool = true
## The state shown now.
var shown: NetState = NetState.new()

var _character: Character
var _clock: float = 0.0
var _life: int = 0
## Vertical speed of the last state reached, not blended.
var _vertical: float = 0.0
var _stamp: int = -1
var _step_distance: float = 0.0


## `first`: the state that `c` has been placed at.
func _init(c: Character, first: NetState, delay: float) -> void:
	_character = c
	_life = first.life
	buffer = SnapshotBuffer.new(delay)
	buffer.crouch_shift = c.tuning.stand_height - c.tuning.crouch_height
	buffer.push(first, 0.0)


func push(state: NetState) -> void:
	buffer.push(state, _clock)


func tick(delta: float) -> void:
	_clock += delta
	if not buffer.sample(_clock, shown):
		return
	var c: Character = _character
	var before: Vector3 = c.global_position
	if shown.life != _life:
		_life = shown.life
		c.respawn(Transform3D(Basis(Vector3.UP, shown.yaw), shown.position))
		before = shown.position
		_vertical = 0.0
		_step_distance = 0.0
	c.global_position = shown.position
	if before.distance_to(shown.position) > JUMP_CUT:
		c.reset_physics_interpolation()
		before = shown.position
	c.velocity = shown.velocity
	_update_life(c)
	if not c.alive:
		on_ground = shown.has(NetState.ON_GROUND)
		return
	c.yaw = shown.yaw
	c.pitch = shown.pitch
	c.rotation.y = shown.yaw
	c.sprinting = shown.has(NetState.SPRINTING)
	c.set_spawn_protection(1.0 if shown.has(NetState.PROTECTED) else 0.0)
	_update_ground(c, before)
	_update_stance(c)
	_update_weapon(c)


func _update_life(c: Character) -> void:
	if c.alive and not shown.has(NetState.ALIVE):
		c.sliding = false
		c.dodging = false
		c.kill(null, &"sea" if c.global_position.y < KillZone.sea_level + KillZone.SPLASH_HEIGHT else &"world")
	elif c.alive and c.health != shown.health:
		c.health = shown.health
		c.health_changed.emit(c.health)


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


func _update_weapon(c: Character) -> void:
	if shown.weapon.is_empty() or c.weapons.current == null or c.weapons.current.def.id == shown.weapon:
		return
	if c.weapons.get_weapon(shown.weapon) == null:
		var def: WeaponDef = WeaponDef.find(shown.weapon)
		c.weapons.take(def, def.magazine_size, def.reserve_ammo)
	c.weapons.equip(shown.weapon)
