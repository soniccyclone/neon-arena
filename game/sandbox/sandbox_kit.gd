class_name SandboxKit
extends RefCounted
## What one character of the sandbox carries and starts a life with. A weapon is an id, or
## `{"id": "sniper", "magazine": 1, "reserve": 0}` for other than full ammo.

const DEFS_DIR: String = "res://game/weapons/defs"
const DEFAULT: LoadoutDef = preload("res://game/weapons/default_loadout.tres")

static var _ids: PackedStringArray = []

## As in a recipe. Empty = the normal loadout.
var weapons: Array = []
var hold: StringName = &""
var health: float = Character.MAX_HEALTH


static func get_weapon_ids() -> PackedStringArray:
	if _ids.is_empty():
		for file: String in ResourceLoader.list_directory(DEFS_DIR):
			_ids.append(file.get_basename())
	return _ids


static func id_of(weapon: Variant) -> String:
	return weapon["id"] if weapon is Dictionary else weapon


static func check_weapons(value: Variant) -> String:
	if not value is Array or (value as Array).is_empty():
		return "must be a list with at least one weapon"
	for weapon: Variant in value:
		if weapon is Dictionary:
			for key: String in weapon:
				if not key in ["id", "magazine", "reserve"]:
					return "unknown field \"%s\" of a weapon (id, magazine, reserve)" % key
				if key != "id" and SandboxRecipe.check_value(weapon[key], "number") != "":
					return "`%s` must be a number" % key
		var id: Variant = weapon.get("id") if weapon is Dictionary else weapon
		var error: String = SandboxRecipe.check_value(id, "weapon")
		if not error.is_empty():
			return error
	return ""


## Hands the kit to `c`: for this life, and through its loadout for the coming ones.
func give_to(c: Character) -> void:
	var loadout: LoadoutDef = DEFAULT
	if not weapons.is_empty() or not hold.is_empty():
		loadout = LoadoutDef.new()
		for weapon: Variant in weapons:
			loadout.weapons.append(WeaponDef.find(id_of(weapon)))
		if weapons.is_empty():
			loadout.weapons = DEFAULT.weapons.duplicate()
		loadout.starting_weapon = hold if not hold.is_empty() else loadout.weapons[0].id
	c.weapons.loadout = loadout
	c.weapons.reset_loadout()
	top_up(c)


## After a respawn, which hands out the loadout with full magazines and full health.
func top_up(c: Character) -> void:
	for weapon: Variant in weapons:
		if weapon is Dictionary:
			var carried: WeaponInstance = c.weapons.get_weapon(weapon["id"])
			if carried == null:
				continue
			carried.magazine = int(weapon.get("magazine", carried.magazine))
			carried.reserve = int(weapon.get("reserve", carried.reserve))
	if c.health != health:
		c.health = health
		c.health_changed.emit(health)


## Puts a weapon into its slot and into the hands. The kit remembers it for the next life.
func add(c: Character, id: StringName) -> void:
	var def: WeaponDef = WeaponDef.find(id)
	var carried: WeaponInstance = c.weapons.get_weapon(id)
	if carried != null:
		carried.refill()
	else:
		c.weapons.take(def, def.magazine_size, def.reserve_ammo)
	c.weapons.equip(id)
	var now: Dictionary = read(c)
	weapons = (now["weapons"] as Array).map(id_of)
	hold = id
	var loadout: LoadoutDef = LoadoutDef.new()
	for w: WeaponInstance in c.weapons.weapons:
		loadout.weapons.append(w.def)
	loadout.starting_weapon = id
	c.weapons.loadout = loadout


## What `c` carries right now, as recipe fields `weapons` and `hold`.
static func read(c: Character) -> Dictionary:
	var list: Array = []
	for w: WeaponInstance in c.weapons.weapons:
		if w.magazine == w.def.magazine_size and w.reserve == w.def.reserve_ammo:
			list.append(String(w.def.id))
		else:
			list.append({"id": String(w.def.id), "magazine": w.magazine, "reserve": w.reserve})
	return {"weapons": list, "hold": String(c.weapons.current.def.id)}
