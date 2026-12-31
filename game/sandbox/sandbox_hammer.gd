class_name SandboxHammer
extends RefCounted
## The numbers of the hammer that ticket #100 changed, one by one back to what they were, or to any other value, while the game runs (console: `hammer`).
## For comparing and tuning only: they go back to the file when the recipe, the sandbox or the cheats end.

const DEF: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
const FIELDS: Dictionary[String, StringName] = {"recovery": &"fire_interval", "hit": &"melee_hit_delay", "arc": &"melee_arc_deg", "lunge": &"lunge_distance",
		"reach": &"lunge_reach", "tolerance": &"lunge_tolerance"}
## Before #100. Without a lunge the last two mean nothing.
const OLD: Dictionary[String, float] = {"recovery": 1.0, "hit": 0.178, "arc": 70.0, "lunge": 0.0}
const HELP: Dictionary[String, String] = {"recovery": "s from one swing to the next", "hit": "s from the click to the blow", "arc": "degrees, in all",
		"lunge": "m of surge at most", "reach": "m to whom it lunges at", "tolerance": "m that the crosshair may pass beside them"}

## As in the file. Empty until something is changed.
static var _shipped: Dictionary[StringName, float] = {}


static func get_value(what: String) -> float:
	return DEF.get(FIELDS[what])


static func get_shipped(what: String) -> float:
	return _shipped.get(FIELDS[what], get_value(what))


static func set_value(what: String, value: float) -> void:
	if _shipped.is_empty():
		for field: StringName in FIELDS.values() + [&"swing_sec", &"swing_clip_speed"]:
			_shipped[field] = DEF.get(field)
	DEF.set(FIELDS[what], value)
	if what == "hit": # The pictures of the swing come down as the blow lands.
		var slower: float = value / _shipped[&"melee_hit_delay"]
		DEF.set(&"swing_sec", _shipped[&"swing_sec"] * slower)
		DEF.set(&"swing_clip_speed", _shipped[&"swing_clip_speed"] / slower)


static func reset() -> void:
	for field: StringName in _shipped:
		DEF.set(field, _shipped[field])
	_shipped.clear()
