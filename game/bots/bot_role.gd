class_name BotRole
extends RefCounted
## What a bot sets out to be for one life. `BotSquad` hands the roles out; the behaviours read `BotBrain.role`.

enum Kind {
	MID,    ## Holds its half of a lane from cover, now and then pushes. The default, and the only role of a bot on its own.
	LONG,   ## Fetches a scoped weapon or an aimed rifle, takes a vantage point, moves on before it is found (`BotPerch`).
	CLOSE,  ## Goes round by an outer lane, stalks who looks elsewhere, prefers katana and hammer.
}

const NAMES: Array[String] = ["mid", "long", "close"]


## A weapon for shooting far with single aimed shots.
static func is_long_range(def: WeaponDef) -> bool:
	return def.scope or def.bots_aim


## The role that a weapon from the map is for. MID: no role in particular.
static func of_weapon(def: WeaponDef) -> Kind:
	if is_long_range(def):
		return Kind.LONG
	return Kind.CLOSE if def.shockwave_radius > 0.0 else Kind.MID


## The bot carries a weapon of that role, with rounds.
static func is_armed_for(kind: Kind, weapons: WeaponHandler) -> bool:
	if kind == Kind.MID:
		return true
	var held: WeaponInstance = weapons.get_in_slot(WeaponDef.Slot.PRIMARY if kind == Kind.LONG else WeaponDef.Slot.MELEE)
	return held != null and of_weapon(held.def) == kind and not held.is_depleted()
