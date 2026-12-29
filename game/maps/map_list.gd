class_name MapList
extends RefCounted
## The maps a match can be played on. To add one: a line here, in `App.CHOICES` and the MAP row of `SetupMenu`, and in the `map`
## field of `SandboxRecipe`.

const DEFAULT: StringName = &"arena"
const SCENES: Dictionary[StringName, String] = {
	&"arena": "res://game/maps/arena/arena.tscn",
	&"rooftops": "res://game/maps/rooftops/rooftops.tscn",
}


static func get_path_of(map: StringName) -> String:
	return SCENES.get(map, SCENES[DEFAULT])
