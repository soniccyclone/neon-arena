class_name WeaponHandler
extends Node
## Runtime for the weapons a Character carries: switching, firing, reloading, spread and recoil.
## Driven by Character.tick order with a CharacterIntent, so player and bots behave identically.
## Timing uses its own accumulated clock, so results only depend on tick deltas.

## A semi-auto click this long before the weapon is ready still fires.
const PRESS_BUFFER_SEC: float = 0.12
## A lunge stops this far short of touching, metres, or the two would slide round each other.
const LUNGE_GAP: float = 0.1

## Set by `Perf`, see there.
static var perf_deep: bool = false
static var perf_core: RefCounted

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
## What the last death left on the ground.
var death_drops: Array[WeaponInstance] = []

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
	death_drops.clear()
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
	elif replaced != null and last == replaced:
		last = taken
	return replaced


## A weapon taken in a net match before the host has said yes, and what the hands were doing.
class Trial:
	var taken: WeaponInstance
	## Null if its slot was empty.
	var replaced: WeaponInstance
	## In the hands before.
	var held: WeaponInstance
	var last: WeaponInstance
	var magazine: int = 0
	var reserve: int = 0
	var ready_at: float = 0.0
	var next_fire: float = 0.0
	var reload_done: float = -1.0
	var melee_hit_at: float = -1.0
	var ran_dry: bool = false

	## It had other rounds than it seemed.
	func correct(magazine_now: int, reserve_now: int) -> void:
		taken.magazine = maxi(0, taken.magazine + magazine_now - magazine)
		taken.reserve = maxi(0, taken.reserve + reserve_now - reserve)


## The same as `take`, for `undo`.
func take_on_trial(def: WeaponDef, magazine: int, reserve: int) -> Trial:
	var trial: Trial = Trial.new()
	trial.held = current
	trial.last = last
	trial.magazine = magazine
	trial.reserve = reserve
	trial.ready_at = _ready_at
	trial.next_fire = _next_fire
	trial.reload_done = _reload_done
	trial.melee_hit_at = _melee_hit_at
	trial.ran_dry = _ran_dry
	trial.replaced = take(def, magazine, reserve)
	trial.taken = get_weapon(def.id)
	return trial


## Somebody else was faster: the hands go on with what they had, as if nothing had been.
func undo(trial: Trial) -> void:
	if not weapons.has(trial.taken):
		return
	weapons.erase(trial.taken)
	if trial.replaced != null:
		weapons.append(trial.replaced)
		_sort()
	if death_drops.has(trial.taken): # Died in between.
		death_drops.erase(trial.taken)
		if trial.replaced != null and _falls(trial.replaced):
			death_drops.append(trial.replaced)
	if last == trial.taken:
		last = trial.last
	if current == trial.taken:
		if weapons.has(trial.held):
			equip(trial.held.def.id)
			_ready_at = trial.ready_at
			_next_fire = trial.next_fire
			_reload_done = trial.reload_done
			_melee_hit_at = trial.melee_hit_at
			_ran_dry = trial.ran_dry
			last = trial.last
		else: # Not carried any more.
			equip(_get_other().def.id)
			last = _get_other()
	character.weapon_refused.emit(trial.taken)


## For a puppet: it has taken this one from the ground. In place of the one in its hands it is seen with the state that shows it there.
func carry(def: WeaponDef, magazine: int, reserve: int) -> void:
	var replaced: WeaponInstance = get_in_slot(def.slot)
	if replaced == current:
		return
	var taken: WeaponInstance = WeaponInstance.new(def)
	taken.magazine = magazine
	taken.reserve = reserve
	weapons.erase(replaced)
	weapons.append(taken)
	_sort()
	character.weapon_picked_up.emit(taken)


## Adds rounds from the ground to the weapon of that kind, if carried. Returns how many fitted.
func take_ammo(def: WeaponDef, rounds: int) -> int:
	var held: WeaponInstance = get_weapon(def.id)
	var added: int = held.add_ammo(rounds) if held != null else 0
	if added > 0:
		character.ammo_picked_up.emit(held, added)
	return added


## Decides what falls to the ground, once per death: everything but spent weapons, each with its own chance.
func roll_death_drops() -> void:
	death_drops = weapons.filter(_falls)


func _falls(w: WeaponInstance) -> bool:
	if w.is_depleted():
		return false
	return w.def.death_drop_chance >= 1.0 or _draw_luck(w) < w.def.death_drop_chance


