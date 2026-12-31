class_name BotHeal
extends BotBehaviour
## Nobody to fight and hurt: fetch health that lies nearby (`HealthDrop`), by walking over it like anybody. The same terms as for a weapon on the ground
## (`BotGrab`): not while fighting or just hit, and one bot per team goes for each. Health that lies on a bot's way it takes without this.

var _goal: HealthDrop = null
## Those it found no way to in this life, by instance id.
var _out_of_reach: Dictionary[int, bool] = {}


func get_label() -> String:
	return "heal"


func is_calm() -> bool:
	return true


func reset() -> void:
	_goal = null
	_out_of_reach.clear()


func score() -> float:
	_goal = null
	if HealthDrop.all.is_empty() or brain.target != null or brain.character.health >= Character.MAX_HEALTH * brain.tuning.heal_below \
			or brain.was_hurt_recently(2.0):
		return 0.0
	_goal = _find()
	return 1.6 if _goal != null else 0.0


func exit() -> void:
	brain.world.release_pickups(brain.id)


func think() -> void:
	brain.gun.tend()
	if _goal == null:
		return
	brain.world.claim_pickup(_goal, brain.character.team, brain.id)
	brain.nav.go_to(_goal.get_global_position(), 0.3)
	if brain.nav.failed:
		_out_of_reach[_goal.get_instance_id()] = true


func tick(_delta: float) -> void:
	brain.move = brain.nav.follow()
	if brain.move == Vector3.ZERO and not brain.nav.failed and is_instance_valid(_goal) and _goal.available:
		brain.move = brain.flat_direction_to(_goal.get_global_position()) # The last step, right onto it.
	if brain.move == Vector3.ZERO:
		return
	if brain.nav.distance_left() > 5.0:
		brain.sprint_to_travel()
	brain.aim.look_along(brain.move)


## The nearest one.
func _find() -> HealthDrop:
	var me: Character = brain.character
	var from: Vector3 = me.get_global_position()
	var best: HealthDrop = null
	var nearest: float = brain.tuning.heal_range
	for drop: HealthDrop in HealthDrop.all:
		var distance: float = from.distance_to(drop.get_global_position())
		if distance < nearest and drop.available and not _out_of_reach.has(drop.get_instance_id()) and brain.world.is_pickup_free(drop, me.team, brain.id):
			best = drop
			nearest = distance
	return best
