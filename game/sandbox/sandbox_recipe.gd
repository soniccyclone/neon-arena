class_name SandboxRecipe
extends RefCounted
## A saved test situation: one JSON file, whose name is the recipe's id. `data` holds what the file says and nothing
## else; whatever it leaves out has a default. Anything misspelt or unknown ends up in `errors`, never ignored.

const SHIPPED_DIR: String = "res://sandbox/recipes"
const USER_DIR: String = "user://sandbox/recipes"
const MAPS: Dictionary[String, String] = {
	"sandbox": "res://game/sandbox/sandbox_map.tscn", "arena": "res://game/maps/arena/arena.tscn",
	"rooftops": "res://game/maps/rooftops/rooftops.tscn"}
const TEAMS: Array[String] = ["cyan", "amber"]
const DIFFICULTIES: Array[String] = ["easy", "normal", "hard"]
const AVATARS: Array[String] = ["male", "female"]
const OVERLAYS: Array[String] = ["show_hitboxes", "show_reach", "show_damage_numbers", "show_speed", "show_distance", "show_roles", "show_swings"]
const LINE_LENGTH: int = 110

const FIELDS: Dictionary[String, String] = {
	"title": "string", "notes": "lines", "map": "enum:sandbox|arena|rooftops", "player": "section", "cheats": "section",
	"bots": "list", "pickups": "list", "world": "section", "overlays": "section", "commands": "lines",
}
const SECTIONS: Dictionary[String, Dictionary] = {
	"player": {"at": "place", "yaw": "number", "team": "enum:cyan|amber", "avatar": "enum:male|female",
			"weapons": "weapons", "hold": "weapon", "health": "positive"},
	"cheats": {"god": "bool", "infinite_ammo": "bool", "infinite_stamina": "bool"},
	"bots": {"name": "string", "at": "place", "yaw": "number", "team": "enum:cyan|amber", "avatar": "enum:male|female",
			"weapon": "weapon", "difficulty": "enum:easy|normal|hard", "health": "positive", "god": "bool",
			"directives": "directives"},
	"pickups": {"weapon": "weapon", "at": "place", "respawn_sec": "positive"},
	"world": {"time_scale": "positive", "paused": "bool", "respawn": "place", "respawn_delay_sec": "number"},
	"overlays": {"show_hitboxes": "bool", "show_reach": "bool", "show_damage_numbers": "bool", "show_speed": "bool",
			"show_distance": "bool", "show_roles": "bool", "show_swings": "bool"},
}

var id: String = ""
var data: Dictionary = {}
## Each names the recipe and the field. Empty = it can be applied.
var errors: PackedStringArray = []


## The bare sandbox map.
static func empty(map: String = "sandbox") -> SandboxRecipe:
	return from_dict({"title": "Sandbox", "map": map}, "")


static func from_dict(content: Dictionary, recipe_id: String) -> SandboxRecipe:
	var recipe: SandboxRecipe = SandboxRecipe.new()
	recipe.id = recipe_id
	recipe.data = content
	recipe._validate()
	return recipe


static func parse(text: String, recipe_id: String) -> SandboxRecipe:
	var json: JSON = JSON.new()
	var failed: bool = json.parse(text) != OK
	if not failed and json.data is Dictionary:
		return from_dict(json.data, recipe_id)
	var recipe: SandboxRecipe = SandboxRecipe.new()
	recipe.id = recipe_id
	recipe._fail("", "line %d: %s" % [json.get_error_line() + 1, json.get_error_message()] if failed else "must be a JSON object")
	return recipe


## By id, from the game's own recipes or those saved by the player. "" is the empty sandbox.
static func load_id(recipe_id: String) -> SandboxRecipe:
	if recipe_id.is_empty():
		return empty()
	if is_valid_id(recipe_id):
		for dir: String in [SHIPPED_DIR, USER_DIR]:
			var path: String = "%s/%s.json" % [dir, recipe_id]
			if FileAccess.file_exists(path):
				return parse(FileAccess.get_file_as_string(path), recipe_id)
	var recipe: SandboxRecipe = SandboxRecipe.new()
	recipe.id = recipe_id
	recipe._fail("", "no such recipe (there are: %s)" % ", ".join(list_ids()))
	return recipe


