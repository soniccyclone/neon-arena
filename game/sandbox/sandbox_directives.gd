class_name SandboxDirectives
extends RefCounted
## The orders a sandbox bot can get, as data: what a recipe may contain, and how the console spells them.
## `SandboxDirector` carries them out. Add one: a line in TYPES and HELP here, and its effect there.

## Key -> type, as understood by `SandboxRecipe.check_value`.
const TYPES: Dictionary[String, String] = {
	"dummy": "bool", "move": "enum:brain|still|walk|strafe", "walk_from": "place", "walk_to": "place",
	"strafe_width": "positive", "sprint": "bool", "vault": "bool", "crouch": "bool", "jump_every": "positive",
	"never_shoot": "bool", "fire_every": "positive", "fire_at": "target", "melee_every": "positive",
	"attack": "enum:anyone|player|bots", "only_weapon": "weapon", "face": "target",
}
const HELP: Dictionary[String, String] = {
	"dummy": "stands still and never shoots, unless `move` says otherwise",
	"move": "still, walk (between walk_from and walk_to), strafe, or brain (as normal)",
	"walk_from": "one end of the line; without it the spot the bot was put",
	"walk_to": "the other end of the line",
	"strafe_width": "metres from side to side (4)",
	"sprint": "walks the line at a sprint",
	"vault": "jumps over low cover in the way of its line, and does not tire",
	"crouch": "stays crouched",
	"jump_every": "jumps every so many seconds",
	"never_shoot": "neither shoots nor swings, except by fire_every or melee_every",
	"fire_every": "one shot every so many seconds, whatever is in the way; endless ammo",
	"fire_at": "what fire_every aims at: player (default) or a place",
	"melee_every": "one swing every so many seconds",
	"attack": "whom its brain fights: anyone, only the player, or only other bots",
	"only_weapon": "carries this weapon and no other",
	"face": "looks at the player or a place",
}
## Console words that stand for a whole `key=value`.
const WORDS: Dictionary[String, Array] = {
	"still": ["move", "still"], "walk": ["move", "walk"], "strafe": ["move", "strafe"], "brain": ["move", "brain"],
	"jump": ["jump_every", 1.5], "melee": ["melee_every", 1.5], "fire": ["fire_every", 1.0],
}


## What does not fit together, or "".
static func find_conflict(d: Dictionary) -> String:
	if d.get("move", "") == "walk" and not d.has("walk_to"):
		return "`move` walk needs `walk_to`"
	if d.has("fire_every") and d.has("melee_every"):
		return "`fire_every` and `melee_every` exclude each other"
	if d.has("only_weapon"):
		var melee: bool = WeaponDef.find(d["only_weapon"]).kind == WeaponDef.Kind.MELEE
		if (melee and d.has("fire_every")) or (not melee and d.has("melee_every")):
			return "`only_weapon` %s does not go with the timer" % d["only_weapon"]
	return ""


## Console tokens (`still crouch jump_every=2 walk lane_0 lane_10`) on top of `current`. `clear` forgets everything
## so far, `key=off` one order. Returns the new orders, or an error text.
static func parse_words(tokens: PackedStringArray, current: Dictionary) -> Variant:
	var d: Dictionary = current.duplicate(true)
	var i: int = 0
	while i < tokens.size():
		var token: String = tokens[i]
		i += 1
		if token == "clear":
			d.clear()
			continue
		var key: String = token.get_slice("=", 0)
		if WORDS.has(token):
			d[WORDS[token][0]] = WORDS[token][1]
			if token == "walk" and i + 1 < tokens.size() and _is_place(tokens[i]) and _is_place(tokens[i + 1]):
				d["walk_from"] = to_place(tokens[i])
				d["walk_to"] = to_place(tokens[i + 1])
				i += 2
			continue
		if not TYPES.has(key):
			return "unknown directive \"%s\" (%s, clear)" % [key, ", ".join(WORDS.keys() + TYPES.keys())]
		var text: String = token.substr(token.find("=") + 1) if token.contains("=") else ""
		if text == "off":
			d.erase(key)
			continue
		var value: Variant = _convert(text, TYPES[key])
		var error: String = SandboxRecipe.check_value(value, TYPES[key])
		if not error.is_empty():
			return "%s: %s" % [key, error]
		d[key] = value
	var conflict: String = find_conflict(d)
	return d if conflict.is_empty() else conflict


## `lane_10` or `1,0,-4`.
static func to_place(text: String) -> Variant:
	if not text.contains(","):
		return text
	var point: Array = []
	for part: String in text.split(","):
		point.append(part.to_float() if part.is_valid_float() else part)
	return point


static func _is_place(token: String) -> bool:
	return not token.contains("=") and not WORDS.has(token) and not TYPES.has(token) and token != "clear"


static func _convert(text: String, type: String) -> Variant:
	match type:
		"bool": return true if text in ["", "1", "true", "on"] else (false if text in ["0", "false"] else text)
		"positive": return text.to_float() if text.is_valid_float() else text
		"place", "target": return to_place(text)
	return text
