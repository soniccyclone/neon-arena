class_name SandboxSnapshot
extends RefCounted
## Between a live sandbox and a recipe: writes the present situation down, and checks a recipe against the map.

## Spots this close count as the same.
const SAME_PLACE: float = 0.05


static func take(tools: SandboxTools, id: String, title: String, notes: Array) -> SandboxRecipe:
	var data: Dictionary = {"title": title if not title.is_empty() else id, "notes": notes}
	data["map"] = (tools.session as SandboxSession).map if tools.session is SandboxSession else String(Game.config.map)
	var kit: Dictionary = SandboxKit.read(tools.player)
	var at_start: bool = tools.player.global_position.distance_to(tools.start.origin) < SAME_PLACE
	data["player"] = {"at": tools.start_spec if at_start else SandboxTools.to_spec(tools.player.global_position),
			"yaw": snappedf(rad_to_deg(tools.player.yaw), 0.1), "team": SandboxRecipe.TEAMS[tools.player.team],
			"avatar": String(tools.player.avatar_id), "weapons": kit["weapons"], "hold": kit["hold"]}
	if tools.player.health != Character.MAX_HEALTH and tools.player.alive:
		data["player"]["health"] = tools.player.health
	var on: Dictionary = {"god": tools.cheats.god, "infinite_ammo": tools.cheats.infinite_ammo, "infinite_stamina": tools.cheats.infinite_stamina}
	_keep_true(data, "cheats", on)
	data["bots"] = tools.bots.get_all().map(tools.bots.to_spec)
	data["pickups"] = tools.things.filter(func(t: Dictionary) -> bool: return is_instance_valid(t["pickup"]) \
			and not (t["pickup"] as Node).is_queued_for_deletion()).map(func(t: Dictionary) -> Dictionary: return t["spec"])
	var world: Dictionary = {}
	if tools.clock.time_scale != 1.0:
		world["time_scale"] = tools.clock.time_scale
	if tools.clock.frozen:
		world["paused"] = true
	if not (tools.respawn_at is String and tools.respawn_at == "death"):
		world["respawn"] = tools.respawn_at
	if Game.config.respawn_delay_sec != 0.0:
		world["respawn_delay_sec"] = Game.config.respawn_delay_sec
	data["world"] = world
	_keep_true(data, "overlays", tools.overlays)
	for key: String in ["notes", "bots", "pickups", "world"]:
		if data[key].is_empty():
			data.erase(key)
	return SandboxRecipe.from_dict(data, id)


static func _keep_true(data: Dictionary, section: String, flags: Dictionary) -> void:
	for flag: Variant in flags:
		if flags[flag]:
			data.get_or_add(section, {})[String(flag)] = true


## Every marker the recipe names has to exist on the map that is open.
static func check_places(tools: SandboxTools, r: SandboxRecipe) -> PackedStringArray:
	var wanted: Dictionary[String, Variant] = {"player.at": r.get_section("player").get("at", "start")}
	var respawn: Variant = r.get_section("world").get("respawn", "death")
	if not (respawn is String and respawn in ["death", "start"]):
		wanted["world.respawn"] = respawn
	for section: String in ["bots", "pickups"]:
		for i: int in r.get_list(section).size():
			var entry: Dictionary = r.get_list(section)[i]
			wanted["%s[%d].at" % [section, i]] = entry["at"]
			for key: String in entry.get("directives", {}):
				if SandboxDirectives.TYPES[key] == "place" or (SandboxDirectives.TYPES[key] == "target" and str(entry["directives"][key]) != "player"):
					wanted["%s[%d].directives.%s" % [section, i, key]] = entry["directives"][key]
	var errors: PackedStringArray = []
	for path: String in wanted:
		if (wanted[path] is String and wanted[path] == "crosshair") or tools.find_place(wanted[path]) == null:
			errors.append(r.describe_error(path, tools.last_error if not tools.last_error.is_empty() else "needs a fixed place"))
	return errors
