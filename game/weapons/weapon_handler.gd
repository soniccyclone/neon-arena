class_name WeaponHandler
extends Node
## Runtime for the weapons a Character carries: switching, firing, reloading, spread and recoil.
## Driven by Character.tick order with a CharacterIntent, so player and bots behave identically.
## Timing uses its own accumulated clock, so results only depend on tick deltas.

## A semi-auto click this long before the weapon is ready still fires.
const PRESS_BUFFER_SEC: float = 0.12

@export var loadout: LoadoutDef = preload("res://game/weapons/default_loadout.tres")
@export var pickup_tuning: PickupTuning = preload("res://game/pickups/pickup_tuning.tres")

var character: Character
## Sorted by slot, then slot_order.
var weapons: Array[WeaponInstance] = []
var current: WeaponInstance = null
var last: WeaponInstance = null
## View punch in radians: x = yaw, y = pitch (up positive). Offsets the real aim, then recovers.
var recoil: Vector2 = Vector2.ZERO
var aim: WeaponAim = WeaponAim.new()

var _time: float = 0.0
var _next_fire: float = 0.0
var _ready_at: float = 0.0
var _reload_done: float = -1.0
var _melee_hit_at: float = -1.0
var _press_until: float = -1.0
var _was_firing: bool = false
var _shot_spread: float = 0.0
var _last_attack: float = -100.0
## The weapon in hand has fired its last round.
var _ran_dry: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Makes spread and recoil repeatable (tests, simulations).
func seed_spread(value: int) -> void:
	_rng.seed = value


## Fresh, fully loaded weapons and the starting weapon in hand. Called on spawn.
func reset_loadout() -> void:
	weapons.clear()
	for def: WeaponDef in loadout.weapons:
		weapons.append(WeaponInstance.new(def))
	_sort()
	current = null
	last = null
	recoil = Vector2.ZERO
	aim.reset()
	equip(loadout.starting_weapon if get_weapon(loadout.starting_weapon) != null else weapons[0].def.id)


func get_weapon(id: StringName) -> WeaponInstance:
	for w: WeaponInstance in weapons:
		if w.def.id == id:
			return w
	return null


func get_slot(slot: int) -> Array[WeaponInstance]:
	return weapons.filter(func(w: WeaponInstance) -> bool: return w.def.slot == slot)


## The one weapon of a slot: the one in hand if it belongs there, else the first. Null if the slot is empty.
func get_in_slot(slot: int) -> WeaponInstance:
	if current != null and current.def.slot == slot:
		return current
	for w: WeaponInstance in weapons:
		if w.def.slot == slot:
			return w
	return null


## Puts a weapon that was lying on the map into its slot and returns the one it replaces, or null. It goes into
## the hands if they held the replaced one, or if they are free.
func take(def: WeaponDef, magazine: int, reserve: int) -> WeaponInstance:
	var taken: WeaponInstance = WeaponInstance.new(def)
	taken.magazine = magazine
	taken.reserve = reserve
	var replaced: WeaponInstance = get_in_slot(def.slot)
	var before: WeaponInstance = last
	weapons.erase(replaced)
	weapons.append(taken)
	_sort()
	character.weapon_picked_up.emit(taken)
	if replaced == current:
		equip(def.id)
		last = before
	elif pickup_tuning.auto_switch and not _is_busy():
		equip(def.id)
	elif last == replaced:
		last = taken
	return replaced


## Adds rounds from the ground to the weapon of that kind, if carried. Returns how many fitted.
func take_ammo(def: WeaponDef, rounds: int) -> int:
	var held: WeaponInstance = get_weapon(def.id)
	var added: int = held.add_ammo(rounds) if held != null else 0
	if added > 0:
		character.ammo_picked_up.emit(held, added)
	return added


## What falls to the ground when the character dies: everything with something left in it, except the melee
## weapon that everyone starts with.
func get_death_drops() -> Array[WeaponInstance]:
	return weapons.filter(func(w: WeaponInstance) -> bool:
		if w.def.slot == WeaponDef.Slot.MELEE and loadout.weapons.has(w.def):
			return false
		return not w.def.uses_ammo() or w.get_rounds() > 0)


