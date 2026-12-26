class_name TestBase
extends Node3D
## Helpers for headless tests. Characters are stepped by hand inside one physics frame, so tests
## are deterministic and take no real time.

const CHARACTER: PackedScene = preload("res://game/character/character.tscn")
const GREYBOX: PackedScene = preload("res://game/levels/greybox.tscn")
const PLAYER_RIG: PackedScene = preload("res://game/player/player_rig.tscn")
const DT: float = 1.0 / 64.0

var failures: PackedStringArray = []
var checks: int = 0
var level: Node3D
var _spawned: int = 0


func setup() -> void:
	Game.config = MatchConfig.new()
	Game.reset_match()
	level = GREYBOX.instantiate() as Node3D
	add_child(level)
	await get_tree().physics_frame
	await get_tree().physics_frame


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_near(value: float, expected: float, tolerance: float, what: String) -> void:
	check(absf(value - expected) <= tolerance, "%s: got %.3f, expected %.3f +- %.3f" % [what, value, expected, tolerance])


## A character standing at `at`, looking along `yaw_deg` (0 = -Z).
func spawn(at: Vector3, team: int = 0, yaw_deg: float = 0.0) -> Character:
	var c: Character = CHARACTER.instantiate() as Character
	c.team = team
	c.display_name = "T%d" % team
	add_child(c)
	_spawned += 1
	c.weapons.seed_spread(_spawned)
	c.set_physics_process(false)
	c.respawn(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), at))
	step([c], 4)
	return c


func step(characters: Array[Character], ticks: int) -> void:
	for i: int in ticks:
		for c: Character in characters:
			c._physics_process(DT)


func seconds(value: float) -> int:
	return roundi(value / DT)


func aim(shooter: Character, at: Vector3) -> void:
	shooter.intent.look_at_point(shooter.get_eye_position(), at)


## Selects a weapon and waits out its draw time.
func equip(c: Character, id: StringName) -> void:
	c.intent.select_weapon = id
	step([c], 1)
	step([c], seconds(c.weapons.current.def.draw_time) + 2)


## Removes randomness from the held weapon by swapping in a zero-spread, zero-recoil copy.
func make_precise(c: Character) -> void:
	var def: WeaponDef = c.weapons.current.def.duplicate() as WeaponDef
	def.spread_base = 0.0
	def.spread_per_shot = 0.0
	def.spread_moving = 0.0
	def.spread_airborne = 0.0
	def.recoil_pitch = 0.0
	def.recoil_yaw = 0.0
	c.weapons.current.def = def
