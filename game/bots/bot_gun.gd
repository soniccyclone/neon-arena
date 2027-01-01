class_name BotGun
extends RefCounted
## Weapon choice, trigger discipline and reloading.

const PRIMARY: int = WeaponDef.Slot.PRIMARY
const SIDEARM: int = WeaponDef.Slot.SECONDARY
const BLADE: int = WeaponDef.Slot.MELEE
## A bot that has a melee weapon to use asks itself this often whether it still does.
const BLADE_CHECK_SEC: float = 0.1

## When `pick_up_blade` is due again. Only while it has nothing to pick up one for.
var next_blade_check: float = 0.0

var _brain: BotBrain
var _next_choice: float = 0.0
var _burst_until: float = 0.0
var _pause_until: float = 0.0
var _next_pulse: float = 0.0
var _rolled_swap: bool = false
## The hammer: when to decide again whether to draw it, the last decision, and since when it is out.
var _next_hammer: float = 0.0
var _hammer_wanted: bool = false
var _hammer_since: float = 0.0


func _init(brain: BotBrain) -> void:
	_brain = brain


func reset() -> void:
	next_blade_check = 0.0
	_next_choice = 0.0
	_burst_until = 0.0
	_pause_until = 0.0
	_next_pulse = 0.0
	_rolled_swap = false
	_next_hammer = 0.0
	_hammer_wanted = false


func has_blade_out() -> bool:
	return _held_slot() == BLADE


## Someone within reach of whose hammer this bot does not want to be.
func is_threatened_by_hammer(target: BotContact) -> bool:
	var held: WeaponInstance = target.who.weapons.current
	if has_blade_out() or not _has_hammer(held):
		return false
	var reach: float = held.def.shockwave_ahead + held.def.shockwave_radius + _brain.tuning.hammer_fear_margin
	return _brain.character.get_global_position().distance_to(target.position) < reach * _brain.skill.hammer_caution


## Holding a weapon with a telescopic sight.
func is_sniping() -> bool:
	return _brain.character.weapons.current.def.scope


## Holding a rifle that is shot one aimed shot at a time, without a telescopic sight.
func is_on_rifle() -> bool:
	return _brain.character.weapons.current.def.bots_aim


## Carries a weapon with pellets and shells for it, in hand or not: it wants to get close.
func has_shotgun() -> bool:
	return _is_loaded_shotgun(_brain.character.weapons.get_in_slot(PRIMARY))


func _is_loaded_shotgun(weapon: WeaponInstance) -> bool:
	return weapon != null and weapon.def.pellets > 1 and not weapon.is_depleted()


## Waiting for a magazine, so a bad time to be seen.
func is_helpless() -> bool:
	var weapon: WeaponInstance = _brain.character.weapons.current
	if weapon.is_empty():
		return true
	return _brain.character.weapons.is_reloading() and not weapon.def.reload_per_round


## Peace and quiet: back to the main weapon and top it up.
func tend() -> void:
	if _brain.now < _next_choice:
		return
	_next_choice = _brain.now + 0.3
	var handler: WeaponHandler = _brain.character.weapons
	var primary: WeaponInstance = handler.get_in_slot(PRIMARY)
	var wanted: int = SIDEARM if primary == null or primary.is_depleted() or _has_to_load_special_sidearm() else PRIMARY
	if _held_slot() != wanted:
		_draw(wanted)
	elif handler.current.magazine < handler.current.def.magazine_size * 0.65:
		_brain.character.intent.reload = true


## Without a melee weapon, or with a spent one: takes one that happens to be in reach. Call in peace whenever `next_blade_check` has come.
func pick_up_blade() -> void:
	# They are sorted by slot, and this is asked in every tick: nearly always the last one answers it.
	var carried: Array[WeaponInstance] = _brain.character.weapons.weapons
	var melee: WeaponInstance = carried[-1] if not carried.is_empty() and carried[-1].def.slot == BLADE else _brain.character.weapons.get_in_slot(BLADE)
	if melee != null and not melee.is_depleted():
		if PerfSwitches.bots_think_when_due:
			next_blade_check = _brain.now + BLADE_CHECK_SEC
		return
	var found: WeaponPickup = WeaponPickup.find_usable(_brain.character)
	if found != null and found.def.slot == BLADE and not found.is_spent():
		_brain.character.intent.use = true