## Firing, aiming or reloading: a found weapon must not push itself into the hands.
func _is_busy() -> bool:
	return character.intent.fire or character.intent.aim or aim.active or is_reloading() \
			or _time - _last_attack < pickup_tuning.busy_after_shot_sec


## Once the last shot of a weapon that has just run dry is over: the first other one that can attack, by slot.
## Only then, so an empty weapon can still be picked in the selector.
func _leave_dry_weapon() -> void:
	if not _ran_dry or _time < _next_fire:
		return
	_ran_dry = false
	if not current.is_depleted():
		return # Found rounds for it in the meantime.
	for w: WeaponInstance in weapons:
		if w != current and not w.is_depleted():
			equip(w.def.id)
			return


func _sort() -> void:
	weapons.sort_custom(func(a: WeaponInstance, b: WeaponInstance) -> bool:
		return a.def.slot * 100 + a.def.slot_order < b.def.slot * 100 + b.def.slot_order)


## Switches immediately (the draw time still applies). Returns false if not carried or already held.
func equip(id: StringName) -> bool:
	var next: WeaponInstance = get_weapon(id)
	if next == null or next == current:
		return false
	var previous: WeaponInstance = current
	if current != null:
		last = current
	current = next
	_reload_done = -1.0
	_melee_hit_at = -1.0
	_press_until = -1.0
	_shot_spread = 0.0
	_ran_dry = false
	_ready_at = _time + current.def.draw_time
	_next_fire = _ready_at
	character.weapon_changed.emit(current, previous)
	return true


func equip_last() -> bool:
	return last != null and equip(last.def.id)


func is_reloading() -> bool:
	return _reload_done >= 0.0


## Guns cannot fire in a dodge roll. Melee can: rolling up to someone and cutting at once is the point.
func _roll_blocks_attack() -> bool:
	return character.dodging and (current == null or current.def.kind != WeaponDef.Kind.MELEE)


func is_ready_to_fire() -> bool:
	return current != null and not _roll_blocks_attack() and not is_reloading() and _time >= _next_fire and not current.is_empty()


## 0..1 while reloading, else 0.
func get_reload_progress() -> float:
	if not is_reloading():
		return 0.0
	return clampf(1.0 - (_reload_done - _time) / current.def.reload_time, 0.0, 1.0)


func start_reload() -> bool:
	if is_reloading() or character.dodging or current == null or not current.can_reload() or _time < _ready_at:
		return false
	_reload_done = _time + current.def.reload_time
	character.reload_started.emit(current)
	return true


## Current cone half-angle in degrees, including movement, sustained fire and iron sights. Drives the crosshair.
## A slide spreads like sprinting at the same speed: no crouch bonus, no extra penalty.
func get_spread_deg() -> float:
	if current == null or current.def.kind == WeaponDef.Kind.MELEE:
		return 0.0
	var def: WeaponDef = current.def
	var speed: float = character.get_horizontal_speed()
	var pace: float = clampf(speed / character.tuning.run_speed, 0.0, 1.5)
	var spread: float = def.spread_base + _shot_spread + def.spread_moving * pace
	var aimed: float = def.aim_spread_moving * pace
	if not character.is_on_floor():
		spread += def.spread_airborne
		aimed += def.aim_spread_airborne
	elif character.crouching and not character.sliding and not character.dodging:
		spread *= def.spread_crouch_scale
		aimed *= def.spread_crouch_scale
	return lerpf(spread, spread * def.aim_spread_scale + aimed, aim.get_progress(def))


## Top speed on the ground with the sights as far up as they are, given the normal one.
func get_aimed_speed(limit: float) -> float:
	if aim.weapon == null:
		return limit
	return lerpf(limit, minf(limit, character.tuning.run_speed * aim.weapon.aim_speed_scale), aim.progress)


## For the dead, whose weapons do not tick.
func lower_sights(delta: float) -> void:
	aim.update(false, current.def, delta)


