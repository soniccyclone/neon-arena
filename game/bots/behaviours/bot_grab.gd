class_name BotGrab
extends BotBehaviour
## Nobody to fight: fetch a weapon that lies nearby, to swap for it or for its rounds. One bot per team goes for
## each, and whether a bot cares for a map pickup at all is drawn once each time it appears (`BotSkill.pickup_interest`).
## Weapons that belong to the bot's role (`BotRole.of_weapon`) are fetched from far away; those on the own side that a
## teammate needs for its role are left to it.
## Rounds that lie on a bot's way it takes without this, like anyone who walks over them.

var _goal: WeaponPickup = null
## Pickup -> the appearance it was judged at, and the verdict.
var _verdicts: Dictionary[int, Vector2i] = {}


func get_label() -> String:
	return "grab"


func is_calm() -> bool:
	return true


func reset() -> void:
	_goal = null
	_verdicts.clear()


## Another role wants other weapons.
func think_again() -> void:
	_verdicts.clear()


func score() -> float:
	if brain.target != null or brain.was_hurt_recently(2.0):
		return 0.0
	_goal = _find()
	return 1.5 if _goal != null else 0.0


func exit() -> void:
	if brain.role == BotRole.Kind.LONG:
		brain.world.squads[brain.character.team].end_raid(brain.id)
	brain.world.release_pickups(brain.id)


func think() -> void:
	brain.gun.tend()
	if _goal == null:
		return
	brain.world.claim_pickup(_goal, brain.character.team, brain.id)
	brain.nav.go_to(_goal.get_global_position(), 0.3)
	if brain.nav.failed:
		_verdicts[_goal.get_instance_id()] = Vector2i(_goal.appearance, 0)


func tick(_delta: float) -> void:
	var there: bool = is_instance_valid(_goal) and _goal.available # It may have gone since the last decision.
	if there and _goal.is_in_reach(brain.character) and WeaponPickup.find_usable(brain.character) == _goal:
		brain.character.intent.use = true
	brain.move = brain.nav.follow()
	if there and brain.move == Vector3.ZERO and not brain.nav.failed:
		brain.move = brain.flat_direction_to(_goal.get_global_position()) # The last step, right onto it.
	if there and brain.nav.distance_left() < 1.5:
		brain.aim.look_at(_goal.get_centre()) # Of several weapons, `use` takes the one looked at.
		return
	if brain.move == Vector3.ZERO:
		return
	if brain.nav.distance_left() > 5.0:
		brain.sprint_to_travel()
	brain.aim.look_along(brain.move)


func _find() -> WeaponPickup:
	var me: Character = brain.character
	var best: WeaponPickup = null
	var best_distance: float = INF
	var from: Vector3 = me.get_global_position()
	# Nothing farther away is fetched, whatever it is.
	var farthest: float = 1.4 * maxf(maxf(brain.tuning.dropped_pickup_range, brain.skill.pickup_range),
			maxf(brain.tuning.role_dropped_range, brain.tuning.role_pickup_range))
	var has_role: bool = brain.role != BotRole.Kind.MID
	var dropped_range: float = brain.tuning.dropped_pickup_range
	var pad_range: float = brain.skill.pickup_range
	for pickup: WeaponPickup in WeaponPickup.all:
		if not pickup.available:
			continue
		var distance: float = from.distance_to(pickup.get_global_position())
		if distance > farthest:
			continue
		var limit: float = dropped_range if pickup.dropped else pad_range
		var for_role: bool = has_role and _is_for_role(pickup)
		if for_role:
			limit = brain.tuning.role_dropped_range if pickup.dropped else brain.tuning.role_pickup_range
		if pickup == _goal:
			limit *= 1.4 # The way there may lead round a corner.
		if distance > limit or pickup.is_held_back(me):
			continue
		if for_role and pickup.def.scope:
			distance -= brain.tuning.scope_detour # Worth going past a rifle for.
		if distance > best_distance or not _is_better(pickup): # The dearer question last.
			continue
		if brain.world.is_pickup_free(pickup, me.team, brain.id) and (for_role or _is_interested(pickup)) \
				and (_is_far_out(pickup) or not brain.world.squads[me.team].is_spoken_for(pickup.def, brain)):
			if for_role and _is_far_out(pickup) and not brain.world.squads[me.team].may_raid(brain):
				continue
			best = pickup
			best_distance = distance
	return best


## In the middle of the map or beyond, where whoever goes will be seen.
func _is_far_out(pickup: WeaponPickup) -> bool:
	return brain.get_depth(pickup.get_global_position()) > brain.tuning.hold_line


func _is_for_role(pickup: WeaponPickup) -> bool:
	return brain.role != BotRole.Kind.MID and BotRole.of_weapon(pickup.def) == brain.role


## Rounds for a gun that runs low, any gun for one without rounds, and something special for a gun that
## everyone starts with. Never the other way round, and never a spent one. A bot in the LONG role also trades a rifle without a telescopic sight for one with it.
func _is_better(pickup: WeaponPickup) -> bool:
	if pickup.is_spent():
		return false
	var weapons: WeaponHandler = brain.character.weapons
	var held: WeaponInstance = weapons.get_in_slot(pickup.def.slot)
	if held == null or (held.is_depleted() and held.def.slot == WeaponDef.Slot.MELEE): # A plain katana is not worth a detour (see `BotGun.pick_up_blade`).
		return pickup.def.slot != WeaponDef.Slot.MELEE or not weapons.loadout.weapons.has(pickup.def)
	if held.is_depleted():
		return true
	if brain.role == BotRole.Kind.LONG and pickup.def.pellets > 1:
		return false # It is waiting for a rifle, and a shotgun would be in its place.
	if held.def.id == pickup.def.id:
		return held.def.uses_ammo() and not held.def.infinite_reserve \
				and held.get_rounds() < brain.tuning.restock_below * (held.def.magazine_size + held.def.get_max_reserve())
	if brain.role == BotRole.Kind.LONG and pickup.def.scope and not held.def.scope:
		return true
	return weapons.loadout.weapons.has(held.def) and not weapons.loadout.weapons.has(pickup.def)


func _is_interested(pickup: WeaponPickup) -> bool:
	var id: int = pickup.get_instance_id()
	if not _verdicts.has(id) or _verdicts[id].x != pickup.appearance:
		var held: WeaponInstance = brain.character.weapons.get_in_slot(pickup.def.slot)
		var wants: bool = pickup.dropped or (held != null and held.is_depleted()) or brain.rng.randf() < brain.skill.pickup_interest
		_verdicts[id] = Vector2i(pickup.appearance, int(wants))
	return _verdicts[id].y == 1
