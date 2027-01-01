class_name SandboxLog
extends Node
## What happened lately, for the overlays: damage, the last shot of each character and the last shockwave.

## `event` = {time, victim, victim_name, attacker, attacker_name, weapon, amount, headshot, killed, at, distance}.
## `victim` and `attacker` are Characters; check `is_instance_valid` before using an old one. `at` is where the
## bullet hit, or the chest.
signal damage_recorded(event: Dictionary)
## {time, attacker, weapon, centre, radius, victims}
signal shockwave_recorded(event: Dictionary)
signal cleared()

const MAX_EVENTS: int = 64

## Oldest first.
var damage_events: Array[Dictionary] = []
var last_shockwave: Dictionary = {}
var last_shots: Dictionary[Character, ShotResult] = {}

## {total, hits, last, headshots} since the last `clear`.
var _taken: Dictionary[Character, Dictionary] = {}
var _time: float = 0.0


func _ready() -> void:
	for c: Character in Game.characters:
		_watch(c)
	Game.character_registered.connect(_watch)
	Game.character_unregistered.connect(_forget)


func _physics_process(delta: float) -> void:
	_time += delta


func get_damage_taken(c: Character) -> Dictionary:
	return _taken.get(c, {"total": 0.0, "hits": 0, "last": 0.0, "headshots": 0})


func clear() -> void:
	damage_events.clear()
	last_shockwave = {}
	last_shots.clear()
	_taken.clear()
	cleared.emit()


func _watch(c: Character) -> void:
	if c.damaged.is_connected(_on_damaged.bind(c)):
		return
	c.damaged.connect(_on_damaged.bind(c))
	c.fired.connect(_on_fired.bind(c))
	c.shockwave_released.connect(_on_shockwave.bind(c))


func _forget(c: Character) -> void:
	_taken.erase(c)
	last_shots.erase(c)


func _on_damaged(amount: float, attacker: Character, from: Vector3, headshot: bool, victim: Character) -> void:
	var weapon: StringName = attacker.weapons.current.def.id if attacker != null and attacker.weapons.current != null else &"world"
	var shot: ShotResult = last_shots.get(attacker) # `fired` comes just before the damage.
	var hits: Array[ShotResult] = shot.get_hits(victim) if shot != null else ([] as Array[ShotResult])
	var by_shot: bool = not hits.is_empty() and attacker.weapons.current.def.kind == WeaponDef.Kind.HITSCAN
	var event: Dictionary = {"time": _time, "victim": victim, "victim_name": victim.display_name, "attacker": attacker,
			"attacker_name": attacker.display_name if attacker != null else "", "weapon": weapon, "amount": amount,
			"headshot": headshot, "killed": victim.health <= 0.0, "at": hits[0].end if by_shot else victim.get_aim_point(),
			"distance": from.distance_to(victim.get_aim_point())}
	damage_events.append(event)
	if damage_events.size() > MAX_EVENTS:
		damage_events.pop_front()
	var taken: Dictionary = get_damage_taken(victim)
	_taken[victim] = {"total": taken["total"] + amount, "hits": taken["hits"] + 1, "last": amount,
			"headshots": taken["headshots"] + int(headshot)}
	damage_recorded.emit(event)


func _on_fired(_weapon: WeaponInstance, shot: ShotResult, who: Character) -> void:
	last_shots[who] = shot


func _on_shockwave(weapon: WeaponInstance, centre: Vector3, victims: Array[Character], who: Character) -> void:
	last_shockwave = {"time": _time, "attacker": who, "weapon": weapon.def.id, "centre": centre,
			"radius": weapon.def.shockwave_radius, "victims": victims}
	shockwave_recorded.emit(last_shockwave)