static func list_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for dir: String in [SHIPPED_DIR, USER_DIR]:
		if DirAccess.dir_exists_absolute(dir):
			for file: String in DirAccess.get_files_at(dir):
				if file.ends_with(".json") and not ids.has(file.get_basename()):
					ids.append(file.get_basename())
	ids.sort()
	return ids


## Also keeps an id from a link inside the recipe folders.
static func is_valid_id(value: String) -> bool:
	return RegEx.create_from_string("^[A-Za-z0-9_-]{1,64}$").search(value) != null


## The project's recipe folder when run from the project, else the player's own.
static func get_save_dir() -> String:
	return SHIPPED_DIR if OS.has_feature("editor") else USER_DIR


## Writes the file and returns its real path, or "" with the reason in `errors`.
func save(overwrite: bool = false, dir: String = get_save_dir()) -> String:
	if not errors.is_empty():
		return ""
	if not is_valid_id(id):
		_fail("", "an id has letters, digits, - and _ only")
		return ""
	var path: String = "%s/%s.json" % [dir, id]
	if dir != SHIPPED_DIR and FileAccess.file_exists("%s/%s.json" % [SHIPPED_DIR, id]):
		_fail("", "the game has a recipe of that name, choose another")
		return ""
	if FileAccess.file_exists(path) and not overwrite:
		_fail("", "exists already")
		return ""
	DirAccess.make_dir_recursive_absolute(dir)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_fail("", "cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return ""
	file.store_string(to_text())
	file.close()
	return ProjectSettings.globalize_path(path)


func to_text() -> String:
	return _write(data, "") + "\n"


# --- Reading ------------------------------------------------------------------------------------

func get_title() -> String:
	return data.get("title", id)


func get_notes() -> PackedStringArray:
	return _lines("notes")


func get_commands() -> PackedStringArray:
	return _lines("commands")


func get_map() -> String:
	return data.get("map", "sandbox")


## `player`, `cheats`, `world` or `overlays`; empty if the file has none.
func get_section(section: String) -> Dictionary:
	return data.get(section, {})


## `bots` or `pickups`.
func get_list(section: String) -> Array:
	return data.get(section, [])


func describe_error(path: String, message: String) -> String:
	return "recipe \"%s\": %s%s" % [id, "" if path.is_empty() else path + ": ", message]


func _lines(key: String) -> PackedStringArray:
	var value: Variant = data.get(key, [])
	return PackedStringArray([value]) if value is String else PackedStringArray(value as Array)


# --- Checking -----------------------------------------------------------------------------------

func _fail(path: String, message: String) -> void:
	errors.append(describe_error(path, message))


func _validate() -> void:
	_check_fields(data, FIELDS, "")
	for section: String in SECTIONS:
		if not data.has(section):
			continue
		if FIELDS[section] == "section" and data[section] is Dictionary:
			_check_fields(data[section], SECTIONS[section], section)
		elif FIELDS[section] == "list" and data[section] is Array:
			for i: int in (data[section] as Array).size():
				_check_entry(data[section][i], section, "%s[%d]" % [section, i])
	if not errors.is_empty():
		return
	var names: Dictionary = {}
	for i: int in get_list("bots").size():
		var bot: Dictionary = get_list("bots")[i]
		if bot.has("name") and names.has(bot["name"]):
			_fail("bots[%d].name" % i, "\"%s\" is taken" % bot["name"])
		names[bot.get("name")] = true
	var player: Dictionary = get_section("player")
	if player.has("hold") and player.has("weapons"):
		if not (player["weapons"] as Array).any(func(w: Variant) -> bool: return SandboxKit.id_of(w) == player["hold"]):
			_fail("player.hold", "\"%s\" is not among `weapons`" % player["hold"])


func _check_entry(entry: Variant, section: String, path: String) -> void:
	if not entry is Dictionary:
		_fail(path, "must be an object")
		return
	_check_fields(entry, SECTIONS[section], path)
	if section == "pickups" and not (entry as Dictionary).has("weapon"):
		_fail(path, "`weapon` is missing")
	if not (entry as Dictionary).has("at"):
		_fail(path, "`at` is missing")
	var directives: Variant = (entry as Dictionary).get("directives")
	if directives is Dictionary:
		var before: int = errors.size()
		_check_fields(directives, SandboxDirectives.TYPES, path + ".directives")
		if errors.size() == before:
			var conflict: String = SandboxDirectives.find_conflict(directives)
			if not conflict.is_empty():
				_fail(path + ".directives", conflict)


func _check_fields(content: Dictionary, fields: Dictionary, path: String) -> void:
	var prefix: String = "" if path.is_empty() else path + "."
	for key: String in content:
		if not fields.has(key):
			_fail(prefix + key, "unknown field (known here: %s)" % ", ".join(fields.keys()))
			continue
		var error: String = check_value(content[key], fields[key])
		if not error.is_empty():
			_fail(prefix + key, error)


## "" if `value` is of that type.
static func check_value(value: Variant, type: String) -> String:
	var ok: bool = true
	var wanted: String = type
	if type.begins_with("enum:"):
		var choices: PackedStringArray = type.trim_prefix("enum:").split("|")
		ok = value is String and choices.has(value)
		wanted = "one of " + ", ".join(choices)
	else:
		match type:
			"string": ok = value is String
			"bool":
				ok = value is bool
				wanted = "true or false"
			"number": ok = value is float or value is int
			"positive":
				ok = (value is float or value is int) and value > 0
				wanted = "a number above 0"
			"section", "directives":
				ok = value is Dictionary
				wanted = "an object"
			"list": ok = value is Array
			"lines":
				ok = value is String or (value is Array and (value as Array).all(func(v: Variant) -> bool: return v is String))
				wanted = "a text or a list of texts"
			"place", "target": # Whether the marker exists depends on the map: see `SandboxTools.find_place`.
				ok = (value is String and not (value as String).is_empty()) or is_point(value)
				wanted = "a marker name or [x, y, z]" if type == "place" else "\"player\", a marker name or [x, y, z]"
			"weapon":
				ok = value is String and SandboxKit.get_weapon_ids().has(value)
				wanted = "one of " + ", ".join(SandboxKit.get_weapon_ids())
			"weapons": return SandboxKit.check_weapons(value)
	return "" if ok else "%s is not valid, it must be %s" % [JSON.stringify(value), wanted]


static func is_point(value: Variant) -> bool:
	return value is Array and (value as Array).size() == 3 \
			and (value as Array).all(func(v: Variant) -> bool: return v is float or v is int)


# --- Writing ------------------------------------------------------------------------------------

## JSON with short things on one line, so that a position or a bot is one line in a diff.
static func _write(value: Variant, indent: String) -> String:
	var flat: String = _write_flat(value)
	if not (value is Dictionary or value is Array) or (not indent.is_empty() and indent.length() + flat.length() <= LINE_LENGTH):
		return flat
	var parts: PackedStringArray = []
	var inner: String = indent + "\t"
	if value is Dictionary:
		for key: String in value:
			parts.append("%s%s: %s" % [inner, JSON.stringify(key), _write(value[key], inner)])
		return "{\n%s\n%s}" % [",\n".join(parts), indent]
	for item: Variant in value:
		parts.append(inner + _write(item, inner))
	return "[\n%s\n%s]" % [",\n".join(parts), indent]


static func _write_flat(value: Variant) -> String:
	var parts: PackedStringArray = []
	if value is Dictionary:
		for key: String in value:
			parts.append("%s: %s" % [JSON.stringify(key), _write_flat(value[key])])
		return "{%s}" % ", ".join(parts)
	if value is Array:
		for item: Variant in value:
			parts.append(_write_flat(item))
		return "[%s]" % ", ".join(parts)
	if value is float:
		return str(int(value)) if value == floorf(value) and absf(value) < 1e9 else str(snappedf(value, 0.001))
	return JSON.stringify(value)