## Shoot at (or slash) the brain's target. Call every tick of a fight.
func engage(target: BotContact) -> void:
	var distance: float = _brain.character.get_global_position().distance_to(target.position)
	if _brain.now >= _next_choice:
		_next_choice = _brain.now + 0.2
		_choose(target, distance)
	var intent: CharacterIntent = _brain.character.intent
	var held: WeaponInstance = _brain.character.weapons.current
	if _has_hammer(held):
		intent.fire_pressed = _brain.character.weapons.is_ready_to_fire() and _is_time_to_smash(held.def, target)
		return
	if held.def.kind == WeaponDef.Kind.MELEE:
		intent.fire = distance < held.def.melee_range + 0.5
		return
	intent.aim = held.def.scope or held.def.bots_aim
	# Keep the trigger down for a moment after losing sight, like people do.
	var sees: bool = _brain.now - target.last_seen < 0.25
	if not sees or not target.noticed or held.is_empty():
		return
	if held.def.scope:
		_snipe(intent, held, _brain.skill.scope_settle_sec, _brain.skill.scope_pause_sec)
	elif held.def.bots_aim:
		if not _break_off_reload(intent, held, distance):
			_snipe(intent, held, _brain.skill.rifle_settle_sec, _brain.skill.rifle_pause_sec)
	elif held.def.automatic:
		_fire_bursts(intent, distance)
	elif held.def.pellets > 1:
		_fire_pellets(intent, held, distance)
	elif _brain.now >= _next_pulse and _brain.aim.is_on_target():
		intent.fire = true
		_next_pulse = _brain.now + maxf(held.def.fire_interval, _brain.skill.pistol_interval * _brain.rng.randf_range(0.85, 1.3))


## Whether a swing begun now will land on the target: where both will be then, as well as the bot can tell. If it cannot get
## that near, the shockwave has to do.
func _is_time_to_smash(def: WeaponDef, target: BotContact) -> bool:
	var me: Character = _brain.character
	var to: Vector3 = target.position + target.who.get_velocity() * def.melee_hit_delay * _brain.skill.tracking \
			- me.get_global_position() - me.get_velocity() * def.melee_hit_delay
	if absf(to.y) > 1.5 or not target.visible:
		return false
	to.y = 0.0
	var facing: Vector3 = -me.get_global_basis().z
	var aligned: bool = to.length() < 0.6 or facing.angle_to(to) < deg_to_rad(def.melee_arc_deg) * 0.5
	if aligned and to.length() < def.melee_range:
		return true
	# By the rule for everybody: it lunges if this enemy is under its crosshair. The rough look first, so that it asks for the exact one only then.
	if aligned and def.lunge_distance > 0.0 and to.length() < def.lunge_reach + def.melee_range \
			and me.weapons.find_lunge_target(def) == target.who:
		return true
	return _brain.now - _hammer_since > _brain.tuning.hammer_patience_sec \
			and (to - facing * def.shockwave_ahead).length() < def.shockwave_radius * _brain.tuning.hammer_wave_share


## A shot from the hip in the middle of loading single rounds, once there are enough of them. True while it loads.
func _break_off_reload(intent: CharacterIntent, held: WeaponInstance, distance: float) -> bool:
	if not _brain.character.weapons.is_reloading():
		return false
	var enough: bool = held.magazine >= _brain.tuning.rifle_enough_rounds or distance < _brain.tuning.near_range
	if held.def.reload_per_round and enough and _brain.now >= _next_pulse and _brain.aim.is_on_target(true):
		intent.fire_pressed = true
	return true


## Single shots from the scope or iron sights, each after a moment of aiming. The scope narrows the spread for bots as for
## anyone; what makes them miss is the error of their aim.
func _snipe(intent: CharacterIntent, held: WeaponInstance, settle_sec: float, pause_sec: float) -> void:
	if _brain.now < _next_pulse or _brain.character.weapons.aim.get_progress(held.def) < 1.0 \
			or not _brain.character.weapons.is_ready_to_fire() \
			or _brain.aim.get_time_on_target() < settle_sec or not _brain.aim.is_on_target(true):
		return
	intent.fire = true
	_next_pulse = _brain.now + held.def.fire_interval + pause_sec * _brain.rng.randf_range(0.6, 1.5)


## Whatever is loaded, also in the middle of loading shells, but not at somebody it would only tickle.
func _fire_pellets(intent: CharacterIntent, held: WeaponInstance, distance: float) -> void:
	if distance > _brain.tuning.shotgun_give_up_range or _brain.now < _next_pulse or not _brain.aim.is_on_target(true):
		return
	intent.fire_pressed = true
	_next_pulse = _brain.now + held.def.fire_interval + _brain.skill.rifle_pause_sec * _brain.rng.randf_range(0.3, 1.0)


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
	var melee: WeaponInstance = handler.get_in_slot(BLADE)
	if melee != null and melee.is_depleted():
		melee = null # As good as none.
	if _has_hammer(melee):
		if _wants_hammer(target, distance, held == BLADE):
			if held != BLADE:
				_hammer_since = _brain.now
			_draw(BLADE)
			return
	elif melee != null and not has_shotgun() and _wants_blade(target, distance, held == BLADE):
		_draw(BLADE)
		return
	var primary: WeaponInstance = handler.get_in_slot(PRIMARY)
	var sidearm: WeaponInstance = handler.get_in_slot(SIDEARM)
	if primary != null and primary.def.bots_aim and not primary.is_depleted():
		var close: float = _brain.tuning.rifle_give_up_range if held == PRIMARY else _brain.tuning.rifle_min_range
		_draw(PRIMARY if distance > close else SIDEARM)
		return
	if _is_loaded_shotgun(primary):
		var reach: float = _brain.tuning.shotgun_give_up_range if held == PRIMARY else _brain.tuning.shotgun_range
		_draw(PRIMARY if distance < reach or sidearm == null or sidearm.is_depleted() else SIDEARM)
		return
	if primary != null and primary.def.scope and not primary.is_depleted():
		# A scope is for a distance; up close the pistol is better. It stays out while it reloads.
		var nearest: float = _brain.tuning.scope_give_up_range if held == PRIMARY else _brain.tuning.scope_min_range
		_draw(PRIMARY if distance > nearest else SIDEARM)
		return
	if _wants_special_sidearm(sidearm, distance, held == SIDEARM):
		_draw(SIDEARM)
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