## In a net match the same number on every machine, so that nobody sees a katana in the hand of a body and beside it as well.
func _draw_luck(w: WeaponInstance) -> float:
	if character.seat < 0:
		return _rng.randf()
	return rand_from_seed(hash([character.seat, character.life, String(w.def.id)]))[0] / float(0xffffffff)


## Firing, aiming or reloading: a found weapon must not push itself into the hands.
func _is_busy() -> bool:
	return character.intent.fire or character.intent.aim or aim.active or is_reloading() \
			or _time - _last_attack < pickup_tuning.busy_after_shot_sec


## Once the last shot of a weapon that has just run dry is over: the first other one that can attack, by slot.
## Only then, so an empty weapon can still be picked in the selector. It stays in its slot: nothing leaves the inventory by itself.
func _leave_dry_weapon() -> void:
	if _time < _next_fire:
		return
	_ran_dry = false
	if not current.is_depleted():
		return # Found rounds for it in the meantime.
	var next: WeaponInstance = _get_other()
	if next != null and not next.is_depleted():
		equip(next.def.id)


## The first weapon by slot that is not in hand and can attack, else the first not in hand. Null if there is none.
func _get_other() -> WeaponInstance:
	var others: Array[WeaponInstance] = weapons.filter(func(w: WeaponInstance) -> bool: return w != current)
	for w: WeaponInstance in others:
		if not w.is_depleted():
			return w
	return null if others.is_empty() else others[0]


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
	if _melee_hit_at >= 0.0:
		_melee_hit_at = -1.0
		character.lunge(Vector3.ZERO, 0) # It is part of the swing.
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


## A reload cell by cell, until the magazine is full or the reserve empty. A half-used cell comes first: the fresh one takes its
## place in the same moment, so that breaking off a reload never costs a round.
func _tick_rounds() -> void:
	var def: WeaponDef = current.def
	if _time < _reload_done:
		return
	var slot: int = current.get_open_slot()
	var used: bool = current.is_cell_used()
	current.load_cell()
	# From the ideal time, so that five cells take exactly five times as long as one.
	_reload_done = _reload_done + def.reload_time if current.can_reload() else -1.0
	if used:
		character.round_ejected.emit(current, slot)
	character.round_loaded.emit(current, slot)
	if not is_reloading():
		character.reload_finished.emit(current)


## A shot ends a reload round by round, once the time between two shots is over and if there is a round to fire.
func _can_fire_out_of_reload() -> bool:
	return is_reloading() and current.def.reload_per_round and not current.is_empty() and _time >= _next_fire \
			and not _roll_blocks_attack()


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
	if def.aim_bloom_scale >= 0.0:
		aimed += _shot_spread * (def.aim_bloom_scale - def.aim_spread_scale)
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


## For a puppet, whose shots, swings and reloads happen on its owner's machine: only what others see and hear goes on.
func tick_remote(aiming: bool, delta: float) -> void:
	_time += delta
	if character.dodging and is_reloading():
		_reload_done += delta
	aim.update(aiming, current.def, delta)


## For a puppet: a reload, or the next step of one, begins now, or none is under way any more.
func show_reload(running: bool) -> void:
	_reload_done = _time + current.def.reload_time if running else -1.0


func tick(intent: CharacterIntent, delta: float) -> void:
	_time += delta
	if current == null:
		return
	if recoil != Vector2.ZERO:
		recoil *= exp(-current.def.recoil_recovery * delta)
	if _shot_spread > 0.0:
		_shot_spread = maxf(0.0, _shot_spread - current.def.spread_recovery * delta)
	if intent.select_last:
		equip_last()
	elif not intent.select_weapon.is_empty():
		equip(intent.select_weapon)
	if character.dodging and is_reloading():
		# Hands are busy: a reload waits and goes on after the roll. A melee cut carries on through it.
		_reload_done += delta
	if _ran_dry:
		_leave_dry_weapon()
	if is_reloading():
		if current.def.reload_per_round:
			_tick_rounds()
		elif _time >= _reload_done:
			_reload_done = -1.0
			current.reload()
			character.reload_finished.emit(current)
	if _melee_hit_at >= 0.0 and _time >= _melee_hit_at:
		_melee_hit_at = -1.0
		_land_swing()
	if intent.reload:
		start_reload()
	if intent.aim or aim.active or aim.progress > 0.0:
		aim.update(intent.aim and not character.wants_sprint and not character.dodging and not is_reloading(), current.def, delta)
	if intent.fire or intent.fire_pressed or _time <= _press_until or (current.magazine <= 0 and current.is_empty()):
		_tick_trigger(intent, delta)
	else:
		_was_firing = false


