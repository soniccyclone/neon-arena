class_name SandboxSession
extends MatchSession
## A level without match rules: no clock, no score limit, no countdown, no bots, instant respawns. Everything in it comes from a
## recipe through `tools`. Set `recipe` before adding it to the tree.

var recipe: SandboxRecipe = SandboxRecipe.empty()
## Runs the recipe's console lines. Optional.
var console: DevConsole
var tools: SandboxTools
## A key of `SandboxRecipe.MAPS`.
var map: String = ""


func _ready() -> void:
	warmup_sec = 0.0
	Game.config = _make_config()
	map = recipe.get_map() if recipe.errors.is_empty() else "sandbox"
	super()


## Swaps the level. The characters stay, so move them.
func set_map(new_map: String) -> void:
	if new_map == map:
		return
	map = new_map
	for child: Node in get_children():
		if child == level or child.scene_file_path == AMBIENCE_PATH:
			remove_child(child)
			child.queue_free()
	level = _load_level()
	add_child(level)
	_add_ambience()
	tools.bots.on_level_changed()


## The recipe set up last (or the one that failed), read again from its file if it has one: edits show up on a restart.
func get_fresh_recipe() -> SandboxRecipe:
	var last: SandboxRecipe = tools.recipe if tools.recipe != null else recipe
	return SandboxRecipe.load_id(last.id) if SandboxRecipe.list_ids().has(last.id) else last


static func _make_config() -> MatchConfig:
	var config: MatchConfig = MatchConfig.new()
	config.kill_limit = 0
	config.time_limit_sec = 0.0
	config.bot_count = 0
	config.respawn_delay_sec = 0.0
	config.spawn_protection_sec = 0.0
	return config


func _load_level() -> Node3D:
	return (load(SandboxRecipe.MAPS[map]) as PackedScene).instantiate() as Node3D


func _spawn_everyone() -> void:
	_spawn_player()


## Without the countdown's respawns and fanfare.
func _begin() -> void:
	warmup_left = 0.0
	Game.start_match()
	controller.input_enabled = true
	controller.look_while_disabled = false
	tools = SandboxTools.of(self)
	tools.apply(recipe, console)


func _spawn_transform(c: Character) -> Transform3D:
	return tools.get_respawn_transform(c)
