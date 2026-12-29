class_name WeaponInstance
extends RefCounted
## One carried weapon: its definition plus ammo.

var def: WeaponDef
var magazine: int = 0
var reserve: int = 0
## Places in the magazine, one bit each, whose spent round has been thrown out and not been replaced (`reload_per_round`).
var gaps: int = 0


func _init(weapon_def: WeaponDef) -> void:
	def = weapon_def
	refill()


func refill() -> void:
	magazine = def.magazine_size
	reserve = def.reserve_ammo
	gaps = 0


## Rounds in the magazine and the reserve.
func get_rounds() -> int:
	return magazine + reserve


## Puts as many of `rounds` into the reserve, or the magazine of a weapon without one, as fit and returns how many did.
func add_ammo(rounds: int) -> int:
	if not def.uses_ammo() or def.infinite_reserve:
		return 0
	if not def.has_reserve():
		var fitted: int = clampi(def.magazine_size - magazine, 0, rounds)
		magazine += fitted
		return fitted
	var added: int = clampi(def.get_max_reserve() - reserve, 0, rounds)
	reserve += added
	return added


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


## The place of the next round to load.
func get_open_slot() -> int:
	return magazine


## Throws the spent round out of that place. False if there is none.
func eject_spent() -> bool:
	var bit: int = 1 << magazine
	if magazine >= def.magazine_size or gaps & bit:
		return false
	gaps |= bit
	return true


## One round from the reserve.
func load_round() -> void:
	if not can_reload():
		return
	gaps &= ~(1 << magazine)
	magazine += 1
	if not def.infinite_reserve:
		reserve -= 1


func is_empty() -> bool:
	return def.uses_ammo() and magazine <= 0


## No rounds anywhere: nothing left to fire.
func is_depleted() -> bool:
	return is_empty() and not can_reload()