func _tick_trigger(intent: CharacterIntent, delta: float) -> void:
	var pressed: bool = intent.fire_pressed or (intent.fire and not _was_firing)
	_was_firing = intent.fire
	if pressed:
		_press_until = _time + PRESS_BUFFER_SEC
	var buffered: bool = _time <= _press_until
	var wants_fire: bool = buffered or (intent.fire and current.def.automatic)
	if wants_fire and _can_fire_out_of_reload():
		_reload_done = -1.0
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
		if current.def.lunge_distance > 0.0:
			_lunge(delta)
	else:
		_shoot()


func _shoot() -> void:
	var def: WeaponDef = current.def
	if def.uses_ammo():
		current.magazine -= 1
		_ran_dry = current.is_depleted()
	var shot: ShotResult
	if def.pellets > 1:
		var directions: PackedVector3Array = PelletPattern.get_directions(character.get_aim_basis(), def, get_spread_deg(), _rng)
		if perf_deep: perf_core.enter(PerfZones.Id.SHOT)
		shot = Hitscan.shoot_pellets(character, character.get_eye_position(), directions, def.max_range)
		if perf_deep: perf_core.leave()
	else:
		var direction: Vector3 = _apply_spread(character.get_aim_basis(), get_spread_deg())
		if perf_deep: perf_core.enter(PerfZones.Id.SHOT)
		shot = Hitscan.shoot(character, character.get_eye_position(), direction, def.max_range)
		if perf_deep: perf_core.leave()
	if Perf.recording: Perf.core.count(PerfZones.Count.SHOTS, 1)
	_shot_spread = minf(def.spread_max, _shot_spread + def.spread_per_shot)
	recoil.y = minf(deg_to_rad(def.recoil_max), recoil.y + deg_to_rad(def.recoil_pitch))
	recoil.x += deg_to_rad(_rng.randf_range(-def.recoil_yaw, def.recoil_yaw))
	character.fired.emit(current, shot)
	if not def.round_nodes.is_empty() and not current.is_cell_used():
		character.round_ejected.emit(current, current.get_open_slot())
	if def.pellets > 1:
		for victim: Character in shot.get_victims():
			victim.take_damage(shot.get_damage_to(victim, def), character, def.id, shot.is_headshot_on(victim))
	elif shot.victim != null:
		var amount: float = def.get_damage_at(shot.from.distance_to(shot.end))
		if shot.headshot:
			amount *= def.headshot_multiplier
		shot.victim.take_damage(amount, character, def.id, shot.headshot)


## Whom a swing begun now would lunge at, or null: the living enemy under the crosshair, in sight and in reach. The same question as for a bullet.
func find_lunge_target(def: WeaponDef) -> Character:
	if def.lunge_distance <= 0.0:
		return null
	if perf_deep: perf_core.enter(PerfZones.Id.SHOT)
	var eye: Vector3 = character.get_eye_position()
	var direction: Vector3 = character.get_aim_direction()
	var target: Character = Hitscan.shoot(character, eye, direction, def.lunge_reach).victim
	if target == null and def.lunge_tolerance > 0.0:
		target = Hitscan.find_beside(character, eye, direction, def.lunge_reach, def.lunge_tolerance)
	if perf_deep: perf_core.leave()
	return target


## The surge of a swing that has just begun, spread over the ticks until it lands. Its way is set now and nothing bends it, wherever the target goes.
func _lunge(delta: float) -> void:
	var def: WeaponDef = current.def
	var target: Character = find_lunge_target(def)
	if target == null or delta <= 0.0:
		return
	var ticks: int = maxi(1, ceili(def.melee_hit_delay / delta - 0.001))
	var way: Vector3 = _get_lunge(def, target, ticks * delta)
	if way != Vector3.ZERO:
		character.lunge(way / (ticks * delta), ticks)
		character.lunged.emit(target, way.length())


