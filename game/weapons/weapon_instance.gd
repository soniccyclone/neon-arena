class_name WeaponInstance
extends RefCounted
## One carried weapon: its definition plus ammo.

var def: WeaponDef
var magazine: int = 0
var reserve: int = 0


func _init(weapon_def: WeaponDef) -> void:
	def = weapon_def
	refill()


func refill() -> void:
	magazine = def.magazine_size
	reserve = def.reserve_ammo


func can_reload() -> bool:
	return def.uses_ammo() and magazine < def.magazine_size and (def.infinite_reserve or reserve > 0)


func reload() -> void:
	var needed: int = def.magazine_size - magazine
	if def.infinite_reserve:
		magazine += needed
		return
	var taken: int = mini(needed, reserve)
	magazine += taken
	reserve -= taken


func is_empty() -> bool:
	return def.uses_ammo() and magazine <= 0


## No rounds anywhere: nothing left to fire.
func is_depleted() -> bool:
	return is_empty() and not can_reload()
