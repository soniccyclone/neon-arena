class_name SandboxSmg
extends RefCounted
## The machine gun as it was before ticket #99, to compare with on the spot (console: `smg_old`). It changes the shared WeaponDef, so everybody
## in the match has it. `SandboxTools` puts today's numbers back when it goes and before every recipe.

const SMG: WeaponDef = preload("res://game/weapons/defs/smg.tres")
## `aim_bloom_scale` below 0: aiming tightened the whole cone alike.
const OLD: Dictionary[StringName, float] = {&"falloff_start": 22.0, &"falloff_end": 60.0, &"falloff_min": 0.6, &"aim_bloom_scale": -1.0}

## Today's numbers while the old ones are in use, else empty.
static var _today: Dictionary[StringName, float] = {}


static func is_old() -> bool:
	return not _today.is_empty()


static func use_old(on: bool) -> void:
	if on == is_old():
		return
	if on:
		for field: StringName in OLD:
			_today[field] = SMG.get(field)
			SMG.set(field, OLD[field])
	else:
		for field: StringName in _today:
			SMG.set(field, _today[field])
		_today.clear()


static func describe() -> String:
	var def: WeaponDef = SMG # Read through a variable: Godot takes `SMG.falloff_start` for a constant and never looks again.
	var bloom: float = def.aim_bloom_scale if def.aim_bloom_scale >= 0.0 else def.aim_spread_scale
	return "full damage to %.0f m, %.0f %% from %.0f m on; aiming leaves %.0f %% of what spraying adds to the cone" % [
			def.falloff_start, def.falloff_min * 100.0, def.falloff_end, bloom * 100.0]