## A pistol found on the map comes first at middle range, where the machine gun scatters, until its magazine is empty.
func _wants_special_sidearm(sidearm: WeaponInstance, distance: float, already: bool) -> bool:
	if not _is_special(sidearm) or sidearm.is_empty() or (already and is_helpless()):
		return false
	var nearest: float = _brain.tuning.sidearm_give_up_range if already else _brain.tuning.sidearm_min_range
	return distance > nearest and distance < _brain.tuning.sidearm_max_range


## Out of a fight: it needs a new magazine before the next one.
func _has_to_load_special_sidearm() -> bool:
	var sidearm: WeaponInstance = _brain.character.weapons.get_in_slot(SIDEARM)
	return _is_special(sidearm) and sidearm.can_reload() and sidearm.magazine < sidearm.def.magazine_size * 0.65


## Not what everyone starts with.
func _is_special(weapon: WeaponInstance) -> bool:
	return weapon != null and not _brain.character.weapons.loadout.weapons.has(weapon.def)


func _has_hammer(weapon: WeaponInstance) -> bool:
	return weapon != null and weapon.def.shockwave_radius > 0.0


## Only for enemies who are close already, or not far off and looking elsewhere. A swing under way is seen through; once the enemy has been thrown out of range, or
## after the last-resort smash, it is the turn of the guns again.
func _wants_hammer(target: BotContact, distance: float, already: bool) -> bool:
	var handler: WeaponHandler = _brain.character.weapons
	var tuning: BotTuning = _brain.tuning
	if already and not handler.is_ready_to_fire() and _brain.now - _hammer_since > handler.current.def.draw_time:
		return true
	var reach: float = tuning.hammer_give_up_range if already else tuning.hammer_range
	if is_distracted(target.who):
		reach = tuning.hammer_ambush_range
	if _is_flanker():
		reach *= tuning.close_reach_scale
	if distance > reach or absf(target.position.y - _brain.character.get_global_position().y) > 1.5:
		return false
	if already:
		return _brain.now - _hammer_since < tuning.hammer_patience_sec * 2.0
	if is_helpless() and _held_slot() == SIDEARM:
		return true
	if _brain.now >= _next_hammer:
		_next_hammer = _brain.now + tuning.hammer_rethink_sec
		var chance: float = _brain.skill.hammer_use
		_hammer_wanted = _brain.rng.randf() < (lerpf(chance, 1.0, 0.5) if _is_flanker() else chance)
	return _hammer_wanted


func _wants_blade(target: BotContact, distance: float, already: bool) -> bool:
	if already:
		return distance < _brain.tuning.katana_give_up_range
	var reach: float = _brain.tuning.katana_range * (_brain.tuning.close_reach_scale if _is_flanker() else 1.0)
	if is_helpless() and _held_slot() == SIDEARM:
		return distance < reach * 1.6 # Both guns are empty.
	var who: Character = target.who
	var distracted: bool = is_distracted(who)
	if distance > reach * (1.0 + 0.7 * _brain.personality.blade if distracted else 1.0):
		return false
	var enemy_has_blade: bool = who.weapons.current.def.kind == WeaponDef.Kind.MELEE
	if enemy_has_blade and not is_helpless():
		return false # Backing off with a gun beats trading cuts.
	return distracted or is_helpless() or _brain.personality.blade > 0.8 or _is_flanker()


func _is_flanker() -> bool:
	return _brain.role == BotRole.Kind.CLOSE


## Looking elsewhere.
func is_distracted(who: Character) -> bool:
	return (-who.get_global_basis().z).angle_to(_brain.character.get_global_position() - who.get_global_position()) > 1.1


func _held_slot() -> int:
	return _brain.character.weapons.current.def.slot


## Asks for the weapon of that slot, unless it is in hand already.
func _draw(slot: int) -> void:
	var weapon: WeaponInstance = _brain.character.weapons.get_in_slot(slot)
	if weapon != null and weapon != _brain.character.weapons.current:
		_brain.character.intent.select_weapon = weapon.def.id
