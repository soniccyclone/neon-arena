class_name BotFight
extends BotBehaviour
## Shoot what is in view while strafing around the preferred range, or charge with the katana or the hammer.
## Backs away from an enemy who has the hammer out. From a vantage point it shoots without leaving it, and a bot in the CLOSE role
## closes in, without a shot as long as it has not been noticed.

const PLANT_SEC: float = 0.7
## Under fire for this long after a hit.
const UNDER_FIRE_SEC: float = 0.6
## Bots do not chain dodge rolls: at least this long from the start of one to the next.
const ROLL_INTERVAL_SEC: float = 1.4
## Strafes this far from its vantage point.
const PERCH_RADIUS: float = 1.2

var _side: float = 1.0
var _next_side: float = 0.0
## Standing still (or crouched) to steady the aim until this time.
var _plant_until: float = 0.0
var _next_roll: float = 0.0
var _plant_crouched: bool = false
## +1 close in, -1 back off, 0 hold the distance.
var _advance: float = 0.0
## The enemy it has decided about, whether it can hold its fire for a better moment, and whether it does so now.
var _prey: Character = null
var _patient: bool = false
var _stalking: bool = false


func get_label() -> String:
	return "fight"


func score() -> float:
	if brain.target == null:
		return 0.0
	# A flanker keeps going past enemies too far off to rush, all the faster when they shoot at it.
	if brain.is_flanking() and brain.target.position.distance_to(brain.character.get_global_position()) > brain.tuning.flank_ignore_range:
		return 0.0
	return 3.0


func enter() -> void:
	_side = 1.0 if brain.rng.randf() < 0.5 else -1.0
	_next_side = 0.0
	_plant_until = 0.0


func think() -> void:
	var target: BotContact = brain.target
	if target == null:
		return
	var distance: float = brain.character.get_global_position().distance_to(target.position)
	var wanted: float = brain.tuning.rifle_preferred_range if brain.gun.is_on_rifle() else brain.tuning.preferred_range
	if brain.gun.has_shotgun():
		wanted = brain.tuning.shotgun_preferred_range
	wanted *= brain.personality.range_scale
	wanted *= 1.35 - 0.7 * brain.personality.aggression
	var flanker: bool = brain.role == BotRole.Kind.CLOSE
	if flanker:
		wanted *= brain.tuning.close_range_scale
	_stalking = flanker and _is_unnoticed(target, distance)
	if brain.gun.is_threatened_by_hammer(target):
		_advance = -1.0
		_plant_until = 0.0
	elif _is_perched():
		_advance = 0.0
	elif brain.gun.is_sniping():
		_advance = -1.0 if distance < brain.tuning.scope_preferred_range else 0.0
	elif brain.gun.has_blade_out() or distance > wanted * 1.35:
		var closes_in: bool = distance < brain.tuning.advance_range or brain.gun.has_blade_out() \
				or brain.gun.has_shotgun() or brain.personality.aggression > 0.75
		_advance = 1.0 if closes_in else 0.0
	else:
		_advance = -1.0 if distance < minf(wanted * 0.5, 4.0) else 0.0
	if _advance > 0.0:
		brain.nav.go_to(target.position, 0.8)
	if brain.now >= _next_side:
		_change_side(distance)
	elif brain.nav.is_stuck() or not brain.nav.is_walkable(_get_side_direction(), 1.1):
		_side = -_side
	var hops: float = brain.skill.dodge_jumps_per_sec * (brain.tuning.close_hop_scale if flanker and _advance > 0.0 else 1.0)
	if brain.rng.randf() < hops * brain.tuning.think_interval and distance < brain.tuning.far_range:
		brain.jump()
	if _wants_roll() and (brain.roll(_get_side_direction()) or brain.roll(-_get_side_direction())):
		_next_roll = brain.now + ROLL_INTERVAL_SEC


func tick(_delta: float) -> void:
	var target: BotContact = brain.target
	if target == null:
		return
	brain.aim.track(target)
	if _stalking:
		brain.move = brain.nav.follow()
		brain.sprint = true
		return
	brain.gun.engage(target)
	if brain.gun.has_blade_out():
		_charge(target)
		return
	# With a shotgun every second out of its range is a wasted one: straight there, no standing about.
	var hurries: bool = _advance > 0.0 and brain.gun.has_shotgun()
	if brain.now < _plant_until and not hurries:
		brain.crouch = _plant_crouched
		return
	var direction: Vector3 = _get_side_direction() * 0.8
	if _advance > 0.0:
		direction = direction * (0.3 if hurries else 0.7) + brain.nav.follow()
	elif _advance < 0.0:
		var away: Vector3 = brain.flat_direction_to(target.position) * -1.0
		if brain.nav.is_walkable(away, 0.9):
			direction += away
	elif _is_perched():
		var back: Vector3 = brain.perch.get_place() - brain.character.get_global_position()
		back.y = 0.0
		if back.length() > PERCH_RADIUS:
			direction = direction * 0.3 + back.normalized()
	brain.move = direction.normalized() if not brain.nav.vault.active else brain.nav.follow()


func _is_perched() -> bool:
	return brain.role == BotRole.Kind.LONG and brain.perch.is_holding()


## Far enough away to come closer first, looking elsewhere, and it has not hit the bot. Whether a bot has the patience is drawn once per enemy.
func _is_unnoticed(target: BotContact, distance: float) -> bool:
	if target.who != _prey:
		_prey = target.who
		_patient = brain.rng.randf() < brain.skill.stalk_chance
	return _patient and distance > brain.tuning.stalk_range and not brain.was_hurt_recently(2.0) and brain.gun.is_distracted(target.who)


func _charge(target: BotContact) -> void:
	var distance: float = brain.character.get_global_position().distance_to(target.position)
	var ahead: Vector3 = brain.flat_direction_to(target.position)
	var knee: Vector3 = Vector3.UP * 0.6
	if distance < 5.0 and absf(target.position.y - brain.character.get_global_position().y) < 0.6 \
			and not brain.senses.is_blocked(brain.character.get_global_position() + knee, target.position + knee):
		# Close enough to run straight at them; stop before running into them.
		brain.move = ahead if distance > 1.1 else _get_side_direction()
	else:
		brain.move = brain.nav.follow()
	brain.sprint = distance > 1.8


func _change_side(distance: float) -> void:
	_side = -_side if brain.rng.randf() < 0.75 else _side
	_next_side = brain.now + brain.rng.randf_range(0.45, 1.3)
	var stands: float = (1.0 - brain.skill.dodge) * 0.7
	if distance > brain.tuning.far_range:
		stands += 0.3
	if brain.gun.is_sniping():
		stands += 0.3
	if _is_perched() and brain.now - _plant_until < 1.5:
		stands = 0.0 # Up there it would hardly ever move otherwise.
	if brain.rng.randf() < stands and not brain.was_hurt_recently(0.8):
		_plant_until = brain.now + PLANT_SEC * brain.rng.randf_range(0.6, 1.4)
		_plant_crouched = distance > brain.tuning.near_range and brain.rng.randf() < 0.4


func _wants_roll() -> bool:
	return brain.now >= _next_roll and brain.was_hurt_recently(UNDER_FIRE_SEC) \
			and brain.character.stamina.can_spend(brain.character.tuning.dodge_stamina_cost) \
			and brain.rng.randf() < brain.skill.dodge_rolls_per_sec * brain.tuning.think_interval


func _get_side_direction() -> Vector3:
	var ahead: Vector3 = brain.flat_direction_to(brain.target.position)
	return Vector3(-ahead.z, 0.0, ahead.x) * _side
