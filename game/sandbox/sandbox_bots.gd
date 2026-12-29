class_name SandboxBots
extends Node
## Bots of the sandbox: adding, removing and directing them (`SandboxTools.bots`). Also handles the bots of a normal match.

## Ticks until the navigation map has taken in a new level; brains wait for it.
const NAV_WAIT_TICKS: int = 12

## Bots added or removed.
signal changed()

var tools: SandboxTools

## Per bot {at, yaw, home, kit, health, god, brain, director, cheats, difficulty}. Bots of the match get theirs on first use.
var _records: Dictionary[Character, Dictionary] = {}
var _nav_wait: int = NAV_WAIT_TICKS


func _init(of: SandboxTools) -> void:
	tools = of
	Game.character_unregistered.connect(_on_unregistered)


## Leaves the bots as they are but takes the orders away.
func _exit_tree() -> void:
	for bot: Character in _records.keys():
		if is_instance_valid(bot) and not bot.is_queued_for_deletion():
			set_directives(bot, {})


func _physics_process(_delta: float) -> void:
	if _nav_wait > 0:
		_nav_wait -= 1
		if _nav_wait == 0:
			for bot: Character in _records:
				_update_brain(bot)


func on_level_changed() -> void:
	_nav_wait = NAV_WAIT_TICKS


func get_all() -> Array[Character]:
	return Game.characters.filter(func(c: Character) -> bool: return c != tools.player and not c.is_queued_for_deletion())


func find(bot_name: String) -> Character:
	for c: Character in get_all():
		if c.display_name.to_lower() == bot_name.to_lower():
			return c
	return null


## `spec` has the fields of an entry in a recipe's `bots`; only `at` is needed, which may also be "crosshair". Returns
## null with the reason in `tools.last_error`.
func spawn(spec: Dictionary) -> Character:
	var place: Variant = tools.find_place(spec.get("at"))
	if place == null:
		return null
	var home: Transform3D = place
	if spec.has("yaw"):
		home.basis = Basis(Vector3.UP, deg_to_rad(spec["yaw"]))
	elif tools.player != null: # Towards whoever is to look at it.
		var to: Vector3 = tools.player.global_position - home.origin
		if Vector2(to.x, to.z).length() > 0.1:
			home.basis = Basis(Vector3.UP, atan2(-to.x, -to.z))
	var directives: Dictionary = spec.get("directives", {})
	var player_team: int = tools.player.team if tools.player != null else 0
	var team: int = SandboxRecipe.TEAMS.find(spec["team"]) if spec.has("team") else 1 - player_team
	var bot_name: String = spec.get("name", _make_name("dummy" if directives.get("dummy", false) else "bot"))
	var bot: Character = tools.session.spawn_at(bot_name, team, StringName(spec.get("avatar", "male")), home)
	var brain: BotBrain = BotBrain.new()
	brain.difficulty = SandboxRecipe.DIFFICULTIES.find(spec.get("difficulty", "normal")) as MatchConfig.Difficulty
	brain.process_mode = Node.PROCESS_MODE_DISABLED
	bot.add_child(brain)
	tools.session.adopt_bot(bot, brain)
	var record: Dictionary = _get_record(bot)
	record["brain"] = brain
	record["home"] = home
	record["at"] = tools.to_spec(home.origin) if spec["at"] is String and spec["at"] == "crosshair" else spec["at"]
	if spec.has("yaw"):
		record["yaw"] = spec["yaw"]
	var kit: SandboxKit = record["kit"]
	kit.health = spec.get("health", Character.MAX_HEALTH)
	if spec.has("weapon"):
		_arm(kit, spec["weapon"], false)
	kit.give_to(bot)
	(record["cheats"] as SandboxCheats).god = spec.get("god", false)
	set_directives(bot, directives)
	changed.emit()
	return bot


func remove(bot: Character) -> void:
	_forget(bot)
	tools.session.forget_character(bot)
	bot.get_parent().remove_child(bot)
	bot.queue_free()
	changed.emit()


func remove_all() -> void:
	for bot: Character in get_all():
		remove(bot)


