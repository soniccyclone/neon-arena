class_name BotGun
extends RefCounted
## Weapon choice, trigger discipline and reloading.

const PRIMARY: int = WeaponDef.Slot.PRIMARY
const SIDEARM: int = WeaponDef.Slot.SECONDARY
const BLADE: int = WeaponDef.Slot.MELEE

var _brain: BotBrain
var _next_choice: float = 0.0
var _burst_until: float = 0.0
var _pause_until: float = 0.0
var _next_pulse: float = 0.0
var _rolled_swap: bool = false


func _init(brain: BotBrain) -> void:
	_brain = brain


func reset() -> void:
	_next_choice = 0.0
	_burst_until = 0.0
	_pause_until = 0.0
	_next_pulse = 0.0
	_rolled_swap = false


func has_blade_out() -> bool:
	return _held_slot() == BLADE


## Holding a weapon with a telescopic sight.
func is_sniping() -> bool:
	return _brain.character.weapons.current.def.scope


## Waiting for a magazine, so a bad time to be seen.
func is_helpless() -> bool:
	var weapon: WeaponInstance = _brain.character.weapons.current
	return weapon.is_empty() or _brain.character.weapons.is_reloading()


## Peace and quiet: back to the main weapon and top it up.
func tend() -> void:
	if _brain.now < _next_choice:
		return
	_next_choice = _brain.now + 0.3
	var handler: WeaponHandler = _brain.character.weapons
	var primary: WeaponInstance = handler.get_in_slot(PRIMARY)
	var wanted: int = SIDEARM if primary == null or primary.is_depleted() else PRIMARY
	if _held_slot() != wanted:
		_draw(wanted)
	elif handler.current.magazine < handler.current.def.magazine_size * 0.65:
		_brain.character.intent.reload = true


## Shoot at (or slash) the brain's target. Call every tick of a fight.
func engage(target: BotContact) -> void:
	var distance: float = _brain.character.global_position.distance_to(target.position)
	if _brain.now >= _next_choice:
		_next_choice = _brain.now + 0.2
		_choose(target, distance)
	var intent: CharacterIntent = _brain.character.intent
	var held: WeaponInstance = _brain.character.weapons.current
	if held.def.kind == WeaponDef.Kind.MELEE:
		intent.fire = distance < held.def.melee_range + 0.5
		return
	intent.aim = held.def.scope
	# Keep the trigger down for a moment after losing sight, like people do.
	var sees: bool = _brain.now - target.last_seen < 0.25
	if not sees or not target.noticed or held.is_empty():
		return
	if held.def.scope:
		_snipe(intent, held)
	elif held.def.automatic:
		_fire_bursts(intent, distance)
	elif _brain.now >= _next_pulse and _brain.aim.is_on_target():
		intent.fire = true
		_next_pulse = _brain.now + _brain.skill.pistol_interval * _brain.rng.randf_range(0.85, 1.3)


## Single shots from the scope, each after a moment of aiming. The scope narrows the spread for bots as for
## anyone; what makes them miss is the error of their aim.
func _snipe(intent: CharacterIntent, held: WeaponInstance) -> void:
	var skill: BotSkill = _brain.skill
	if _brain.now < _next_pulse or _brain.character.weapons.aim.get_progress(held.def) < 1.0 \
			or not _brain.character.weapons.is_ready_to_fire() \
			or _brain.aim.get_time_on_target() < skill.scope_settle_sec or not _brain.aim.is_on_target(true):
		return
	intent.fire = true
	_next_pulse = _brain.now + held.def.fire_interval + skill.scope_pause_sec * _brain.rng.randf_range(0.6, 1.5)


func _fire_bursts(intent: CharacterIntent, distance: float) -> void:
	var now: float = _brain.now
	if now < _burst_until:
		intent.fire = true
		return
	if now < _pause_until or not _brain.aim.is_on_target():
		return
	var tuning: BotTuning = _brain.tuning
	var far: float = clampf(inverse_lerp(tuning.near_range, tuning.far_range, distance), 0.0, 1.0)
	var length: float = lerpf(_brain.skill.burst_near_sec, _brain.skill.burst_far_sec, far)
	_burst_until = now + length * _brain.rng.randf_range(0.7, 1.3)
	_pause_until = _burst_until + _brain.skill.burst_pause_sec * lerpf(0.4, 1.0, far) * _brain.rng.randf_range(0.7, 1.4)
	intent.fire = true


func _choose(target: BotContact, distance: float) -> void:
	var handler: WeaponHandler = _brain.character.weapons
	var held: int = _held_slot()
	if handler.get_in_slot(BLADE) != null and _wants_blade(target, distance, held == BLADE):
		_draw(BLADE)
		return
	var primary: WeaponInstance = handler.get_in_slot(PRIMARY)
	var sidearm: WeaponInstance = handler.get_in_slot(SIDEARM)
	if primary != null and primary.def.scope and not primary.is_depleted():
		# A scope is for a distance; up close the pistol is better. It stays out while it reloads.
		var nearest: float = _brain.tuning.scope_give_up_range if held == PRIMARY else _brain.tuning.scope_min_range
		_draw(PRIMARY if distance > nearest else SIDEARM)
		return
	if primary != null and not primary.is_empty():
		_rolled_swap = false
		_draw(PRIMARY)
		return
	if sidearm == null or held == SIDEARM:
		return
	if primary == null or primary.is_depleted() or held != PRIMARY:
		_draw(SIDEARM)
	elif not _rolled_swap and distance < _brain.tuning.far_range:
		_rolled_swap = true # One decision per empty magazine.
		if not sidearm.is_empty() and _brain.rng.randf() < _brain.skill.pistol_swap_chance:
			_draw(SIDEARM)


func _wants_blade(target: BotContact, distance: float, already: bool) -> bool:
	if already:
		return distance < _brain.tuning.katana_give_up_range
	var reach: float = _brain.tuning.katana_range
	if is_helpless() and _held_slot() == SIDEARM:
		return distance < reach * 1.6 # Both guns are empty.
	var who: Character = target.who
	var to_me: Vector3 = _brain.character.global_position - who.global_position
	var distracted: bool = (-who.global_basis.z).angle_to(to_me) > 1.1
	if distance > reach * (1.0 + 0.7 * _brain.personality.blade if distracted else 1.0):
		return false
	var enemy_has_blade: bool = who.weapons.current.def.kind == WeaponDef.Kind.MELEE
	if enemy_has_blade and not is_helpless():
		return false # Backing off with a gun beats trading cuts.
	return distracted or is_helpless() or _brain.personality.blade > 0.8


func _held_slot() -> int:
	return _brain.character.weapons.current.def.slot


## Asks for the weapon of that slot, unless it is in hand already.
func _draw(slot: int) -> void:
	var weapon: WeaponInstance = _brain.character.weapons.get_in_slot(slot)
	if weapon != null and weapon != _brain.character.weapons.current:
		_brain.character.intent.select_weapon = weapon.def.id
