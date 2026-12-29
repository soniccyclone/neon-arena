class_name WeaponInstance
extends RefCounted
## One carried weapon: its definition plus ammo.

var def: WeaponDef
var magazine: int = 0
var reserve: int = 0
## The place of the cell whose last round was just fired, until the bolt throws it off (`WeaponDef.eject_at`), else -1.
var spent_slot: int = -1


func _init(weapon_def: WeaponDef) -> void:
	def = weapon_def
	refill()


func refill() -> void:
	magazine = def.magazine_size
	reserve = def.reserve_ammo
	spent_slot = -1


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


## The place of the next cell to load: that of a half-used one if there is one, else the first empty one.
func get_open_slot() -> int:
	return magazine / def.rounds_per_cell


## Whether that place still holds a cell with rounds in it.
func is_cell_used() -> bool:
	return magazine % def.rounds_per_cell != 0


## Rounds that the next cell adds. In place of a half-used one only what that one lacks: its own rounds are not lost.
func get_next_rounds() -> int:
	var wanted: int = mini(def.rounds_per_cell - magazine % def.rounds_per_cell, def.magazine_size - magazine)
	return wanted if def.infinite_reserve else mini(wanted, reserve)


## One cell from the reserve.
func load_cell() -> void:
	var rounds: int = get_next_rounds()
	magazine += rounds
	if not def.infinite_reserve:
		reserve -= rounds


func is_empty() -> bool:
	return def.uses_ammo() and magazine <= 0


## No rounds anywhere: nothing left to fire.
func is_depleted() -> bool:
	return is_empty() and not can_reload()