## Replaces all orders of a bot; {} gives it back to its brain. Keys and values: `SandboxDirectives.TYPES`. Returns ""
## or what is wrong.
func set_directives(bot: Character, directives: Dictionary) -> String:
	for key: String in directives:
		var error: String = SandboxRecipe.check_value(directives[key], SandboxDirectives.TYPES[key]) \
				if SandboxDirectives.TYPES.has(key) else "unknown directive"
		if error.is_empty() and SandboxDirectives.TYPES[key] in ["place", "target"] \
				and not (directives[key] is String and directives[key] == "player" and SandboxDirectives.TYPES[key] == "target") \
				and tools.find_place(directives[key]) == null:
			error = tools.last_error
		if not error.is_empty():
			return "%s: %s" % [key, error]
	var conflict: String = SandboxDirectives.find_conflict(directives)
	if not conflict.is_empty():
		return conflict
	var record: Dictionary = _get_record(bot)
	var director: SandboxDirector = record.get("director")
	if directives.is_empty():
		if director != null:
			director.free()
			record.erase("director")
			bot.intent.clear()
	else:
		if director == null:
			director = SandboxDirector.new(bot, record["brain"], tools)
			record["director"] = director
			add_child(director)
		director.directives = directives.duplicate(true)
	if directives.has("only_weapon"):
		_arm(record["kit"], directives["only_weapon"], true)
		(record["kit"] as SandboxKit).give_to(bot)
	(record["cheats"] as SandboxCheats).infinite_ammo = directives.has("fire_every") or directives.has("melee_every")
	(record["cheats"] as SandboxCheats).infinite_stamina = directives.get("vault", false)
	_update_brain(bot)
	return ""


func get_directives(bot: Character) -> Dictionary:
	var director: SandboxDirector = _records.get(bot, {}).get("director")
	return director.directives.duplicate(true) if director != null else {}


func set_god(bot: Character, on: bool) -> void:
	(_get_record(bot)["cheats"] as SandboxCheats).god = on


## Where it was put, and where it returns to in the sandbox.
func get_home(bot: Character) -> Transform3D:
	return _records[bot]["home"] if _records.has(bot) else bot.global_transform


## The entry for a recipe.
func to_spec(bot: Character) -> Dictionary:
	var record: Dictionary = _get_record(bot)
	var brain: BotBrain = record["brain"]
	var kit: SandboxKit = record["kit"]
	var spec: Dictionary = {"name": bot.display_name, "at": record["at"]}
	if record.has("yaw"):
		spec["yaw"] = record["yaw"]
	spec["team"] = SandboxRecipe.TEAMS[bot.team]
	spec["avatar"] = String(bot.avatar_id)
	if not kit.hold.is_empty():
		spec["weapon"] = String(kit.hold)
	if brain != null:
		spec["difficulty"] = SandboxRecipe.DIFFICULTIES[brain.difficulty]
	if kit.health != Character.MAX_HEALTH:
		spec["health"] = kit.health
	if (record["cheats"] as SandboxCheats).god:
		spec["god"] = true
	if not get_directives(bot).is_empty():
		spec["directives"] = get_directives(bot)
	return spec


## `weapon` in its slot next to the normal ones, or alone, and in the hands.
static func _arm(kit: SandboxKit, weapon: String, alone: bool) -> void:
	kit.hold = StringName(weapon)
	kit.weapons = [weapon]
	if not alone:
		for def: WeaponDef in SandboxKit.DEFAULT.weapons:
			if def.slot != WeaponDef.find(kit.hold).slot:
				kit.weapons.append(String(def.id))


func _get_record(bot: Character) -> Dictionary:
	if not _records.has(bot):
		var cheats: SandboxCheats = SandboxCheats.new(bot)
		add_child(cheats)
		var kit: SandboxKit = SandboxKit.new()
		var found: Array[Node] = bot.get_children().filter(func(n: Node) -> bool: return n is BotBrain)
		_records[bot] = {"at": tools.to_spec(bot.global_position), "home": bot.global_transform, "kit": kit, "cheats": cheats,
				"brain": found[0] if not found.is_empty() else null}
		bot.respawned.connect(kit.top_up.bind(bot))
	return _records[bot]


func _update_brain(bot: Character) -> void:
	var brain: BotBrain = _records[bot]["brain"]
	var director: SandboxDirector = _records[bot].get("director")
	if brain != null:
		var on: bool = _nav_wait == 0 and (director == null or director.needs_brain())
		brain.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _forget(bot: Character) -> void:
	if _records.has(bot):
		for key: String in ["director", "cheats"]:
			if _records[bot].get(key) != null:
				(_records[bot][key] as Node).free()
		_records.erase(bot)


func _on_unregistered(c: Character) -> void:
	_forget(c)


func _make_name(base: String) -> String:
	var i: int = 1
	while find(base + str(i)) != null:
		i += 1
	return base + str(i)
