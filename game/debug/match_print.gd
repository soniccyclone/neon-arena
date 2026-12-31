class_name MatchPrint
extends RefCounted
## A fingerprint of a running match: where everybody is, how they are and what they hold, once a second, boiled down to one number. Two runs with the same one
## had the same bots do the same things, so their times can be compared. `tools/match_fingerprint.gd` looks closer, at every tick and every shot.

## Ticks between two looks: it is to cost nothing.
const EVERY: int = 64

var ticks: int = 0
## After each look. The shorter of two runs is compared as far as it goes.
var steps: PackedStringArray = []
var _hash: int = 0


## Once per tick while the match is being played.
func add() -> void:
	ticks += 1
	if ticks % EVERY == 0:
		look()


## Once every EVERY ticks.
func look() -> void:
	for c: Character in Game.characters:
		var held: WeaponInstance = c.weapons.current
		_hash = hash([_hash, c.global_position, c.velocity, c.yaw, c.pitch, c.health, c.alive, c.kills, c.deaths, c.stamina.value,
				String(held.def.id) if held != null else "", held.magazine if held != null else 0])
	steps.append("%08x" % (_hash & 0xffffffff))


func get_text() -> String:
	return "%s after %d ticks" % [steps[-1], steps.size() * EVERY] if not steps.is_empty() else "none, too short"