## The way of a lunge that takes `sec`: straight at the target, over the ground if the wielder stands on it, else up or down as well. Just far enough
## that the two meet as the blow lands, both going on as they do now, and never farther than `lunge_distance`.
func _get_lunge(def: WeaponDef, target: Character, sec: float) -> Vector3:
	var to: Vector3 = target.get_global_position() - character.get_global_position()
	if character.is_on_floor():
		to.y = 0.0
	var way: float = to.length()
	var flat: float = Vector2(to.x, to.z).length()
	if way < 0.01:
		return Vector3.ZERO
	# They touch when they are near enough on the plane and in height.
	var touch: float = character.tuning.hull_radius + target.tuning.hull_radius + LUNGE_GAP
	var gap: float = way * (1.0 - touch / flat) if flat > touch else 0.0
	var tall: float = (character if to.y > 0.0 else target).get_hull_height()
	if absf(to.y) > tall:
		gap = maxf(gap, way * (1.0 - tall / absf(to.y)))
	var closing: float = (character.get_velocity() - target.get_velocity()).dot(to / way) * sec
	return to / way * clampf(gap - closing, 0.0, def.lunge_distance)


## The hit costs the charge, whether anyone is there or not. A swing that never gets here costs nothing.
func _land_swing() -> void:
	var def: WeaponDef = current.def
	if def.uses_ammo():
		current.magazine -= 1
		_ran_dry = current.is_depleted()
	var victims: Array[Character] = Hitscan.swing(character, def.melee_range, def.melee_arc_deg)
	for victim: Character in victims:
		var shot: ShotResult = ShotResult.new()
		shot.from = character.get_eye_position()
		shot.end = victim.get_aim_point()
		shot.normal = (shot.from - shot.end).normalized()
		shot.victim = victim
		character.melee_landed.emit(current, shot)
		victim.take_damage(maxf(def.damage, victim.health) if def.melee_lethal else def.damage, character, def.id, false)
	if def.shockwave_radius > 0.0:
		_release_shockwave(def, victims)
	elif victims.is_empty():
		var aim: Vector3 = character.get_aim_direction()
		var wall: ShotResult = Hitscan.shoot(character, character.get_eye_position(), aim, def.melee_range)
		if wall.hit_world:
			character.melee_landed.emit(current, wall)


## Hurts and throws every enemy near the point where the weapon came down, but for those it hit (`spared`).
func _release_shockwave(def: WeaponDef, spared: Array[Character]) -> void:
	var centre: Vector3 = _get_smash_point(def)
	var thrown: Array[Character] = []
	for victim: Character in Hitscan.blast(character, centre, def.shockwave_radius):
		if spared.has(victim) or victim.is_spawn_protected():
			continue
		var away: Vector3 = victim.get_global_position() - centre
		away.y = 0.0
		var share: float = lerpf(1.0, def.knockback_at_edge, clampf(away.length() / def.shockwave_radius, 0.0, 1.0))
		away = away.normalized() if away.length() > 0.05 else -character.get_global_basis().z
		thrown.append(victim)
		victim.apply_knockback((away * def.knockback_speed + Vector3.UP * def.knockback_lift) * share, character, def.id)
		victim.take_damage(def.shockwave_damage, character, def.id, false)
	if def.shockwave_self_push != Vector2.ZERO:
		character.apply_knockback(character.get_global_basis().z * def.shockwave_self_push.x + Vector3.UP * def.shockwave_self_push.y)
	character.shockwave_released.emit(current, centre, thrown)


## On the ground in front of the wielder, short of a wall; level with the feet if the ground is too far down.
func _get_smash_point(def: WeaponDef) -> Vector3:
	var middle: Vector3 = character.get_global_position() + Vector3.UP * character.get_hull_height() * 0.5
	var ahead: Vector3 = -character.get_global_basis().z
	var wall: Dictionary = Hitscan.cast_world(character, middle, middle + ahead * def.shockwave_ahead)
	var reach: float = def.shockwave_ahead if wall.is_empty() else maxf(0.0, middle.distance_to(wall.position) - 0.1)
	var above: Vector3 = middle + ahead * reach
	var feet: Vector3 = character.get_global_position() + ahead * reach
	var ground: Dictionary = Hitscan.cast_world(character, above, feet + Vector3.DOWN * def.shockwave_ground_reach)
	return ground.position if not ground.is_empty() else feet


func _apply_spread(aim: Basis, half_angle_deg: float) -> Vector3:
	# Uniform radius (not area) keeps shots biased towards the crosshair.
	var radius: float = tan(deg_to_rad(half_angle_deg)) * _rng.randf()
	var angle: float = _rng.randf() * TAU
	return (aim * Vector3(cos(angle) * radius, sin(angle) * radius, -1.0)).normalized()
