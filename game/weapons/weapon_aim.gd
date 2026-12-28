class_name WeaponAim
extends RefCounted
## The iron sights of one Character, run by its WeaponHandler. Asking for them starts to raise them on
## that very tick; whatever forbids them lowers them, and they come back while they are still asked for.

## The sights are up or on their way up.
var active: bool = false
## 0 = at the hip, 1 = in the sights.
var progress: float = 0.0
## Whose sights `progress` is about. After a switch this is the old weapon until its sights are down.
var weapon: WeaponDef = null


func reset() -> void:
	active = false
	progress = 0.0
	weapon = null


## Once per tick, before the trigger. `wanted`: the controller asks for it and nothing forbids it.
func update(wanted: bool, held: WeaponDef, delta: float) -> void:
	active = wanted and held.can_aim and (weapon == held or progress <= 0.0)
	if active:
		weapon = held
	if weapon != null:
		var time: float = weapon.aim_in_time if active else weapon.aim_out_time
		progress = move_toward(progress, 1.0 if active else 0.0, delta / maxf(time, 0.001))


## `progress` if it is about `def`, else 0.
func get_progress(def: WeaponDef) -> float:
	return progress if def == weapon else 0.0