func tick(intent: CharacterIntent, delta: float) -> void:
	_time += delta
	if current == null:
		return
	recoil *= exp(-current.def.recoil_recovery * delta)
	_shot_spread = maxf(0.0, _shot_spread - current.def.spread_recovery * delta)
	if intent.select_last:
		equip_last()
	elif not intent.select_weapon.is_empty():
		equip(intent.select_weapon)
	if character.dodging and is_reloading():
		# Hands are busy: a reload waits and goes on after the roll. A melee cut carries on through it.
		_reload_done += delta
	_leave_dry_weapon()
	if is_reloading() and _time >= _reload_done:
		_reload_done = -1.0
		current.reload()
		character.reload_finished.emit(current)
	if _melee_hit_at >= 0.0 and _time >= _melee_hit_at:
		_melee_hit_at = -1.0
		_land_swing()
	if intent.reload:
		start_reload()
	aim.update(intent.aim and not character.wants_sprint and not character.dodging and not is_reloading(), current.def, delta)
	_tick_trigger(intent, delta)


func _tick_trigger(intent: CharacterIntent, delta: float) -> void:
	var pressed: bool = intent.fire_pressed or (intent.fire and not _was_firing)
	_was_firing = intent.fire
	if pressed:
		_press_until = _time + PRESS_BUFFER_SEC
	var buffered: bool = _time <= _press_until
	var wants_fire: bool = buffered or (intent.fire and current.def.automatic)
	if _roll_blocks_attack() or is_reloading() or _time < _next_fire:
		return
	if current.is_empty():
		if pressed and not current.can_reload():
			character.dry_fired.emit(current)
		start_reload()
		return
	if not wants_fire:
		return
	_press_until = -1.0
	# While firing continuously, schedule from the ideal time so the average rate is exact.
	var continuous: bool = _next_fire > _time - delta
	_next_fire = (_next_fire if continuous else _time) + current.def.fire_interval
	_last_attack = _time
	character.end_spawn_protection()
	if current.def.kind == WeaponDef.Kind.MELEE:
		_melee_hit_at = _time + current.def.melee_hit_delay
		character.melee_swung.emit(current)
	else:
		_shoot()


func _shoot() -> void:
	var def: WeaponDef = current.def
	if def.uses_ammo():
		current.magazine -= 1
		_ran_dry = current.is_depleted()
	var direction: Vector3 = _apply_spread(character.get_aim_basis(), get_spread_deg())
	var shot: ShotResult = Hitscan.shoot(character, character.get_eye_position(), direction, def.max_range)
	_shot_spread = minf(def.spread_max, _shot_spread + def.spread_per_shot)
	recoil.y = minf(deg_to_rad(def.recoil_max), recoil.y + deg_to_rad(def.recoil_pitch))
	recoil.x += deg_to_rad(_rng.randf_range(-def.recoil_yaw, def.recoil_yaw))
	character.fired.emit(current, shot)
	if shot.victim != null:
		var amount: float = def.get_damage_at(shot.from.distance_to(shot.end))
		if shot.headshot:
			amount *= def.headshot_multiplier
		shot.victim.take_damage(amount, character, def.id, shot.headshot)


func _land_swing() -> void:
	var def: WeaponDef = current.def
	var victims: Array[Character] = Hitscan.swing(character, def.melee_range, def.melee_arc_deg)
	for victim: Character in victims:
		var shot: ShotResult = ShotResult.new()
		shot.from = character.get_eye_position()
		shot.end = victim.get_aim_point()
		shot.normal = (shot.from - shot.end).normalized()
		shot.victim = victim
		character.melee_landed.emit(current, shot)
		victim.take_damage(def.damage, character, def.id, false)
	if victims.is_empty():
		var aim: Vector3 = character.get_aim_direction()
		var wall: ShotResult = Hitscan.shoot(character, character.get_eye_position(), aim, def.melee_range)
		if wall.hit_world:
			character.melee_landed.emit(current, wall)


func _apply_spread(aim: Basis, half_angle_deg: float) -> Vector3:
	# Uniform radius (not area) keeps shots biased towards the crosshair.
	var radius: float = tan(deg_to_rad(half_angle_deg)) * _rng.randf()
	var angle: float = _rng.randf() * TAU
	return (aim * Vector3(cos(angle) * radius, sin(angle) * radius, -1.0)).normalized()
